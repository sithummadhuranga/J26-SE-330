// DeepSeek through its own OpenAI-format API (decision 92): deepseek-flash with thinking disabled, which DeepSeek
// documents and Stage 0 measured (0 reasoning tokens), and temperature 0 as today. One call per attempt, no retry.

using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using WoundRag.Core.Chat.Agent;
using WoundRag.Core.Generation;

namespace ModelComparison.Clients;

public sealed partial class DeepSeekGenerator(HttpClient http, string model, string apiKey, TimeSpan timeout) : ITextGenerator, IChatModel
{
    public const string Endpoint = "https://api.deepseek.com/chat/completions";

    public string Provider => "deepseek";

    public string Model => model;

    // Read from the last reply, for the cost: DeepSeek bills cache hits at a lower rate.
    public int LastCacheHitTokens { get; private set; }

    public async Task<GeneratorReply> GenerateAsync(PromptText prompt, CancellationToken ct)
    {
        var body = new JsonObject
        {
            ["model"] = model,
            ["messages"] = new JsonArray(
                new JsonObject { ["role"] = "system", ["content"] = prompt.System },
                new JsonObject { ["role"] = "user", ["content"] = prompt.User }),
            ["temperature"] = 0,
            ["stream"] = false,
            ["thinking"] = new JsonObject { ["type"] = "disabled" },
        };
        using var request = new HttpRequestMessage(HttpMethod.Post, Endpoint)
        {
            Content = new StringContent(body.ToJsonString(), Encoding.UTF8, "application/json"),
        };
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", apiKey);

        var sent = await HttpCall.SendAsync(http, request, timeout, ct);
        if (sent.Failure is { } f) return new GeneratorReply(f.Status, LatencyMs: sent.LatencyMs, Detail: f.Detail);
        var (reply, cacheHit) = Parse(sent.Text!, sent.LatencyMs);
        LastCacheHitTokens = cacheHit;
        return reply;
    }

    internal static (GeneratorReply Reply, int CacheHitTokens) Parse(string text, int latencyMs)
    {
        try
        {
            using var doc = JsonDocument.Parse(text);
            var root = doc.RootElement;
            var message = root.GetProperty("choices")[0].GetProperty("message");
            var usage = root.GetProperty("usage");
            var reasoning = usage.TryGetProperty("completion_tokens_details", out var d) && d.ValueKind == JsonValueKind.Object
                && d.TryGetProperty("reasoning_tokens", out var r) && r.ValueKind == JsonValueKind.Number ? r.GetInt32() : 0;
            var returned = message.TryGetProperty("reasoning_content", out var rc) && rc.ValueKind == JsonValueKind.String && rc.GetString()!.Length > 0;
            var cacheHit = usage.TryGetProperty("prompt_cache_hit_tokens", out var h) && h.ValueKind == JsonValueKind.Number ? h.GetInt32() : 0;
            return (new GeneratorReply(
                ReplyStatus.Ok,
                Text: message.TryGetProperty("content", out var c) && c.ValueKind == JsonValueKind.String ? c.GetString() : null,
                ReportedModel: root.TryGetProperty("model", out var m) ? m.GetString() : null,
                InputTokens: usage.GetProperty("prompt_tokens").GetInt32(),
                OutputTokens: usage.GetProperty("completion_tokens").GetInt32(),
                ReasoningTokens: reasoning,
                LatencyMs: latencyMs,
                ReasoningReturned: returned), cacheHit);
        }
        catch (Exception e) when (HttpCall.IsShapeError(e))
        {
            return (new GeneratorReply(ReplyStatus.Rejected, LatencyMs: latencyMs, Detail: "unexpected response shape"), 0);
        }
    }
}
