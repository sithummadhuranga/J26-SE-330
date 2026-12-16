// The protocol's support check (decision 94) with fixed checkers: the model that did not write checks, it can only
// block, every failure of the check serves extractive mode, and the setting turns it off. No network.

using RecommendationService.Tests.Fakes;
using WoundRag.Core.Chat.Agent;
using WoundRag.Core.Chat.Checks;
using WoundRag.Core.Generation;

namespace RecommendationService.Tests.Core;

public class ProtocolCheckTests
{
    private static readonly IReadOnlyDictionary<string, string> Passages = new Dictionary<string, string>(StringComparer.Ordinal)
    {
        ["S1"] = "Offload the ulcer.",
        ["S2"] = "Do not use a footbath.",
        ["S3"] = "Not cited by any statement.",
    };

    // Two statements: one under management, one under contraindications, numbered in that order.
    private static readonly AnswerResult Answer = new(null, new Dictionary<string, IReadOnlyList<AnswerItem>>(StringComparer.Ordinal)
    {
        [ResponseSections.Management] = [new AnswerItem("Offload the ulcer.", ["S1"])],
        [ResponseSections.Contraindications] = [new AnswerItem("Do not use a footbath.", ["S2"])],
        [ResponseSections.Trajectory] = [],
        [ResponseSections.AssessmentInstructions] = [],
    });

    private static readonly ITextGenerator Writer = new ScriptedWriter();

    private static GenerationResult Generated(string writerProvider = "test") =>
        new(GenerationModes.Generated, "the accepted text",
            [new AttemptRecord(1, writerProvider, "writer-model", AttemptOutcomes.Ok, new GeneratorReply(ReplyStatus.Ok, "the accepted text"), null)],
            Alert: false);

    private static Task<GenerationResult> Apply(ITextGenerator checker, GenerationResult? generation = null, bool enabled = true) =>
        new ProtocolCheck([Writer, checker], enabled).ApplyAsync(generation ?? Generated(), Answer, Passages, CancellationToken.None);

    [Fact]
    public async Task Every_statement_supported_keeps_the_generated_answer_and_records_the_check()
    {
        var checker = FixedChecker.Says("1 SUPPORTED\n2 SUPPORTED");
        var result = await Apply(checker);

        Assert.Equal((GenerationModes.Generated, "the accepted text", false), (result.Mode, result.Text, result.Alert));
        var check = Assert.IsType<CheckRecord>(result.Check);
        Assert.Equal(("checker", "fixed-checker", CheckOutcomes.Passed, (string?)null), (check.Provider, check.RequestedModel, check.Outcome, check.Problem));
        Assert.Equal(("fixed-checker-v1", 30, 4, 7), (check.Reply.ReportedModel, check.Reply.InputTokens, check.Reply.OutputTokens, check.Reply.LatencyMs));
    }

    [Fact]
    public async Task The_checker_sees_only_the_numbered_statements_and_the_passages_they_cite()
    {
        var checker = FixedChecker.Says("1 SUPPORTED\n2 SUPPORTED");
        await Apply(checker);

        var prompt = Assert.Single(checker.Prompts);
        Assert.Equal(AnswerVerification.SupportInstructions, prompt.System);
        Assert.Equal(AnswerVerification.SupportPrompt([.. ProtocolCheck.Statements(Answer)], Passages).User, prompt.User);
        Assert.Contains("1. Offload the ulcer. [S1]", prompt.User);
        Assert.Contains("2. Do not use a footbath. [S2]", prompt.User);
        Assert.DoesNotContain("Not cited by any statement.", prompt.User);
        Assert.DoesNotContain("Findings", prompt.User);
    }

    [Fact]
    public async Task One_unsupported_statement_serves_the_passages()
    {
        var result = await Apply(FixedChecker.Says("1 SUPPORTED\n2 UNSUPPORTED"));
        Assert.Equal((GenerationModes.Extractive, (string?)null, false), (result.Mode, result.Text, result.Alert));
        Assert.Equal((CheckOutcomes.Blocked, "statement 2: unsupported"), (result.Check!.Outcome, result.Check.Problem));
    }

    [Theory]
    [InlineData("1 SUPPORTED", "expected 2 verdict lines, got 1")]
    [InlineData("1 SUPPORTED\n2 PROBABLY", "line 2: unreadable verdict")]
    [InlineData("2 SUPPORTED\n1 SUPPORTED", "line 1: unreadable verdict")]
    [InlineData("", "expected 2 verdict lines, got 0")]
    public async Task An_unreadable_verdict_serves_the_passages(string text, string problem)
    {
        var result = await Apply(FixedChecker.Says(text));
        Assert.Equal(GenerationModes.Extractive, result.Mode);
        Assert.Equal((CheckOutcomes.Blocked, problem), (result.Check!.Outcome, result.Check.Problem));
    }

