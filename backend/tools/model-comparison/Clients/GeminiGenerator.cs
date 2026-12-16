// Gemini through Google's own generateContent API, not the OpenAI-compatible one: measured on 13 Dec 2026, the
// compatible endpoint accepts reasoning_effort "none" for gemini-3.8-flash but still thinks, and hides the thinking
// tokens; the native API reports them as thoughtsTokenCount (decision 93). One call per attempt, no retry.

using System.Diagnostics;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using WoundRag.Core.Chat.Agent;
using WoundRag.Core.Generation;

namespace ModelComparison.Clients;

// responseSchema: when set (Gemini as the support checker, decision of 14 Dec 2026, option A), Google enforces JSON of
// that shape; GeminiVerdicts turns it into the strict verdict lines the unchanged reader expects.
public sealed partial class GeminiGenerator(HttpClient http, string model, string thinkingLevel, string apiKey, TimeSpan timeout,
    JsonObject? responseSchema = null) : ITextGenerator, IChatModel
{
    public const string Endpoint = "https://generativelanguage.googleapis.com/v1beta/models/";

    public string Provider => "google-gemini";

    public string Model => model;

    public string ThinkingLevel => thinkingLevel;

    public bool JsonVerdicts => responseSchema is not null;

    public async Task<GeneratorReply> GenerateAsync(PromptText prompt, CancellationToken ct)
    {
        // Temperature is left at the model's default: Google advises against lowering it on Gemini 3 (decision 93).
        var body = new JsonObject
        {
            ["systemInstruction"] = new JsonObject { ["parts"] = new JsonArray(new JsonObject { ["text"] = prompt.System }) },
            ["contents"] = new JsonArray(new JsonObject
            {
                ["role"] = "user",
                ["parts"] = new JsonArray(new JsonObject { ["text"] = prompt.User }),
            }),
            ["generationConfig"] = new JsonObject { ["thinkingConfig"] = new JsonObject { ["thinkingLevel"] = thinkingLevel } },
        };
        if (responseSchema is not null)
        {
            var config = body["generationConfig"]!.AsObject();
            config["responseMimeType"] = "application/json";
            config["responseSchema"] = responseSchema.DeepClone();
        }
        using var request = new HttpRequestMessage(HttpMethod.Post, new Uri($"{Endpoint}{model}:generateContent"))
        {
            Content = new StringContent(body.ToJsonString(), Encoding.UTF8, "application/json"),
        };
        request.Headers.Add("x-goog-api-key", apiKey);

        var sent = await HttpCall.SendAsync(http, request, timeout, ct);
        return sent.Failure is { } f ? new GeneratorReply(f.Status, LatencyMs: sent.LatencyMs, Detail: f.Detail) : Parse(sent.Text!, sent.LatencyMs);
    }

    // A reply without text (a safety or recitation stop) comes back Ok with no text and the stop reason as the detail:
    // the chain then records "empty reply" and never asks another model, as for any other empty answer.
    internal static GeneratorReply Parse(string text, int latencyMs)
    {
        try
        {
            using var doc = JsonDocument.Parse(text);
            var root = doc.RootElement;
            var usage = root.GetProperty("usageMetadata");
            string? answer = null;
            string? stop = null;
            if (root.TryGetProperty("candidates", out var candidates) && candidates.GetArrayLength() > 0)
            {
                var candidate = candidates[0];
                stop = candidate.TryGetProperty("finishReason", out var fr) ? fr.GetString() : null;
                if (candidate.TryGetProperty("content", out var content) && content.TryGetProperty("parts", out var parts))
                {
                    // Thought summaries are only sent when asked for; any that come back are never part of the answer.
                    var texts = parts.EnumerateArray()
                        .Where(p => !(p.TryGetProperty("thought", out var t) && t.ValueKind == JsonValueKind.True))
                        .Where(p => p.TryGetProperty("text", out _))
                        .Select(p => p.GetProperty("text").GetString());
                    answer = string.Concat(texts);
                }
            }
            else if (root.TryGetProperty("promptFeedback", out var feedback) && feedback.TryGetProperty("blockReason", out var block))
                stop = "prompt blocked: " + block.GetString();

            return new GeneratorReply(
                ReplyStatus.Ok,
                Text: string.IsNullOrEmpty(answer) ? null : answer,
                ReportedModel: root.TryGetProperty("modelVersion", out var mv) ? mv.GetString() : null,
                InputTokens: Int(usage, "promptTokenCount"),
                OutputTokens: Int(usage, "candidatesTokenCount"),
                ReasoningTokens: Int(usage, "thoughtsTokenCount"),
                LatencyMs: latencyMs,
                Detail: stop is null or "STOP" ? null : "finishReason " + stop);
        }
        catch (Exception e) when (HttpCall.IsShapeError(e))
        {
            return new GeneratorReply(ReplyStatus.Rejected, LatencyMs: latencyMs, Detail: "unexpected response shape");
        }
    }

    private static int Int(JsonElement usage, string name) =>
        usage.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.Number ? v.GetInt32() : 0;
}

// The shared POST: a deadline per attempt, and failures as statuses the chain understands.
internal static class HttpCall
{
    public static async Task<(string? Text, (ReplyStatus Status, string Detail)? Failure, int LatencyMs)> SendAsync(HttpClient http,
        HttpRequestMessage request, TimeSpan timeout, CancellationToken ct)
    {
        using var deadline = CancellationTokenSource.CreateLinkedTokenSource(ct);
        deadline.CancelAfter(timeout);
        var clock = Stopwatch.StartNew();
        try
        {
            using var response = await http.SendAsync(request, deadline.Token);
            var text = await response.Content.ReadAsStringAsync(deadline.Token);
            var latencyMs = (int)clock.ElapsedMilliseconds;
            if (!response.IsSuccessStatusCode)
            {
                var status = (int)response.StatusCode;
                return (null, (GenerationChain.StatusForHttpFailure(status), $"HTTP {status}"), latencyMs);
            }
            return (text, null, latencyMs);
        }
        catch (OperationCanceledException) when (!ct.IsCancellationRequested)
        {
            return (null, (ReplyStatus.Unavailable, "timeout"), (int)clock.ElapsedMilliseconds);
        }
        catch (HttpRequestException e)
        {
            return (null, (ReplyStatus.Unavailable, $"connection failure: {e.HttpRequestError}"), (int)clock.ElapsedMilliseconds);
        }
    }

    public static bool IsShapeError(Exception e) =>
        e is JsonException or KeyNotFoundException or InvalidOperationException or IndexOutOfRangeException or ArgumentOutOfRangeException;
}
