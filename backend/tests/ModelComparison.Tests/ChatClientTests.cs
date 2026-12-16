// The chat clients against a fake HTTP handler: Gemini's tool-call signatures go back with their calls, tool results
// go back grouped, the chat's two verifier prompts get JSON verdicts rewritten into lines, and DeepSeek's chat
// request keeps thinking off. No network, no key.

using System.Net;
using System.Text.Json.Nodes;
using ModelComparison.Clients;
using WoundRag.Core.Chat.Agent;
using WoundRag.Core.Chat.Checks;
using WoundRag.Core.Generation;

namespace ModelComparison.Tests;

public class ChatClientTests
{
    private static readonly TimeSpan Deadline = TimeSpan.FromSeconds(20);
    private static readonly ToolDefinition Search = new("search_guideline", "Search.",
        """{"type":"object","properties":{"query":{"type":"string"}},"required":["query"]}""");

    private sealed class Replies(params string[] bodies) : HttpMessageHandler
    {
        private readonly Queue<string> _bodies = new(bodies);
        public List<JsonNode> Sent { get; } = [];

        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            Sent.Add(JsonNode.Parse(await request.Content!.ReadAsStringAsync(ct))!);
            return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(_bodies.Dequeue()) };
        }
    }

    private const string Usage = "\"usageMetadata\":{\"promptTokenCount\":70,\"candidatesTokenCount\":20,\"cachedContentTokenCount\":10}";

    private static string GeminiParts(string parts) => $$"""{"candidates":[{"content":{"role":"model","parts":[{{parts}}]},"finishReason":"STOP"}],{{Usage}}}""";

    [Fact]
    public async Task Gemini_sends_each_tool_call_back_with_its_signature_and_groups_the_results()
    {
        var handler = new Replies(
            GeminiParts("""{"functionCall":{"name":"search_guideline","args":{"query":"offloading"},"id":"c1"},"thoughtSignature":"SIG1"},{"functionCall":{"name":"search_guideline","args":{"query":"footwear"},"id":"c2"}}"""),
            GeminiParts("""{"text":"- Offload the ulcer [S1]"}"""));
        var gemini = new GeminiGenerator(new HttpClient(handler), "gemini-3.8-flash", "low", "k", Deadline);
        ChatMessage[] start = [ChatMessage.System("instructions"), ChatMessage.User("question")];

        var first = await gemini.CompleteAsync(start, [Search], CancellationToken.None);
        Assert.Equal(["c1", "c2"], first.ToolCalls!.Select(c => c.Id));
        Assert.Equal("""{"query":"offloading"}""", first.ToolCalls![0].Arguments);
        Assert.Equal(10, first.CachedTokens);

        var second = await gemini.CompleteAsync(
            [.. start, ChatMessage.AssistantToolCalls(first.ToolCalls!, null), ChatMessage.Tool("c1", "[S1] passage"), ChatMessage.Tool("c2", "No match.")],
            [Search], CancellationToken.None);
        Assert.Equal("- Offload the ulcer [S1]", second.Text);

        var contents = handler.Sent[1]["contents"]!.AsArray();
        Assert.Equal(3, contents.Count);
        var model = contents[1]!;
        Assert.Equal("model", (string)model["role"]!);
        Assert.Equal("SIG1", (string)model["parts"]![0]!["thoughtSignature"]!);
        Assert.Null(model["parts"]![1]!["thoughtSignature"]); // Gemini gave none for the second call of the batch
        var results = contents[2]!["parts"]!.AsArray();
        Assert.Equal("user", (string)contents[2]!["role"]!);
        Assert.Equal(["c1", "c2"], results.Select(p => (string)p!["functionResponse"]!["id"]!));
        Assert.Equal("search_guideline", (string)results[0]!["functionResponse"]!["name"]!);
        Assert.Equal("[S1] passage", (string)results[0]!["functionResponse"]!["response"]!["result"]!);
        Assert.Equal("instructions", (string)handler.Sent[1]["systemInstruction"]!["parts"]![0]!["text"]!);
        Assert.Null(handler.Sent[1]["generationConfig"]!["responseSchema"]);
    }

    [Theory]
    [InlineData(true, "SUPPORTED", "1 SUPPORTED\n2 UNSUPPORTED\n")]
    [InlineData(false, "SAME", "1 SAME\n2 DIFFERENT\n")]
    public async Task Gemini_as_the_chat_verifier_answers_in_json_rewritten_into_verdict_lines(bool support, string pass, string lines)
    {
        var fail = support ? "UNSUPPORTED" : "DIFFERENT";
        var json = $$$"""[{"number":1,"verdict":"{{{pass}}}"},{"number":2,"verdict":"{{{fail}}}"}]""".Replace("\"", "\\\"");
        var handler = new Replies(GeminiParts($$"""{"text":"{{json}}"}"""));
        var gemini = new GeminiGenerator(new HttpClient(handler), "gemini-3.8-flash", "low", "k", Deadline);
        var instructions = support ? AnswerVerification.SupportInstructions : AnswerVerification.EquivalenceInstructions;

        var reply = await gemini.CompleteAsync([ChatMessage.System(instructions), ChatMessage.User("1. ...")], [], CancellationToken.None);

        Assert.Equal(lines, reply.Text);
        var config = handler.Sent[0]["generationConfig"]!;
        Assert.Equal("application/json", (string)config["responseMimeType"]!);
        Assert.Equal([pass, fail], config["responseSchema"]!["items"]!["properties"]!["verdict"]!["enum"]!.AsArray().Select(n => (string)n!));
        Assert.StartsWith(instructions, (string)handler.Sent[0]["systemInstruction"]!["parts"]![0]!["text"]!, StringComparison.Ordinal);
        var verdict = support ? AnswerVerification.ReadSupport(reply.Text!, 2) : AnswerVerification.ReadEquivalence(reply.Text!, 2);
        Assert.False(verdict.Passed);
    }

    [Fact]
    public async Task DeepSeek_chat_keeps_thinking_off_and_reads_tool_calls_and_cache_hits()
    {
        var handler = new Replies("""
            {"model":"deepseek-flash","choices":[{"message":{"role":"assistant","content":null,
              "tool_calls":[{"id":"t1","type":"function","function":{"name":"search_guideline","arguments":"{\"query\":\"pad\"}"}}]}}],
             "usage":{"prompt_tokens":900,"completion_tokens":12,"prompt_cache_hit_tokens":800}}
            """);
        var deepseek = new DeepSeekGenerator(new HttpClient(handler), "deepseek-flash", "k", Deadline);

        var reply = await deepseek.CompleteAsync([ChatMessage.System("s"), ChatMessage.User("q")], [Search], CancellationToken.None);

        Assert.Equal(ReplyStatus.Ok, reply.Status);
        Assert.Equal(("t1", "search_guideline", """{"query":"pad"}"""), (reply.ToolCalls![0].Id, reply.ToolCalls[0].Name, reply.ToolCalls[0].Arguments));
        Assert.Equal(800, reply.CachedTokens);
        var body = handler.Sent[0];
        Assert.Equal("disabled", (string)body["thinking"]!["type"]!);
        Assert.Equal(0, (int)body["temperature"]!);
        Assert.Equal("search_guideline", (string)body["tools"]![0]!["function"]!["name"]!);
    }
}
