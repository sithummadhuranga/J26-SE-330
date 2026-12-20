// The chat's use cases with an in-memory repository and scripted models: no database, no network. Every status is
// decided here, and every success body is checked against the draft chat schema.

using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using RecommendationService.Chat;
using RecommendationService.Configuration;
using RecommendationService.Contract;
using RecommendationService.Tests.Core.Chat;
using RecommendationService.Tests.Fakes;
using WoundRag.Core.Chat;
using WoundRag.Core.Chat.Agent;
using WoundRag.Core.Gating;
using WoundRag.Core.Generation;

namespace RecommendationService.Tests.Service;

public class ChatUseCaseTests
{
    private static readonly Guid CaseId = Guid.Parse("6f1d3c9e-8a2b-4c5d-9e0f-1a2b3c4d5e6f");
    internal static readonly ChatContract Contract = ChatContract.FromOutputDirectory();

    private sealed class World
    {
        public InMemoryCorpus Corpus { get; } = new() { Loaded = InMemoryCorpus.Frozen("T1") };
        public InMemoryChatRepository Chat { get; } = new();
        public List<ScriptedModel> Models { get; } = [];

        public World()
        {
            Chat.Answers.Add(new(Guid.NewGuid(), CaseId, 2, InMemoryCorpus.Version, "Findings: placeholder.", [GateFields.ProtectiveSensation],
                [GateFields.PedalPulses], [InMemoryChatRepository.Passage("S1", "A-R01"), InMemoryChatRepository.Passage("S2", "A-R02")]));
        }

        public ChatUseCase UseCase() => new(Chat, Corpus, new ConversationEngine([.. Models]), new ChatRequestReader(Contract),
            new RecommendationSettings("Host=unused", InMemoryCorpus.Version, new GenerationSettings(["deepseek"], TimeSpan.FromSeconds(20), false, null, null)),
            new FixedClock(new DateTimeOffset(2026, 10, 19, 9, 0, 0, TimeSpan.Zero)));

        public async Task<Guid> StartedAsync()
        {
            var r = await UseCase().StartAsync(StartBody(), CancellationToken.None);
            return Guid.Parse((string)Json(r)["sessionId"]!);
        }
    }

    private static string StartBody(Guid? caseId = null, int revision = 2) => $$"""{"caseId": "{{caseId ?? CaseId}}", "revision": {{revision}}}""";

    private static JsonObject Json(ChatResult r) => JsonNode.Parse(Encoding.UTF8.GetString(r.Body))!.AsObject();

    private static void AssertValid(string definition, ChatResult r)
    {
        using var doc = JsonDocument.Parse(r.Body);
        Assert.Empty(Contract.Problems(definition, doc.RootElement));
    }

    private static ScriptedModel Model(string name, params ChatReply[] replies) => new(replies) { Model = name };

    [Fact]
    public async Task A_session_starts_from_the_answer_and_starting_again_gives_the_same_one()
    {
        var world = new World();
        var first = await world.UseCase().StartAsync(StartBody(), CancellationToken.None);
        var again = await world.UseCase().StartAsync(StartBody(), CancellationToken.None);

        Assert.Equal((201, 200), (first.Status, again.Status));
        AssertValid("session", first);
        Assert.Equal((string)Json(first)["sessionId"]!, (string)Json(again)["sessionId"]!);
        Assert.Equal(CaseId.ToString(), (string)Json(first)["caseId"]!);
        Assert.Empty(Json(first)["turns"]!.AsArray());
    }

    [Theory]
    [InlineData("""{"caseId": "not-a-uuid", "revision": 2}""")]
    [InlineData("""{"caseId": "6f1d3c9e-8a2b-4c5d-9e0f-1a2b3c4d5e6f"}""")]
    [InlineData("""{"caseId": "6f1d3c9e-8a2b-4c5d-9e0f-1a2b3c4d5e6f", "revision": 2, "extra": 1}""")]
    [InlineData("not json")]
    public async Task A_start_body_outside_the_contract_is_a_422(string body)
    {
        var r = await new World().UseCase().StartAsync(body, CancellationToken.None);
        Assert.Equal(422, r.Status);
        Assert.Equal("validation_failed", (string)Json(r)["error"]!);
    }

