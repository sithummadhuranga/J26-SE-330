// Gemini through Google's generateContent API (decisions 92, 98, 99): checks DeepSeek's protocol and chat answers and
// translations, and writes or answers only when DeepSeek is unavailable. Measured facts this adapter rests on:
// - The OpenAI-compatible endpoint accepts reasoning_effort "none" for gemini-3.8-flash but still thinks, and hides
//   the thinking tokens; this native API reports them as thoughtsTokenCount (13 Dec 2026). Thinking runs at the
//   model's lowest accepted level, "low" (decision 93); temperature is left at Google's default for Gemini 3.
// - A tool call carries a thought signature that must come back with the call: without it HTTP 400 (16 Dec 2026).
//   It travels on ToolCall.Signature and is never shown or stored.
// - As a checker Gemini writes "1. SUPPORTED" for "1 SUPPORTED" (13 Dec 2026), so VerdictsAsync asks for
//   schema-enforced JSON and rewrites it into verdict lines for the unchanged readers (option A, 14 Dec 2026).
// Google labels generateContent "legacy" but supported, with no shutdown announced (16 Dec 2026); kept because it is
// what Stage 1 measured. One call per attempt, no retry.

using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using WoundRag.Core.Chat.Agent;
using WoundRag.Core.Generation;

namespace WoundRag.Infrastructure.Generation;