    [Fact]
    public async Task A_checker_that_is_down_serves_the_passages_without_an_alert()
    {
        var result = await Apply(new FixedChecker(new GeneratorReply(ReplyStatus.Unavailable, Detail: "timeout", LatencyMs: 18000)));
        Assert.Equal((GenerationModes.Extractive, false), (result.Mode, result.Alert));
        Assert.Equal((CheckOutcomes.Unavailable, "timeout"), (result.Check!.Outcome, result.Check.Problem));
    }

    [Fact]
    public async Task A_checker_that_refuses_serves_the_passages_and_raises_the_alert()
    {
        var result = await Apply(new FixedChecker(new GeneratorReply(ReplyStatus.Rejected, Detail: "HTTP 401")));
        Assert.Equal((GenerationModes.Extractive, true), (result.Mode, result.Alert));
        Assert.Equal((CheckOutcomes.Rejected, "HTTP 401"), (result.Check!.Outcome, result.Check.Problem));
    }

    [Fact]
    public async Task A_structured_checker_is_asked_for_support_verdicts_and_read_the_same_way()
    {
        var checker = new FixedVerdictChecker(new ChatReply(ReplyStatus.Ok, "1 SUPPORTED\n2 UNSUPPORTED", ReportedModel: "v", CachedTokens: 3));
        var result = await Apply(checker);

        var asked = Assert.Single(checker.Asked);
        Assert.Equal((AnswerVerification.Supported, AnswerVerification.Unsupported), (asked.Pass, asked.Fail));
        Assert.Equal(AnswerVerification.SupportInstructions, asked.Prompt.System);
        Assert.Equal((GenerationModes.Extractive, "statement 2: unsupported", 3), (result.Mode, result.Check!.Problem, result.Check.Reply.CachedTokens));
    }

    [Fact]
    public async Task Switched_off_the_check_asks_no_model_and_changes_nothing()
    {
        var checker = FixedChecker.Says("1 UNSUPPORTED\n2 UNSUPPORTED");
        var generation = Generated();
        var result = await Apply(checker, generation, enabled: false);
        Assert.Same(generation, result);
        Assert.Empty(checker.Prompts);
    }

    [Fact]
    public async Task An_extractive_result_is_not_checked()
    {
        var checker = FixedChecker.Says("1 SUPPORTED\n2 SUPPORTED");
        var extractive = new GenerationResult(GenerationModes.Extractive, null, [], Alert: false);
        Assert.Same(extractive, await Apply(checker, extractive));
        Assert.Empty(checker.Prompts);
    }

    [Fact]
    public void The_model_that_did_not_write_checks()
    {
        var deepSeek = new FixedChecker(new GeneratorReply(ReplyStatus.Ok), "deepseek");
        var gemini = new FixedChecker(new GeneratorReply(ReplyStatus.Ok), "google-gemini");
        var check = new ProtocolCheck([deepSeek, gemini], enabled: true);
        Assert.Same(gemini, check.CheckerFor("deepseek"));
        Assert.Same(deepSeek, check.CheckerFor("google-gemini"));
    }

    [Fact]
    public async Task When_the_fallback_wrote_the_first_model_checks_and_its_outage_serves_the_passages()
    {
        var deepSeek = new FixedChecker(new GeneratorReply(ReplyStatus.Unavailable, Detail: "HTTP 503"), "deepseek");
        var gemini = new FixedChecker(new GeneratorReply(ReplyStatus.Ok), "google-gemini");
        var result = await new ProtocolCheck([deepSeek, gemini], enabled: true)
            .ApplyAsync(Generated("google-gemini"), Answer, Passages, CancellationToken.None);

        Assert.Single(deepSeek.Prompts);
        Assert.Empty(gemini.Prompts);
        Assert.Equal((GenerationModes.Extractive, "deepseek", CheckOutcomes.Unavailable), (result.Mode, result.Check!.Provider, result.Check.Outcome));
    }

    [Fact]
    public void One_model_cannot_check_itself_but_no_models_means_nothing_is_generated()
    {
        Assert.Throws<ArgumentException>(() => new ProtocolCheck([Writer], enabled: true));
        Assert.False(new ProtocolCheck([], enabled: true).Models.Any());
        Assert.False(new ProtocolCheck([Writer], enabled: false).Enabled);
    }
}