    [Fact]
    public async Task No_answer_is_a_404_and_an_answer_from_another_corpus_is_a_409()
    {
        var world = new World();
        var missing = await world.UseCase().StartAsync(StartBody(revision: 3), CancellationToken.None);
        Assert.Equal((404, "no_answer"), (missing.Status, (string)Json(missing)["error"]!));

        world.Chat.Answers[0] = world.Chat.Answers[0] with { CorpusVersion = "other.r1" };
        var other = await world.UseCase().StartAsync(StartBody(), CancellationToken.None);
        Assert.Equal((409, "corpus_differs"), (other.Status, (string)Json(other)["error"]!));
    }

    [Fact]
    public async Task Without_the_frozen_corpus_the_chat_is_a_503()
    {
        var world = new World();
        world.Corpus.Loaded = null;
        Assert.Equal(503, (await world.UseCase().StartAsync(StartBody(), CancellationToken.None)).Status);
    }

    [Fact]
    public async Task A_question_is_answered_verified_stored_and_returned_with_its_citations()
    {
        var world = new World();
        var sessionId = await world.StartedAsync();
        world.Models.Add(Model("answerer", new ChatReply(ReplyStatus.Ok, Text: "TYPE: answer\nTALK: Here is what applies.\nDO: Point one [S1]\nCONSIDER: Point two [S2]")));
        world.Models.Add(Model("verifier", new ChatReply(ReplyStatus.Ok, Text: "TALK CLEAN\n1 SUPPORTED\n2 SUPPORTED")));

        var r = await world.UseCase().AskAsync(sessionId, """{"question": "What applies to offloading?"}""", CancellationToken.None);

        Assert.Equal(200, r.Status);
        AssertValid("turn", r);
        var turn = Json(r);
        Assert.Equal((1, ChatOutcome.Answered), ((int)turn["turn"]!, (string)turn["outcome"]!));
        Assert.Equal(["Point one", "Point two"], turn["statements"]!.AsArray().Select(s => (string)s!["text"]!));
        Assert.Equal(["S1", "S2"], turn["citations"]!.AsObject().Select(kv => kv.Key));
        Assert.Equal("A-R01", (string)turn["citations"]!["S1"]!["chunkId"]!);
        Assert.Contains(turn["notices"]!.AsArray(), n => ((string)n!).Contains("pedal pulses", StringComparison.Ordinal));
        Assert.Single(world.Chat.SavedTurns);
        Assert.Equal(("answer", "Here is what applies."), ((string)turn["type"]!, (string)turn["talk"]!));
        Assert.Equal(["do", "consider"], turn["statements"]!.AsArray().Select(s => (string)s!["kind"]!));
        Assert.Equal(["Do now", "Consider"], turn["headings"]!.AsObject().Select(kv => (string)kv.Value!));
        Assert.Contains(turn["notices"]!.AsArray(), n => ((string)n!).StartsWith("Guideline information (IWGDF 2023)", StringComparison.Ordinal));

        var session = await world.UseCase().GetAsync(sessionId, CancellationToken.None);
        AssertValid("session", session);
        Assert.Single(Json(session)["turns"]!.AsArray());
    }

    [Fact]
    public async Task The_model_never_sees_the_withheld_fields_and_its_search_is_gated_on_the_observed_ones()
    {
        var world = new World();
        var sessionId = await world.StartedAsync();
        var answerer = Model("answerer",
            new ChatReply(ReplyStatus.Ok, ToolCalls: [new ToolCall("c1", GuidelineSearchTool.Name, """{"query": "offloading"}""")]),
            new ChatReply(ReplyStatus.Ok, Text: "TYPE: not_covered"));
        world.Models.Add(answerer);
        world.Models.Add(Model("verifier"));

        var r = await world.UseCase().AskAsync(sessionId, """{"question": "And offloading?"}""", CancellationToken.None);

        Assert.Equal(ChatOutcome.NotCovered, (string)Json(r)["outcome"]!);
        var (query, observed) = Assert.Single(world.Chat.Searches);
        Assert.Equal("offloading", query);
        Assert.Equal([GateFields.ProtectiveSensation], observed);
        Assert.All(answerer.Received.SelectMany(m => m), m => Assert.DoesNotContain(GateFields.PedalPulses, m.Content ?? ""));
    }