public sealed class GeminiGenerator(HttpClient http, string model, string thinkingLevel, string apiKey, TimeSpan timeout)
    : ITextGenerator, IChatModel, IVerdictModel, IReplyVerdictModel
{
    public const string Endpoint = "https://generativelanguage.googleapis.com/v1beta/models/";

    // A call id Gemini did not give is made up here and never sent back as an id.
    private const string LocalIdPrefix = "local-";

    public string Provider => "google-gemini";

    public string Model => model;

    public string ThinkingLevel => thinkingLevel;

    public async Task<GeneratorReply> GenerateAsync(PromptText prompt, CancellationToken ct)
    {
        var reply = await SendAsync(prompt.System, [Text("user", prompt.User)], [], null, ct);
        return new GeneratorReply(reply.Status, reply.Text, reply.ReportedModel, reply.InputTokens, reply.OutputTokens, reply.ReasoningTokens,
            reply.LatencyMs, reply.Detail, reply.ReasoningReturned, reply.CachedTokens);
    }

    public async Task<ChatReply> CompleteAsync(IReadOnlyList<ChatMessage> messages, IReadOnlyList<ToolDefinition> tools, CancellationToken ct) =>
        await SendAsync(string.Concat(messages.Where(m => m.Role == "system").Select(m => m.Content)), Contents(messages), tools, null, ct);

    public async Task<ChatReply> VerdictsAsync(PromptText prompt, string pass, string fail, CancellationToken ct)
    {
        var reply = await SendAsync(prompt.System + GeminiVerdicts.Note(pass), [Text("user", prompt.User)], [], GeminiVerdicts.Schema(pass, fail), ct);
        return reply.Status == ReplyStatus.Ok && reply.Text is not null ? reply with { Text = GeminiVerdicts.ToLines(reply.Text) } : reply;
    }

    // Chat v3's check: talk and points in one schema-enforced object, rewritten into lines for ReplyVerification.Read.
    public async Task<ChatReply> ReplyVerdictsAsync(PromptText prompt, bool withTalk, CancellationToken ct)
    {
        var reply = await SendAsync(prompt.System + GeminiVerdicts.ReplyNote, [Text("user", prompt.User)], [], GeminiVerdicts.ReplySchema(withTalk), ct);
        return reply.Status == ReplyStatus.Ok && reply.Text is not null ? reply with { Text = GeminiVerdicts.ReplyToLines(reply.Text, withTalk) } : reply;
    }

    private async Task<ChatReply> SendAsync(string system, JsonArray contents, IReadOnlyList<ToolDefinition> tools, JsonObject? schema,
        CancellationToken ct)
    {
        var config = new JsonObject { ["thinkingConfig"] = new JsonObject { ["thinkingLevel"] = thinkingLevel } };
        if (schema is not null)
        {
            config["responseMimeType"] = "application/json";
            config["responseSchema"] = schema;
        }
        var body = new JsonObject
        {
            ["systemInstruction"] = new JsonObject { ["parts"] = new JsonArray(new JsonObject { ["text"] = system }) },
            ["contents"] = contents,
            ["generationConfig"] = config,
        };
        if (tools.Count > 0)
        {
            body["tools"] = new JsonArray(new JsonObject
            {
                ["functionDeclarations"] = new JsonArray([.. tools.Select(t => (JsonNode)new JsonObject
                {
                    ["name"] = t.Name,
                    ["description"] = t.Description,
                    ["parameters"] = JsonNode.Parse(t.ParametersSchema),
                })]),
            });
        }
        using var request = new HttpRequestMessage(HttpMethod.Post, new Uri($"{Endpoint}{model}:generateContent"))
        {
            Content = new StringContent(body.ToJsonString(), Encoding.UTF8, "application/json"),
        };
        request.Headers.Add("x-goog-api-key", apiKey);
        var sent = await HttpCall.SendAsync(http, request, timeout, ct);
        return sent.Failure is { } f ? new ChatReply(f.Status, LatencyMs: sent.LatencyMs, Detail: f.Detail) : Parse(sent.Text!, sent.LatencyMs);
    }

    private static JsonObject Text(string role, string text) =>
        new() { ["role"] = role, ["parts"] = new JsonArray(new JsonObject { ["text"] = text }) };

    // user -> user text; assistant -> model text and/or functionCall parts with their signatures; consecutive tool
    // results -> one user turn of functionResponse parts, each named after the call it answers.
    private static JsonArray Contents(IReadOnlyList<ChatMessage> messages)
    {
        var names = messages.SelectMany(m => m.ToolCalls ?? []).GroupBy(c => c.Id).ToDictionary(g => g.Key, g => g.First().Name, StringComparer.Ordinal);
        var contents = new JsonArray();
        JsonArray? responses = null;
        foreach (var m in messages.Where(m => m.Role != "system"))
        {
            if (m.Role == "tool")
            {
                var id = m.ToolCallId ?? throw new InvalidOperationException("a tool result without a call id");
                var response = new JsonObject
                {
                    ["name"] = names.TryGetValue(id, out var name) ? name : throw new InvalidOperationException($"no tool call {id} in the conversation"),
                    ["response"] = new JsonObject { ["result"] = m.Content },
                };
                if (!id.StartsWith(LocalIdPrefix, StringComparison.Ordinal)) response["id"] = id;
                (responses ??= []).Add(new JsonObject { ["functionResponse"] = response });
                continue;
            }
            if (responses is not null)
            {
                contents.Add(new JsonObject { ["role"] = "user", ["parts"] = responses });
                responses = null;
            }
            var parts = new JsonArray();
            if (!string.IsNullOrEmpty(m.Content)) parts.Add(new JsonObject { ["text"] = m.Content });
            foreach (var call in m.ToolCalls ?? [])
            {
                var fc = new JsonObject { ["name"] = call.Name, ["args"] = JsonNode.Parse(call.Arguments) };
                if (!call.Id.StartsWith(LocalIdPrefix, StringComparison.Ordinal)) fc["id"] = call.Id;
                var part = new JsonObject { ["functionCall"] = fc };
                if (call.Signature is not null) part["thoughtSignature"] = call.Signature;
                parts.Add(part);
            }
            contents.Add(new JsonObject { ["role"] = m.Role == "assistant" ? "model" : "user", ["parts"] = parts });
        }
        if (responses is not null) contents.Add(new JsonObject { ["role"] = "user", ["parts"] = responses });
        return contents;
    }

    // Thought parts are never part of the answer. A stop without text (safety, recitation, a blocked prompt) comes
    // back Ok with no text and the reason as the detail, so the caller treats it as an empty reply.
    private static ChatReply Parse(string text, int latencyMs)
    {
        try
        {
            using var doc = JsonDocument.Parse(text);
            var root = doc.RootElement;
            var usage = root.GetProperty("usageMetadata");
            var answer = new StringBuilder();
            var calls = new List<ToolCall>();
            var thoughtReturned = false;
            string? stop = null;
            if (root.TryGetProperty("candidates", out var candidates) && candidates.GetArrayLength() > 0)
            {
                var candidate = candidates[0];
                stop = candidate.TryGetProperty("finishReason", out var fr) ? fr.GetString() : null;
                if (candidate.TryGetProperty("content", out var content) && content.TryGetProperty("parts", out var parts))
                {
                    foreach (var part in parts.EnumerateArray())
                    {
                        if (part.TryGetProperty("thought", out var t) && t.ValueKind == JsonValueKind.True)
                        {
                            thoughtReturned = true;
                            continue;
                        }
                        if (part.TryGetProperty("functionCall", out var fc))
                        {
                            var id = fc.TryGetProperty("id", out var i) && i.ValueKind == JsonValueKind.String ? i.GetString()! : LocalIdPrefix + Guid.NewGuid().ToString("N");
                            var signature = part.TryGetProperty("thoughtSignature", out var sig) && sig.ValueKind == JsonValueKind.String ? sig.GetString() : null;
                            calls.Add(new ToolCall(id, fc.GetProperty("name").GetString()!, fc.TryGetProperty("args", out var a) ? a.GetRawText() : "{}", signature));
                        }
                        else if (part.TryGetProperty("text", out var tx))
                            answer.Append(tx.GetString());
                    }
                }
            }
            else if (root.TryGetProperty("promptFeedback", out var feedback) && feedback.TryGetProperty("blockReason", out var block))
                stop = "prompt blocked: " + block.GetString();

            return new ChatReply(
                ReplyStatus.Ok,
                Text: answer.Length == 0 ? null : answer.ToString(),
                ToolCalls: calls,
                ReportedModel: root.TryGetProperty("modelVersion", out var mv) ? mv.GetString() : null,
                InputTokens: Number(usage, "promptTokenCount"),
                OutputTokens: Number(usage, "candidatesTokenCount"),
                CachedTokens: Number(usage, "cachedContentTokenCount"),
                ReasoningTokens: Number(usage, "thoughtsTokenCount"),
                LatencyMs: latencyMs,
                Detail: stop is null or "STOP" ? null : "finishReason " + stop,
                ReasoningReturned: thoughtReturned);
        }
        catch (Exception e) when (HttpCall.IsShapeError(e))
        {
            return new ChatReply(ReplyStatus.Rejected, LatencyMs: latencyMs, Detail: "unexpected response shape");
        }
    }

    private static int Number(JsonElement usage, string name) =>
        usage.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.Number ? v.GetInt32() : 0;
}
