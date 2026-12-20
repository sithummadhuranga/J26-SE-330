// The DeepSeek and Gemini adapters against a fake HTTP handler (decisions 98, 99): what each sends, and how each
// answer, tool call, verdict and failure is read. Reply shapes follow those measured live (13 and 16 Dec 2026).
// No network, no database, no key.

using System.Net;
using System.Text.Json.Nodes;
using WoundRag.Core.Chat.Agent;
using WoundRag.Core.Chat.Checks;
using WoundRag.Core.Generation;
using WoundRag.Infrastructure.Generation;

namespace RecommendationService.Tests.Infrastructure;

public class GenerationAdapterTests
{
    private static readonly PromptText Prompt = new("instructions", "prompt");
    private static readonly TimeSpan Deadline = TimeSpan.FromSeconds(20);
    private static readonly ToolDefinition Search = new("search_guideline", "Search.",
        """{"type":"object","properties":{"query":{"type":"string"}},"required":["query"]}""");

    private sealed class FakeHandler(Func<CancellationToken, Task<HttpResponseMessage>> answer) : HttpMessageHandler
    {
        public List<HttpRequestMessage> Requests { get; } = [];
        public List<JsonNode> Bodies { get; } = [];

        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            Requests.Add(request);
            Bodies.Add(JsonNode.Parse(await request.Content!.ReadAsStringAsync(ct))!);
            return await answer(ct);
        }
    }

    private static FakeHandler Answer(HttpStatusCode status, params string[] bodies)
    {
        var queue = new Queue<string>(bodies.Length == 0 ? ["{}"] : bodies);
        return new(_ => Task.FromResult(new HttpResponseMessage(status) { Content = new StringContent(queue.Count > 1 ? queue.Dequeue() : queue.Peek()) }));
    }

    private static FakeHandler Hang() => new(async ct =>
    {
        await Task.Delay(Timeout.Infinite, ct);
        throw new InvalidOperationException("unreachable");
    });

    private static GeminiGenerator Gemini(FakeHandler handler, TimeSpan? deadline = null) =>
        new(new HttpClient(handler), GenerationModels.GeminiModel, GenerationModels.GeminiThinking, "test-key", deadline ?? Deadline);

    private static DeepSeekGenerator DeepSeek(FakeHandler handler) => new(new HttpClient(handler), GenerationModels.DeepSeekModel, "test-key", Deadline);

    private static string GeminiParts(string parts) =>
        $$"""{"candidates":[{"content":{"role":"model","parts":[{{parts}}]},"finishReason":"STOP"}],"usageMetadata":{"promptTokenCount":70,"candidatesTokenCount":20,"cachedContentTokenCount":10,"thoughtsTokenCount":122},"modelVersion":"gemini-3.8-flash"}""";

    // DeepSeek ----------------------------------------------------------------------------------------------------

    [Fact]
    public async Task DeepSeek_is_called_with_thinking_disabled_and_temperature_0_and_reports_cache_hits()
    {
        var handler = Answer(HttpStatusCode.OK, """
            {"model":"deepseek-flash","choices":[{"message":{"role":"assistant","content":"## management\n- Act [S1]"}}],
             "usage":{"prompt_tokens":100,"completion_tokens":4,"prompt_cache_hit_tokens":64,"prompt_cache_miss_tokens":36}}
            """);
        var reply = await DeepSeek(handler).GenerateAsync(Prompt, CancellationToken.None);

        var request = Assert.Single(handler.Requests);
        Assert.Equal("https://api.deepseek.com/chat/completions", request.RequestUri!.ToString());
        Assert.Equal(("Bearer", "test-key"), (request.Headers.Authorization!.Scheme, request.Headers.Authorization.Parameter));
        var body = handler.Bodies[0];
        Assert.Equal(("deepseek-flash", "disabled", 0, false), ((string)body["model"]!, (string)body["thinking"]!["type"]!, (int)body["temperature"]!, (bool)body["stream"]!));
        Assert.Equal(["system", "user"], body["messages"]!.AsArray().Select(m => (string)m!["role"]!));
        Assert.Equal((ReplyStatus.Ok, "## management\n- Act [S1]", "deepseek-flash"), (reply.Status, reply.Text, reply.ReportedModel));
        Assert.Equal((100, 4, 0, 64), (reply.InputTokens, reply.OutputTokens, reply.ReasoningTokens, reply.CachedTokens));
    }

    [Fact]
    public async Task DeepSeek_chat_sends_tools_and_tool_results_and_reads_tool_calls()
    {
        var handler = Answer(HttpStatusCode.OK, """
            {"model":"deepseek-flash","choices":[{"message":{"role":"assistant","content":null,
              "tool_calls":[{"id":"t1","type":"function","function":{"name":"search_guideline","arguments":"{\"query\":\"pad\"}"}}]}}],
             "usage":{"prompt_tokens":900,"completion_tokens":12,"prompt_cache_hit_tokens":800}}
            """);
        ChatMessage[] messages =
        [
            ChatMessage.System("rules"), ChatMessage.User("question"),
            ChatMessage.AssistantToolCalls([new ToolCall("t0", "search_guideline", """{"query":"x"}""")], null), ChatMessage.Tool("t0", "[S2] passage"),
        ];

        var reply = await DeepSeek(handler).CompleteAsync(messages, [Search], CancellationToken.None);

        Assert.Equal(("t1", "search_guideline", """{"query":"pad"}"""), (reply.ToolCalls![0].Id, reply.ToolCalls[0].Name, reply.ToolCalls[0].Arguments));
        Assert.Null(reply.ToolCalls[0].Signature);
        Assert.Equal(800, reply.CachedTokens);
        var body = handler.Bodies[0];
        Assert.Equal("disabled", (string)body["thinking"]!["type"]!);
        Assert.Equal("search_guideline", (string)body["tools"]![0]!["function"]!["name"]!);
        var sent = body["messages"]!.AsArray();
        Assert.Equal("t0", (string)sent[2]!["tool_calls"]![0]!["id"]!);
        Assert.Equal(("tool", "t0"), ((string)sent[3]!["role"]!, (string)sent[3]!["tool_call_id"]!));
    }

    // Gemini ------------------------------------------------------------------------------------------------------

    [Fact]
    public async Task Gemini_is_called_natively_with_low_thinking_and_no_temperature_and_leaves_out_thoughts()
    {
        var handler = Answer(HttpStatusCode.OK, GeminiParts("""{"text":"thinking","thought":true},{"text":"## management\n"},{"text":"- Act [S1]"}"""));
        var reply = await Gemini(handler).GenerateAsync(Prompt, CancellationToken.None);

        var request = Assert.Single(handler.Requests);
        Assert.Equal("https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash:generateContent", request.RequestUri!.ToString());
        Assert.Equal("test-key", Assert.Single(request.Headers.GetValues("x-goog-api-key")));
        var body = handler.Bodies[0];
        Assert.Equal("instructions", (string)body["systemInstruction"]!["parts"]![0]!["text"]!);
        Assert.Equal(("user", "prompt"), ((string)body["contents"]![0]!["role"]!, (string)body["contents"]![0]!["parts"]![0]!["text"]!));
        Assert.Equal("low", (string)body["generationConfig"]!["thinkingConfig"]!["thinkingLevel"]!);
        Assert.Null(body["generationConfig"]!["temperature"]);
        Assert.Null(body["generationConfig"]!["responseSchema"]);
        Assert.Equal((ReplyStatus.Ok, "## management\n- Act [S1]", "gemini-3.8-flash", (string?)null), (reply.Status, reply.Text, reply.ReportedModel, reply.Detail));
        Assert.Equal((70, 20, 122, 10, true), (reply.InputTokens, reply.OutputTokens, reply.ReasoningTokens, reply.CachedTokens, reply.ReasoningReturned));
    }

    [Theory]
    [InlineData("""{"candidates":[{"finishReason":"RECITATION"}],"usageMetadata":{"promptTokenCount":40}}""", "finishReason RECITATION")]
    [InlineData("""{"promptFeedback":{"blockReason":"SAFETY"},"usageMetadata":{"promptTokenCount":40}}""", "finishReason prompt blocked: SAFETY")]
    public async Task Gemini_stopping_without_text_is_an_empty_reply_with_its_reason(string body, string detail)
    {
        var reply = await Gemini(Answer(HttpStatusCode.OK, body)).GenerateAsync(Prompt, CancellationToken.None);
        Assert.Equal((ReplyStatus.Ok, (string?)null, detail), (reply.Status, reply.Text, reply.Detail));
    }

    // Measured 16 Dec 2026: without the signature Gemini answers HTTP 400.
    [Fact]
    public async Task Gemini_returns_each_tool_call_with_its_signature_and_groups_the_results()
    {
        var handler = Answer(HttpStatusCode.OK,
            GeminiParts("""{"functionCall":{"name":"search_guideline","args":{"query":"offloading"},"id":"c1"},"thoughtSignature":"SIG1"},{"functionCall":{"name":"search_guideline","args":{"query":"footwear"},"id":"c2"}}"""),
            GeminiParts("""{"text":"- Offload the ulcer [S1]"}"""));
        var gemini = Gemini(handler);
        ChatMessage[] start = [ChatMessage.System("rules"), ChatMessage.User("question")];

        var first = await gemini.CompleteAsync(start, [Search], CancellationToken.None);
        Assert.Equal([("c1", "SIG1"), ("c2", (string?)null)], first.ToolCalls!.Select(c => (c.Id, c.Signature)));
        Assert.Equal("""{"query":"offloading"}""", first.ToolCalls![0].Arguments);
        Assert.Equal("search_guideline", (string)handler.Bodies[0]["tools"]![0]!["functionDeclarations"]![0]!["name"]!);

        var second = await gemini.CompleteAsync(
            [.. start, ChatMessage.AssistantToolCalls(first.ToolCalls!, null), ChatMessage.Tool("c1", "[S1] passage"), ChatMessage.Tool("c2", "No match.")],
            [Search], CancellationToken.None);
        Assert.Equal("- Offload the ulcer [S1]", second.Text);

        var contents = handler.Bodies[1]["contents"]!.AsArray();
        Assert.Equal(["user", "model", "user"], contents.Select(c => (string)c!["role"]!));
        Assert.Equal("SIG1", (string)contents[1]!["parts"]![0]!["thoughtSignature"]!);
        Assert.Equal("c1", (string)contents[1]!["parts"]![0]!["functionCall"]!["id"]!);
        Assert.Null(contents[1]!["parts"]![1]!["thoughtSignature"]);
        var results = contents[2]!["parts"]!.AsArray();
        Assert.Equal([("c1", "search_guideline", "[S1] passage"), ("c2", "search_guideline", "No match.")],
            results.Select(p => ((string)p!["functionResponse"]!["id"]!, (string)p["functionResponse"]!["name"]!, (string)p["functionResponse"]!["response"]!["result"]!)));
        Assert.Equal("rules", (string)handler.Bodies[1]["systemInstruction"]!["parts"]![0]!["text"]!);
    }

    [Fact]
    public async Task A_Gemini_call_without_an_id_gets_a_local_one_that_is_never_sent_back()
    {
        var handler = Answer(HttpStatusCode.OK,
            GeminiParts("""{"functionCall":{"name":"search_guideline","args":{"query":"x"}},"thoughtSignature":"S"}"""), GeminiParts("""{"text":"- a [S1]"}"""));
        var gemini = Gemini(handler);
        ChatMessage[] start = [ChatMessage.System("rules"), ChatMessage.User("q")];
        var call = Assert.Single((await gemini.CompleteAsync(start, [Search], CancellationToken.None)).ToolCalls!);

        await gemini.CompleteAsync([.. start, ChatMessage.AssistantToolCalls([call], null), ChatMessage.Tool(call.Id, "r")], [Search], CancellationToken.None);

        var contents = handler.Bodies[1]["contents"]!.AsArray();
        Assert.Null(contents[1]!["parts"]![0]!["functionCall"]!["id"]);
        Assert.Null(contents[2]!["parts"]![0]!["functionResponse"]!["id"]);
        Assert.Equal("search_guideline", (string)contents[2]!["parts"]![0]!["functionResponse"]!["name"]!);
    }

    [Theory]
    [InlineData(AnswerVerification.Supported, AnswerVerification.Unsupported, GeminiVerdicts.StatementNote)]
    [InlineData(AnswerVerification.Same, AnswerVerification.Different, GeminiVerdicts.PairNote)]
    public async Task Gemini_verdicts_are_asked_as_schema_enforced_json_and_returned_as_verdict_lines(string pass, string fail, string note)
    {
        var json = $$$"""[{"number":1,"verdict":"{{{pass}}}"},{"number":2,"verdict":"{{{fail}}}"}]""".Replace("\"", "\\\"");
        var handler = Answer(HttpStatusCode.OK, GeminiParts($$"""{"text":"{{json}}"}"""));

        var reply = await Gemini(handler).VerdictsAsync(new PromptText("check instructions", "1. ..."), pass, fail, CancellationToken.None);

        Assert.Equal($"1 {pass}\n2 {fail}\n", reply.Text);
        var body = handler.Bodies[0];
        Assert.Equal("check instructions" + note, (string)body["systemInstruction"]!["parts"]![0]!["text"]!);
        Assert.Equal("1. ...", (string)body["contents"]![0]!["parts"]![0]!["text"]!);
        Assert.Equal("application/json", (string)body["generationConfig"]!["responseMimeType"]!);
        Assert.Equal([pass, fail], body["generationConfig"]!["responseSchema"]!["items"]!["properties"]!["verdict"]!["enum"]!.AsArray().Select(n => (string)n!));
        Assert.Null(body["tools"]);
    }

    // Chat v3 (decision 100): talk and point verdicts in one schema-enforced object, returned as verdict lines.
    [Fact]
    public async Task Gemini_reply_verdicts_are_asked_as_one_json_object_and_returned_as_lines()
    {
        var json = """{"talk":"CLEAN","points":[{"number":1,"verdict":"SUPPORTED"}]}""".Replace("\"", "\\\"");
        var handler = Answer(HttpStatusCode.OK, GeminiParts($$"""{"text":"{{json}}"}"""));

        var reply = await Gemini(handler).ReplyVerdictsAsync(new PromptText("check instructions", "TALK: Hi."), withTalk: true, CancellationToken.None);

        Assert.Equal("TALK CLEAN\n1 SUPPORTED\n", reply.Text);
        var body = handler.Bodies[0];
        Assert.Equal("check instructions" + GeminiVerdicts.ReplyNote, (string)body["systemInstruction"]!["parts"]![0]!["text"]!);
        var schema = body["generationConfig"]!["responseSchema"]!;
        Assert.Equal(["talk", "points"], schema["required"]!.AsArray().Select(n => (string)n!));
        Assert.Equal([ReplyVerification.Clean, ReplyVerification.Clinical], schema["properties"]!["talk"]!["enum"]!.AsArray().Select(n => (string)n!));
        Assert.Null(body["tools"]);
    }

    // Both adapters ------------------------------------------------------------------------------------------------

    [Theory]
    [InlineData(HttpStatusCode.TooManyRequests, ReplyStatus.Unavailable)]
    [InlineData(HttpStatusCode.ServiceUnavailable, ReplyStatus.Unavailable)]
    [InlineData(HttpStatusCode.BadRequest, ReplyStatus.Rejected)]
    [InlineData(HttpStatusCode.Forbidden, ReplyStatus.Rejected)]
    public async Task Http_failures_map_to_the_chain_statuses(HttpStatusCode status, ReplyStatus expected)
    {
        Assert.Equal(expected, (await Gemini(Answer(status)).GenerateAsync(Prompt, CancellationToken.None)).Status);
        Assert.Equal(expected, (await DeepSeek(Answer(status)).GenerateAsync(Prompt, CancellationToken.None)).Status);
        Assert.Equal(expected, (await Gemini(Answer(status)).CompleteAsync([ChatMessage.User("q")], [], CancellationToken.None)).Status);
        Assert.Equal(expected, (await DeepSeek(Answer(status)).CompleteAsync([ChatMessage.User("q")], [], CancellationToken.None)).Status);
    }

    [Fact]
    public async Task An_unexpected_body_is_a_rejection_and_a_hang_is_a_timeout()
    {
        foreach (var reply in new[]
                 {
                     await Gemini(Answer(HttpStatusCode.OK, """{"nothing":1}""")).GenerateAsync(Prompt, CancellationToken.None),
                     await DeepSeek(Answer(HttpStatusCode.OK, """{"nothing":1}""")).GenerateAsync(Prompt, CancellationToken.None),
                 })
            Assert.Equal((ReplyStatus.Rejected, "unexpected response shape"), (reply.Status, reply.Detail));

        var hung = await Gemini(Hang(), TimeSpan.FromMilliseconds(50)).GenerateAsync(Prompt, CancellationToken.None);
        Assert.Equal((ReplyStatus.Unavailable, "timeout"), (hung.Status, hung.Detail));
    }
}