    [Fact]
    public async Task Without_models_a_question_is_stored_as_unavailable_not_failed()
    {
        var world = new World();
        var sessionId = await world.StartedAsync();
        var r = await world.UseCase().AskAsync(sessionId, """{"question": "What now?"}""", CancellationToken.None);

        Assert.Equal(200, r.Status);
        AssertValid("turn", r);
        Assert.Equal(ChatOutcome.Unavailable, (string)Json(r)["outcome"]!);
        Assert.NotNull((string?)Json(r)["message"]);
    }

    [Fact]
    public async Task Identifiers_in_a_question_are_removed_before_it_is_stored_or_sent()
    {
        var world = new World();
        var sessionId = await world.StartedAsync();
        var answerer = Model("answerer", new ChatReply(ReplyStatus.Ok, Text: "TYPE: out_of_scope\nREASON: dose"));
        world.Models.Add(answerer);
        world.Models.Add(Model("verifier"));

        var r = await world.UseCase().AskAsync(sessionId, """{"question": "Mr Perera, phone 0771234567, what dose?"}""", CancellationToken.None);

        var turn = Json(r);
        Assert.Equal(["name", "number"], turn["removed"]!.AsArray().Select(x => (string)x!));
        Assert.DoesNotContain("Perera", (string)turn["question"]!);
        Assert.All(answerer.Received.SelectMany(m => m), m => Assert.DoesNotContain("0771234567", m.Content ?? ""));
        Assert.DoesNotContain("Perera", world.Chat.SavedTurns[0].Turn.Scrub.Text);
        Assert.Equal(("out_of_scope", "dose"), ((string)turn["type"]!, (string)turn["reason"]!));
        Assert.StartsWith("I can't recommend a medicine or a dose", (string)turn["message"]!);
        AssertValid("turn", r);
    }

    // Chat v3: a greeting is a chat turn (talk only), a vague question a clarify turn; both fit contract 0.2.
    [Fact]
    public async Task A_greeting_is_a_chat_turn_and_a_vague_question_a_clarify_turn()
    {
        var world = new World();
        var sessionId = await world.StartedAsync();
        world.Models.Add(Model("answerer",
            new ChatReply(ReplyStatus.Ok, Text: "TYPE: chat\nTALK: Hello. What would you like to know?"),
            new ChatReply(ReplyStatus.Ok, Text: "TYPE: clarify\nTALK: Which part would you like to know about?\nASSESS: Check the pulses [S2]")));
        world.Models.Add(Model("verifier", new ChatReply(ReplyStatus.Ok, Text: "TALK CLEAN"), new ChatReply(ReplyStatus.Ok, Text: "TALK CLEAN\n1 SUPPORTED")));

        var hello = await world.UseCase().AskAsync(sessionId, """{"question": "hi"}""", CancellationToken.None);
        AssertValid("turn", hello);
        Assert.Equal((ChatOutcome.Chat, "chat", "Hello. What would you like to know?"),
            ((string)Json(hello)["outcome"]!, (string)Json(hello)["type"]!, (string)Json(hello)["talk"]!));
        Assert.Empty(Json(hello)["statements"]!.AsArray());
        Assert.Null(Json(hello)["headings"]);
        Assert.Null(Json(hello)["message"]);

        var vague = await world.UseCase().AskAsync(sessionId, """{"question": "what now?"}""", CancellationToken.None);
        AssertValid("turn", vague);
        Assert.Equal(ChatOutcome.Clarify, (string)Json(vague)["outcome"]!);
        Assert.Equal("assess", (string)Json(vague)["statements"]![0]!["kind"]!);
        Assert.Equal("Assess next", (string)Json(vague)["headings"]!["assess"]!);
        AssertValid("session", await world.UseCase().GetAsync(sessionId, CancellationToken.None));
    }

