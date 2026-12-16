// DeepSeek as a chat model (IChatModel), for the chat comparison of 16 Dec 2026: the OpenAI chat format the service's
// chat already uses with Model Studio (messages, tools, tool_calls, tool results by call id), with DeepSeek's own
// "thinking": {"type": "disabled"} and temperature 0. Cache hits are reported by DeepSeek as prompt_cache_hit_tokens.

using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using WoundRag.Core.Chat.Agent;
using WoundRag.Core.Generation;

namespace ModelComparison.Clients;

public sealed partial class DeepSeekGenerator
{
    public async Task<ChatReply> CompleteAsync(IReadOnlyList<ChatMessage> messages, IReadOnlyList<ToolDefinition> tools, CancellationToken ct)
    {
        var body = new JsonObject
        {
            ["model"] = model,
            ["messages"] = new JsonArray([.. messages.Select(ToJson)]),
            ["temperature"] = 0,
            ["stream"] = false,
            ["thinking"] = new JsonObject { ["type"] = "disabled" },
        };
        if (tools.Count > 0)
        {
            body["tools"] = new JsonArray([.. tools.Select(t => (JsonNode)new JsonObject
            {
                ["type"] = "function",
                ["function"] = new JsonObject { ["name"] = t.Name, ["description"] = t.Description, ["parameters"] = JsonNode.Parse(t.ParametersSchema) },
            })]);
        }
        using var request = new HttpRequestMessage(HttpMethod.Post, Endpoint)
        {
            Content = new StringContent(body.ToJsonString(), Encoding.UTF8, "application/json"),
        };
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", apiKey);
        var sent = await HttpCall.SendAsync(http, request, timeout, ct);
        return sent.Failure is { } f ? new ChatReply(f.Status, LatencyMs: sent.LatencyMs, Detail: f.Detail) : ParseChat(sent.Text!, sent.LatencyMs);
    }

    internal static JsonNode ToJson(ChatMessage m)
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

    internal static ChatReply ParseChat(string text, int latencyMs)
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
            var reasoning = usage.TryGetProperty("completion_tokens_details", out var d) && d.ValueKind == JsonValueKind.Object
                && d.TryGetProperty("reasoning_tokens", out var r) && r.ValueKind == JsonValueKind.Number ? r.GetInt32() : 0;
            return new ChatReply(
                ReplyStatus.Ok,
                Text: message.TryGetProperty("content", out var content) && content.ValueKind == JsonValueKind.String ? content.GetString() : null,
                ToolCalls: calls,
                ReportedModel: root.TryGetProperty("model", out var m) ? m.GetString() : null,
                InputTokens: usage.GetProperty("prompt_tokens").GetInt32(),
                OutputTokens: usage.GetProperty("completion_tokens").GetInt32(),
                CachedTokens: usage.TryGetProperty("prompt_cache_hit_tokens", out var h) && h.ValueKind == JsonValueKind.Number ? h.GetInt32() : 0,
                ReasoningTokens: reasoning,
                LatencyMs: latencyMs,
                ReasoningReturned: message.TryGetProperty("reasoning_content", out var rc) && rc.ValueKind == JsonValueKind.String && rc.GetString()!.Length > 0);
        }
        catch (Exception e) when (HttpCall.IsShapeError(e))
        {
            return new ChatReply(ReplyStatus.Rejected, LatencyMs: latencyMs, Detail: "unexpected response shape");
        }
    }
}
