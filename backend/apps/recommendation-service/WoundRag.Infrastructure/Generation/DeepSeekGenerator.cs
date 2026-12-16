// DeepSeek through its own OpenAI-format API (decisions 92, 98, 99): writes the protocol and answers the chat.
// Thinking is disabled with DeepSeek's "thinking": {"type": "disabled"} (0 reasoning tokens in every Stage 1 run) and
// temperature is 0. Plain HttpClient and hand-built JSON, as the Model Studio adapter before it: the thinking field is
// non-standard and an SDK may drop it. One call per attempt, no retry: the chain and the chat engine decide what next.

using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using WoundRag.Core.Chat.Agent;
using WoundRag.Core.Generation;

namespace WoundRag.Infrastructure.Generation;

public sealed class DeepSeekGenerator(HttpClient http, string model, string apiKey, TimeSpan timeout) : ITextGenerator, IChatModel
{
    public static readonly Uri Endpoint = new("https://api.deepseek.com/chat/completions");

    public string Provider => "deepseek";

    public string Model => model;

    public async Task<GeneratorReply> GenerateAsync(PromptText prompt, CancellationToken ct)
    {
        var sent = await PostAsync(Body(new JsonArray(
            new JsonObject { ["role"] = "system", ["content"] = prompt.System },
            new JsonObject { ["role"] = "user", ["content"] = prompt.User })), ct);
        if (sent.Failure is { } f) return new GeneratorReply(f.Status, LatencyMs: sent.LatencyMs, Detail: f.Detail);
        var chat = Parse(sent.Text!, sent.LatencyMs);
        return new GeneratorReply(chat.Status, chat.Text, chat.ReportedModel, chat.InputTokens, chat.OutputTokens, chat.ReasoningTokens,
            chat.LatencyMs, chat.Detail, chat.ReasoningReturned, chat.CachedTokens);
    }

    public async Task<ChatReply> CompleteAsync(IReadOnlyList<ChatMessage> messages, IReadOnlyList<ToolDefinition> tools, CancellationToken ct)
    {
        var body = Body(new JsonArray([.. messages.Select(ToJson)]));
        if (tools.Count > 0)
        {
            body["tools"] = new JsonArray([.. tools.Select(t => (JsonNode)new JsonObject
            {
                ["type"] = "function",
                ["function"] = new JsonObject { ["name"] = t.Name, ["description"] = t.Description, ["parameters"] = JsonNode.Parse(t.ParametersSchema) },
            })]);
        }
        var sent = await PostAsync(body, ct);
        return sent.Failure is { } f ? new ChatReply(f.Status, LatencyMs: sent.LatencyMs, Detail: f.Detail) : Parse(sent.Text!, sent.LatencyMs);
    }

    private JsonObject Body(JsonArray messages) => new()
    {
        ["model"] = model,
        ["messages"] = messages,
        ["temperature"] = 0,
        ["stream"] = false,
        ["thinking"] = new JsonObject { ["type"] = "disabled" },
    };

    private async Task<(string? Text, (ReplyStatus Status, string Detail)? Failure, int LatencyMs)> PostAsync(JsonObject body, CancellationToken ct)
    {
        using var request = new HttpRequestMessage(HttpMethod.Post, Endpoint)
        {
            Content = new StringContent(body.ToJsonString(), Encoding.UTF8, "application/json"),
        };
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", apiKey);
        return await HttpCall.SendAsync(http, request, timeout, ct);
    }

    // An assistant turn carries its tool calls; a tool result quotes the call id (the API wants one result per id).
    private static JsonNode ToJson(ChatMessage m)
    {
        var node = new JsonObject { ["role"] = m.Role, ["content"] = m.Content };
        if (m.ToolCalls is { Count: > 0 } calls)
        {
            node["tool_calls"] = new JsonArray([.. calls.Select(c => (JsonNode)new JsonObject
            {
                ["id"] = c.Id,
                ["type"] = "function",
                ["function"] = new JsonObject { ["name"] = c.Name, ["arguments"] = c.Arguments },
            })]);
        }
        if (m.ToolCallId is not null) node["tool_call_id"] = m.ToolCallId;
        return node;
    }

    // Text and/or tool calls. DeepSeek reports its cache hits as prompt_cache_hit_tokens.
    private static ChatReply Parse(string text, int latencyMs)
    {
        try
        {
            using var doc = JsonDocument.Parse(text);
            var root = doc.RootElement;
            var message = root.GetProperty("choices")[0].GetProperty("message");
            var usage = root.GetProperty("usage");
            var calls = new List<ToolCall>();
            if (message.TryGetProperty("tool_calls", out var toolCalls) && toolCalls.ValueKind == JsonValueKind.Array)
            {
                foreach (var c in toolCalls.EnumerateArray())
                {
                    var function = c.GetProperty("function");
                    calls.Add(new ToolCall(c.GetProperty("id").GetString()!, function.GetProperty("name").GetString()!,
                        function.GetProperty("arguments").GetString()!));
                }
            }
            return new ChatReply(
                ReplyStatus.Ok,
                Text: message.TryGetProperty("content", out var content) && content.ValueKind == JsonValueKind.String ? content.GetString() : null,
                ToolCalls: calls,
                ReportedModel: root.TryGetProperty("model", out var m) ? m.GetString() : null,
                InputTokens: usage.GetProperty("prompt_tokens").GetInt32(),
                OutputTokens: usage.GetProperty("completion_tokens").GetInt32(),
                CachedTokens: Number(usage, "prompt_cache_hit_tokens"),
                ReasoningTokens: usage.TryGetProperty("completion_tokens_details", out var d) && d.ValueKind == JsonValueKind.Object
                    ? Number(d, "reasoning_tokens") : 0,
                LatencyMs: latencyMs,
                ReasoningReturned: message.TryGetProperty("reasoning_content", out var rc) && rc.ValueKind == JsonValueKind.String && rc.GetString()!.Length > 0);
        }
        catch (Exception e) when (HttpCall.IsShapeError(e))
        {
            return new ChatReply(ReplyStatus.Rejected, LatencyMs: latencyMs, Detail: "unexpected response shape");
        }
    }

    private static int Number(JsonElement parent, string name) =>
        parent.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.Number ? v.GetInt32() : 0;
}
