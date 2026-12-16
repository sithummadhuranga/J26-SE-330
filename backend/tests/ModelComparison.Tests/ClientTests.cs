// The comparison's Gemini and DeepSeek clients against a fake HTTP handler: what is sent, and how each answer or
// failure is reported. No network, no key.

using System.Net;
using System.Text.Json.Nodes;
using ModelComparison.Clients;
using WoundRag.Core.Generation;

namespace ModelComparison.Tests;

public class ClientTests
{
    private static readonly PromptText Prompt = new("instructions", "prompt");
    private static readonly TimeSpan Deadline = TimeSpan.FromSeconds(20);

    private sealed class FakeHandler(Func<CancellationToken, Task<HttpResponseMessage>> answer) : HttpMessageHandler
    {
        public List<HttpRequestMessage> Requests { get; } = [];
        public List<string> Bodies { get; } = [];

        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            Requests.Add(request);
            Bodies.Add(await request.Content!.ReadAsStringAsync(ct));
            return await answer(ct);
        }
    }

    private static FakeHandler Answer(HttpStatusCode status, string body = "{}") =>
        new(_ => Task.FromResult(new HttpResponseMessage(status) { Content = new StringContent(body) }));

    private static FakeHandler Hang() => new(async ct =>
    {
        await Task.Delay(Timeout.Infinite, ct);
        throw new InvalidOperationException("unreachable");
    });

    private const string GeminiOk = """
        {"candidates":[{"content":{"role":"model","parts":[{"text":"thinking out loud","thought":true},{"text":"## management\n"},{"text":"- Act [S1]"}]},
                        "finishReason":"STOP"}],
         "usageMetadata":{"promptTokenCount":40,"candidatesTokenCount":6,"thoughtsTokenCount":122,"totalTokenCount":168},
         "modelVersion":"gemini-3.8-flash"}
        """;

    private static GeminiGenerator Gemini(FakeHandler handler, TimeSpan? deadline = null) =>
        new(new HttpClient(handler), "gemini-3.8-flash", "low", "test-key", deadline ?? Deadline);

    [Fact]
    public async Task Gemini_is_called_natively_with_its_thinking_level_and_no_temperature()
    {
        var handler = Answer(HttpStatusCode.OK, GeminiOk);
        await Gemini(handler).GenerateAsync(Prompt, CancellationToken.None);

        var request = Assert.Single(handler.Requests);
        Assert.Equal("https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash:generateContent", request.RequestUri!.ToString());
        Assert.Equal("test-key", Assert.Single(request.Headers.GetValues("x-goog-api-key")));
        var body = JsonNode.Parse(handler.Bodies[0])!;
        Assert.Equal("instructions", (string)body["systemInstruction"]!["parts"]![0]!["text"]!);
        Assert.Equal("prompt", (string)body["contents"]![0]!["parts"]![0]!["text"]!);
        Assert.Equal("low", (string)body["generationConfig"]!["thinkingConfig"]!["thinkingLevel"]!);
        Assert.Null(body["generationConfig"]!["temperature"]);
        Assert.Null(body["generationConfig"]!["responseSchema"]);
    }

    [Fact]
    public async Task Gemini_as_checker_asks_for_schema_enforced_json()
    {
        var handler = Answer(HttpStatusCode.OK, GeminiOk);
        var checker = new GeminiGenerator(new HttpClient(handler), "gemini-3.8-flash", "low", "test-key", Deadline, GeminiVerdicts.SupportSchema());
        await checker.GenerateAsync(Prompt, CancellationToken.None);

        var config = JsonNode.Parse(handler.Bodies[0])!["generationConfig"]!;
        Assert.Equal("application/json", (string)config["responseMimeType"]!);
        Assert.Equal("ARRAY", (string)config["responseSchema"]!["type"]!);
        Assert.Equal(["SUPPORTED", "UNSUPPORTED"], config["responseSchema"]!["items"]!["properties"]!["verdict"]!["enum"]!.AsArray().Select(n => (string)n!));
    }

    [Fact]
    public async Task Gemini_answer_leaves_out_thoughts_and_reports_thinking_tokens()
    {
        var reply = await Gemini(Answer(HttpStatusCode.OK, GeminiOk)).GenerateAsync(Prompt, CancellationToken.None);
        Assert.Equal((ReplyStatus.Ok, "## management\n- Act [S1]", "gemini-3.8-flash", null), (reply.Status, reply.Text, reply.ReportedModel, reply.Detail));
        Assert.Equal((40, 6, 122), (reply.InputTokens, reply.OutputTokens, reply.ReasoningTokens));
    }

    [Theory]
    [InlineData("""{"candidates":[{"finishReason":"RECITATION"}],"usageMetadata":{"promptTokenCount":40}}""", "finishReason RECITATION")]
    [InlineData("""{"promptFeedback":{"blockReason":"SAFETY"},"usageMetadata":{"promptTokenCount":40}}""", "finishReason prompt blocked: SAFETY")]
    public async Task Gemini_stopping_without_text_is_an_empty_reply_with_its_reason(string body, string detail)
    {
        var reply = await Gemini(Answer(HttpStatusCode.OK, body)).GenerateAsync(Prompt, CancellationToken.None);
        Assert.Equal((ReplyStatus.Ok, (string?)null, detail), (reply.Status, reply.Text, reply.Detail));
    }

    [Theory]
    [InlineData(HttpStatusCode.TooManyRequests, ReplyStatus.Unavailable)]
    [InlineData(HttpStatusCode.ServiceUnavailable, ReplyStatus.Unavailable)]
    [InlineData(HttpStatusCode.BadRequest, ReplyStatus.Rejected)]
    [InlineData(HttpStatusCode.Forbidden, ReplyStatus.Rejected)]
    public async Task Http_failures_map_to_the_chain_statuses(HttpStatusCode status, ReplyStatus expected)
    {
        Assert.Equal(expected, (await Gemini(Answer(status)).GenerateAsync(Prompt, CancellationToken.None)).Status);
        var deepSeek = new DeepSeekGenerator(new HttpClient(Answer(status)), "deepseek-flash", "k", Deadline);
        Assert.Equal(expected, (await deepSeek.GenerateAsync(Prompt, CancellationToken.None)).Status);
    }

    [Fact]
    public async Task An_unexpected_body_is_a_rejection_and_a_hang_is_a_timeout()
    {
        var shape = await Gemini(Answer(HttpStatusCode.OK, """{"nothing":1}""")).GenerateAsync(Prompt, CancellationToken.None);
        Assert.Equal((ReplyStatus.Rejected, "unexpected response shape"), (shape.Status, shape.Detail));

        var hung = await Gemini(Hang(), TimeSpan.FromMilliseconds(50)).GenerateAsync(Prompt, CancellationToken.None);
        Assert.Equal((ReplyStatus.Unavailable, "timeout"), (hung.Status, hung.Detail));
    }

    [Fact]
    public async Task DeepSeek_is_called_with_thinking_disabled_and_temperature_0_and_reports_cache_hits()
    {
        var handler = Answer(HttpStatusCode.OK, """
            {"model":"deepseek-flash","choices":[{"message":{"role":"assistant","content":"1 SUPPORTED"}}],
             "usage":{"prompt_tokens":100,"completion_tokens":4,"prompt_cache_hit_tokens":64,"prompt_cache_miss_tokens":36}}
            """);
        var client = new DeepSeekGenerator(new HttpClient(handler), "deepseek-flash", "test-key", Deadline);
        var reply = await client.GenerateAsync(Prompt, CancellationToken.None);

        var request = Assert.Single(handler.Requests);
        Assert.Equal("https://api.deepseek.com/chat/completions", request.RequestUri!.ToString());
        Assert.Equal(("Bearer", "test-key"), (request.Headers.Authorization!.Scheme, request.Headers.Authorization.Parameter));
        var body = JsonNode.Parse(handler.Bodies[0])!;
        Assert.Equal("disabled", (string)body["thinking"]!["type"]!);
        Assert.Equal(0, (int)body["temperature"]!);
        Assert.Equal((ReplyStatus.Ok, "1 SUPPORTED", 100, 4, 0), (reply.Status, reply.Text, reply.InputTokens, reply.OutputTokens, reply.ReasoningTokens));
        Assert.Equal(64, client.LastCacheHitTokens);
    }
}
