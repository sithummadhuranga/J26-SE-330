// Gemini as a chat model (IChatModel), for the chat comparison of 16 Dec 2026. Three things differ from the OpenAI
// format the service's chat was written for:
// - Tool calls carry a thought signature that must be sent back with the call in the next request. Measured on
//   16 Dec 2026 with gemini-3.8-flash: with the signature HTTP 200, without it HTTP 400 ("Function call is missing a
//   thought_signature"). The chat's ToolCall record has no place for it, so this client keeps each signature by the
//   call's id and puts it back when the call is replayed.
// - Tool results go back as functionResponse parts in a user turn, all results of one model turn together.
// - As the chat's verifier, Gemini answers "1. SUPPORTED" (measured 13 Dec 2026). When the system text is exactly one
//   of the chat's two verifier prompts, Gemini is asked for JSON under an enforced schema and its items are rewritten
//   into the verdict lines the unchanged readers (ReadSupport, ReadEquivalence) expect (the author's option A,
//   14 Dec 2026). The service will select this by purpose instead of by prompt text (Stage 2).

using System.Collections.Concurrent;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using WoundRag.Core.Chat.Agent;
using WoundRag.Core.Chat.Checks;
using WoundRag.Core.Generation;

namespace ModelComparison.Clients;

public sealed partial class GeminiGenerator
{
    // A call id Gemini did not give is made up here and never sent back as an id.
    private const string LocalIdPrefix = "local-";

    private readonly ConcurrentDictionary<string, string> _signatures = new(StringComparer.Ordinal);
    private readonly ConcurrentDictionary<string, string> _toolNames = new(StringComparer.Ordinal);
    private int _localIds;

    public async Task<ChatReply> CompleteAsync(IReadOnlyList<ChatMessage> messages, IReadOnlyList<ToolDefinition> tools, CancellationToken ct)
    {
        var system = string.Concat(messages.Where(m => m.Role == "system").Select(m => m.Content));
        var verdictSchema = system == AnswerVerification.SupportInstructions ? GeminiVerdicts.SupportSchema()
            : system == AnswerVerification.EquivalenceInstructions ? GeminiVerdicts.EquivalenceSchema()
            : null;

        var config = new JsonObject { ["thinkingConfig"] = new JsonObject { ["thinkingLevel"] = thinkingLevel } };
        if (verdictSchema is not null)
        {
            config["responseMimeType"] = "application/json";
            config["responseSchema"] = verdictSchema;
        }
        var body = new JsonObject
        {
            ["systemInstruction"] = new JsonObject
            {
                ["parts"] = new JsonArray(new JsonObject { ["text"] = verdictSchema is null ? system
                    : system + (system == AnswerVerification.SupportInstructions ? GeminiVerdicts.JsonNote : GeminiVerdicts.EquivalenceJsonNote) }),
            },
            ["contents"] = Contents(messages),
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
        if (sent.Failure is { } f) return new ChatReply(f.Status, LatencyMs: sent.LatencyMs, Detail: f.Detail);

        var reply = ParseChat(sent.Text!, sent.LatencyMs);
        return verdictSchema is not null && reply.Status == ReplyStatus.Ok && reply.Text is not null
            ? reply with { Text = GeminiVerdicts.ToLines(reply.Text) }
            : reply;
    }

    // system -> systemInstruction (above); user -> user text; assistant -> model text and/or functionCall parts with
    // their signatures; consecutive tool results -> one user turn of functionResponse parts.
    internal JsonArray Contents(IReadOnlyList<ChatMessage> messages)
    {
        var contents = new JsonArray();
        JsonArray? pendingResponses = null;
        foreach (var m in messages.Where(m => m.Role != "system"))
        {
            if (m.Role == "tool")
            {
                pendingResponses ??= [];
                var id = m.ToolCallId ?? throw new InvalidOperationException("a tool result without a call id");
                var response = new JsonObject
                {
                    ["name"] = _toolNames.TryGetValue(id, out var name) ? name : throw new InvalidOperationException($"no tool call {id} was seen"),
                    ["response"] = new JsonObject { ["result"] = m.Content },
                };
                if (!id.StartsWith(LocalIdPrefix, StringComparison.Ordinal)) response["id"] = id;
                pendingResponses.Add(new JsonObject { ["functionResponse"] = response });
                continue;
            }
            if (pendingResponses is not null)
            {
                contents.Add(new JsonObject { ["role"] = "user", ["parts"] = pendingResponses });
                pendingResponses = null;
            }

            var parts = new JsonArray();
            if (!string.IsNullOrEmpty(m.Content)) parts.Add(new JsonObject { ["text"] = m.Content });
            foreach (var call in m.ToolCalls ?? [])
            {
                var fc = new JsonObject { ["name"] = call.Name, ["args"] = JsonNode.Parse(call.Arguments) };
                if (!call.Id.StartsWith(LocalIdPrefix, StringComparison.Ordinal)) fc["id"] = call.Id;
                var part = new JsonObject { ["functionCall"] = fc };
                if (_signatures.TryGetValue(call.Id, out var signature)) part["thoughtSignature"] = signature;
                parts.Add(part);
            }
            contents.Add(new JsonObject { ["role"] = m.Role == "assistant" ? "model" : "user", ["parts"] = parts });
        }
        if (pendingResponses is not null) contents.Add(new JsonObject { ["role"] = "user", ["parts"] = pendingResponses });
        return contents;
    }

    internal ChatReply ParseChat(string text, int latencyMs)
    {
        try
        {
            using var doc = JsonDocument.Parse(text);
            var root = doc.RootElement;
            var usage = root.GetProperty("usageMetadata");
            var answer = new StringBuilder();
            var calls = new List<ToolCall>();
            string? stop = null;
            if (root.TryGetProperty("candidates", out var candidates) && candidates.GetArrayLength() > 0)
            {
                var candidate = candidates[0];
                stop = candidate.TryGetProperty("finishReason", out var fr) ? fr.GetString() : null;
                if (candidate.TryGetProperty("content", out var content) && content.TryGetProperty("parts", out var parts))
                {
                    foreach (var part in parts.EnumerateArray())
                    {
                        if (part.TryGetProperty("thought", out var t) && t.ValueKind == JsonValueKind.True) continue;
                        if (part.TryGetProperty("functionCall", out var fc))
                        {
                            var id = fc.TryGetProperty("id", out var i) && i.ValueKind == JsonValueKind.String
                                ? i.GetString()!
                                : $"{LocalIdPrefix}{Interlocked.Increment(ref _localIds)}";
                            var name = fc.GetProperty("name").GetString()!;
                            var args = fc.TryGetProperty("args", out var a) ? a.GetRawText() : "{}";
                            if (part.TryGetProperty("thoughtSignature", out var sig) && sig.ValueKind == JsonValueKind.String)
                                _signatures[id] = sig.GetString()!;
                            _toolNames[id] = name;
                            calls.Add(new ToolCall(id, name, args));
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
                InputTokens: Int(usage, "promptTokenCount"),
                OutputTokens: Int(usage, "candidatesTokenCount"),
                CachedTokens: Int(usage, "cachedContentTokenCount"),
                ReasoningTokens: Int(usage, "thoughtsTokenCount"),
                LatencyMs: latencyMs,
                Detail: stop is null or "STOP" ? null : "finishReason " + stop);
        }
        catch (Exception e) when (HttpCall.IsShapeError(e))
        {
            return new ChatReply(ReplyStatus.Rejected, LatencyMs: latencyMs, Detail: "unexpected response shape");
        }
    }
}