    // The next turn's history shows the model its earlier reply in the v3 format, from what was stored.
    [Fact]
    public async Task The_next_turn_shows_the_model_its_stored_reply_in_the_v3_format()
    {
        var world = new World();
        var sessionId = await world.StartedAsync();
        var answerer = Model("answerer",
            new ChatReply(ReplyStatus.Ok, Text: "TYPE: answer\nTALK: Here it is.\nAVOID: Do not do it [S1]"),
            new ChatReply(ReplyStatus.Ok, Text: "TYPE: chat\nTALK: You are welcome."));
        world.Models.Add(answerer);
        world.Models.Add(Model("verifier", new ChatReply(ReplyStatus.Ok, Text: "TALK CLEAN\n1 SUPPORTED"), new ChatReply(ReplyStatus.Ok, Text: "TALK CLEAN")));

        await world.UseCase().AskAsync(sessionId, """{"question": "What should be avoided?"}""", CancellationToken.None);
        await world.UseCase().AskAsync(sessionId, """{"question": "thanks"}""", CancellationToken.None);

        var second = answerer.Received[1];
        Assert.Equal("<clinician_question>What should be avoided?</clinician_question>", second[1].Content);
        Assert.Equal("TYPE: answer\nTALK: Here it is.\nAVOID: Do not do it [S1]", second[2].Content);
    }

    // Phone test, 20 Dec 2026: asking to translate the earlier answer shows its stored points again in Sinhala, from
    // what was stored, as a turn that fits contract 0.2; the answering model is not asked again.
    [Fact]
    public async Task A_request_to_translate_the_earlier_answer_shows_its_stored_points_in_that_language()
    {
        var world = new World();
        var sessionId = await world.StartedAsync();
        var answerer = Model("answerer",
            new ChatReply(ReplyStatus.Ok, Text: "TYPE: answer\nTALK: Here it is.\nAVOID: Do not do it [S1]"),
            new ChatReply(ReplyStatus.Ok, Text: "TALK: මෙන්න.\nAVOID: එය නොකරන්න [S1]"));
        world.Models.Add(answerer);
        world.Models.Add(Model("verifier", new ChatReply(ReplyStatus.Ok, Text: "TALK CLEAN\n1 SUPPORTED"), new ChatReply(ReplyStatus.Ok, Text: "1 SAME\n2 SAME")));

        await world.UseCase().AskAsync(sessionId, """{"question": "What should be avoided?"}""", CancellationToken.None);
        var translated = await world.UseCase().AskAsync(sessionId,
            """{"question": "can you give me those previously told recommendations translated to sinhala pls", "language": "auto"}""",
            CancellationToken.None);

        Assert.Equal(200, translated.Status);
        AssertValid("turn", translated);
        var body = Json(translated);
        Assert.Equal((ChatOutcome.Answered, "answer", "si", "si"),
            ((string)body["outcome"]!, (string)body["type"]!, (string)body["language"]!, (string)body["shownLanguage"]!));
        Assert.Equal("මෙන්න.", (string)body["talk"]!);
        var point = body["statements"]![0]!;
        Assert.Equal(("එය නොකරන්න", "avoid", "S1"), ((string)point["text"]!, (string)point["kind"]!, (string)point["cite"]![0]!));
        Assert.Equal("Do not do it", (string)body["english"]![0]!["text"]!);
        Assert.Equal(2, answerer.Received.Count);
        Assert.DoesNotContain(answerer.Received[1], m => m.Content!.Contains("<clinician_question>", StringComparison.Ordinal));
        AssertValid("session", await world.UseCase().GetAsync(sessionId, CancellationToken.None));
    }

    [Fact]
    public async Task An_unknown_session_is_a_404_a_bad_question_a_422_and_a_taken_turn_a_409()
    {
        var world = new World();
        Assert.Equal(404, (await world.UseCase().GetAsync(Guid.NewGuid(), CancellationToken.None)).Status);
        Assert.Equal(404, (await world.UseCase().AskAsync(Guid.NewGuid(), """{"question": "x"}""", CancellationToken.None)).Status);

        var sessionId = await world.StartedAsync();
        Assert.Equal(422, (await world.UseCase().AskAsync(sessionId, """{"question": "   "}""", CancellationToken.None)).Status);
        Assert.Equal(422, (await world.UseCase().AskAsync(sessionId, """{"question": "x", "language": "fr"}""", CancellationToken.None)).Status);

        world.Chat.NextTurnTaken = true;
        var taken = await world.UseCase().AskAsync(sessionId, """{"question": "What now?"}""", CancellationToken.None);
        Assert.Equal((409, "turn_conflict"), (taken.Status, (string)Json(taken)["error"]!));
    }
}
