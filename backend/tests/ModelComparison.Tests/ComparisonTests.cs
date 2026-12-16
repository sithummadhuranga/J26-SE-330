// The comparison's rules with scripted models: what is shown after each outcome, that the checker only runs on an
// answer that passed provenance, the cost ceiling, the blind rating sheet, and that the approved prompt v2 keeps the v1 safety rules.

using WoundRag.Core.Chat.Agent;
using WoundRag.Core.Composition;
using WoundRag.Core.Generation;

namespace ModelComparison.Tests;

public class ComparisonTests
{
    private sealed class Scripted(string model, params GeneratorReply[] replies) : ITextGenerator
    {
        private readonly Queue<GeneratorReply> _replies = new(replies);
        public int Calls { get; private set; }
        public string Provider => "test";
        public string Model => model;

        public Task<GeneratorReply> GenerateAsync(PromptText prompt, CancellationToken ct)
        {
            Calls++;
            return Task.FromResult(_replies.Dequeue());
        }
    }

    // A checker that offers structured verdicts, as the service's Gemini adapter does.
    private sealed class VerdictChecker(string verdictLines) : ITextGenerator, IVerdictModel
    {
        public List<(string Pass, string Fail)> Asked { get; } = [];
        public string Provider => "test";
        public string Model => "gemini-3.8-flash";

        public Task<GeneratorReply> GenerateAsync(PromptText prompt, CancellationToken ct) =>
            throw new InvalidOperationException("a verdict checker was asked for plain text");

        public Task<ChatReply> VerdictsAsync(PromptText prompt, string pass, string fail, CancellationToken ct)
        {
            Asked.Add((pass, fail));
            return Task.FromResult(new ChatReply(ReplyStatus.Ok, Text: verdictLines, InputTokens: 500, OutputTokens: 20));
        }
    }

    [Fact]
    public async Task A_verdict_checker_is_asked_for_structured_support_verdicts()
    {
        var checker = new VerdictChecker("1 SUPPORTED\n2 SUPPORTED\n");
        var record = (await new Comparison(new Ledger(5)).RunAsync(Setup(new Scripted("deepseek-flash", Ok(Good)), checker), Case, 1, "v1", CancellationToken.None))!;
        Assert.Equal((CheckerOutcomes.Passed, GenerationModes.Generated), (record.CheckerOutcome, record.FinalMode));
        Assert.Equal([("SUPPORTED", "UNSUPPORTED")], checker.Asked);
    }

    private static readonly CasePrompt Case = new("case-x", "Findings: test.",
        [new DeliveredPassage("S1", ResponseSections.Management, Passage("c1")), new DeliveredPassage("S2", ResponseSections.Contraindications, Passage("c2"))],
        [new PromptSection(ResponseSections.Management, [new TaggedPassage("S1", "Header\nOffload the ulcer.")]),
         new PromptSection(ResponseSections.Contraindications, [new TaggedPassage("S2", "Header\nDo not use honey.")]),
         new PromptSection(ResponseSections.Trajectory, []), new PromptSection(ResponseSections.AssessmentInstructions, [])]);

    private static Passage Passage(string id) =>
        new(id, "h-" + id, "RECOMMENDATION", "Offloading", 1, null, null, false, null, null, null, "Header", "Header\nText of " + id);

    private const string Good = "## management\n- Offload the ulcer [S1]\n## contraindications\n- Do not use honey [S2]\n## trajectory\n## assessmentInstructions";

    private static GeneratorReply Ok(string text) => new(ReplyStatus.Ok, Text: text, InputTokens: 1000, OutputTokens: 100);

    private static Setup Setup(ITextGenerator writer, ITextGenerator checker) => new("s", writer, checker, "low");

    [Fact]
    public async Task A_passing_answer_and_a_clean_check_is_shown_as_generated()
    {
        var checker = new Scripted("deepseek-flash", Ok("1 SUPPORTED\n2 SUPPORTED"));
        var record = (await new Comparison(new Ledger(5)).RunAsync(Setup(new Scripted("gemini-3.8-flash", Ok(Good)), checker), Case, 1, "v1", CancellationToken.None))!;
        Assert.Equal((AttemptOutcomes.Ok, CheckerOutcomes.Passed, GenerationModes.Generated), (record.Outcome, record.CheckerOutcome, record.FinalMode));
        Assert.Equal(1, record.StatementsPerSection[ResponseSections.Management]);
    }

    [Fact]
    public async Task One_unsupported_statement_blocks_the_whole_answer()
    {
        var checker = new Scripted("deepseek-flash", Ok("1 SUPPORTED\n2 UNSUPPORTED"));
        var record = (await new Comparison(new Ledger(5)).RunAsync(Setup(new Scripted("gemini-3.8-flash", Ok(Good)), checker), Case, 1, "v1", CancellationToken.None))!;
        Assert.Equal((CheckerOutcomes.Blocked, "statement 2: unsupported", GenerationModes.Extractive), (record.CheckerOutcome, record.CheckerProblem, record.FinalMode));
    }

    [Fact]
    public async Task A_forged_tag_fails_provenance_and_the_checker_is_never_asked()
    {
        var checker = new Scripted("deepseek-flash");
        var forged = Good.Replace("[S2]", "[S9]");
        var record = (await new Comparison(new Ledger(5)).RunAsync(Setup(new Scripted("gemini-3.8-flash", Ok(forged)), checker), Case, 1, "v1", CancellationToken.None))!;
        Assert.Equal((AttemptOutcomes.ProvenanceFailed, CheckerOutcomes.NotRun, GenerationModes.Extractive), (record.Outcome, record.CheckerOutcome, record.FinalMode));
        Assert.Equal(0, checker.Calls);
    }

    [Fact]
    public async Task An_outage_is_recorded_and_no_other_model_is_tried()
    {
        var checker = new Scripted("deepseek-flash");
        var writer = new Scripted("gemini-3.8-flash", new GeneratorReply(ReplyStatus.Unavailable, Detail: "HTTP 503"));
        var record = (await new Comparison(new Ledger(5)).RunAsync(Setup(writer, checker), Case, 1, "v1", CancellationToken.None))!;
        Assert.Equal((AttemptOutcomes.Unavailable, "HTTP 503", GenerationModes.Extractive), (record.Outcome, record.Detail, record.FinalMode));
        Assert.Equal(0, checker.Calls);
    }

    [Fact]
    public async Task The_ceiling_stops_a_run_before_any_call()
    {
        var writer = new Scripted("gemini-3.8-flash");
        Assert.Null(await new Comparison(new Ledger(0.01m)).RunAsync(Setup(writer, new Scripted("deepseek-flash")), Case, 1, "v1", CancellationToken.None));
        Assert.Equal(0, writer.Calls);
    }

    [Fact]
    public void Cost_counts_thinking_as_output_and_cache_hits_at_their_rate()
    {
        // gemini-3.5-flash-lite: 0.30 in, 2.50 out per million; 1,000 in, 100 out, 900 thinking.
        Assert.Equal(0.0028m, Prices.Cost("gemini-3.5-flash-lite", 1000, 0, 100, 900));
        // deepseek-flash peak: 0.30 miss, 0.006 hit, 1.20 out; 1,000 in of which 600 hit, 100 out.
        Assert.Equal(0.0002436m, Prices.Cost("deepseek-flash", 1000, 600, 100, 0));
        Assert.Throws<ArgumentException>(() => Prices.Cost("gpt-x", 1, 0, 1, 0));
    }

    [Fact]
    public async Task The_rating_sheet_names_no_model_and_its_key_maps_every_item_back()
    {
        var comparison = new Comparison(new Ledger(5));
        var a = (await comparison.RunAsync(new Setup("setup-a", new Scripted("gemini-3.8-flash", Ok(Good)), new Scripted("deepseek-flash", Ok("1 SUPPORTED\n2 SUPPORTED")), "low"), Case, 1, "v1", CancellationToken.None))!;
        var b = (await comparison.RunAsync(new Setup("setup-b", new Scripted("deepseek-flash", Ok(Good)), new Scripted("gemini-3.8-flash", Ok("1 SUPPORTED\n2 SUPPORTED")), "off"), Case, 1, "v1", CancellationToken.None))!;

        var (sheet, key) = Reports.RatingSheet([a, b], [Case], seed: 7);
        Assert.DoesNotContain("gemini", sheet, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("deepseek", sheet, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("setup-", sheet, StringComparison.Ordinal);
        // Cited passages hold line breaks inside their quoted cell, so items are counted by ID, not by line.
        Assert.Equal(["R001", "R002", "R003", "R004"], key.Split('\n', StringSplitOptions.RemoveEmptyEntries).Skip(1).Select(l => l.Split(',')[0]));
        Assert.All(["R001", "R002", "R003", "R004"], id => Assert.Contains(id + ",\"case-x\"", sheet, StringComparison.Ordinal));
        Assert.Contains("[S1] Header\nText of c1", sheet, StringComparison.Ordinal);
        Assert.Equal(sheet, Reports.RatingSheet([a, b], [Case], seed: 7).Sheet);
    }

    [Fact]
    public void Prompt_v2_is_approved_keeps_the_v1_safety_rules_and_the_v1_user_message()
    {
        Assert.Equal("2026-12-14", PromptV2Draft.ApprovedOn);
        Assert.Equal(Case.Prompt("v1").User, Case.Prompt("v2").User);
        Assert.Equal(PromptV2Draft.Instructions, Case.Prompt("v2").System);
        foreach (var rule in new[]
                 {
                     "Use only the passages. Do not add any clinical fact, dose, threshold, test or advice that",
                     "Never move a passage", "put nothing after the", "Keep each passage's strength and direction",
                 })
            Assert.Contains(rule, PromptV2Draft.Instructions.Replace("\n", " ").Replace("  ", " "), StringComparison.Ordinal);
    }

    [Fact]
    public void Prompt_v21_keeps_the_safety_rules_and_carries_the_strength_and_condition_fixes()
    {
        Assert.Equal("2026-12-15", PromptV2Draft.ApprovedOnV21);
        Assert.Equal(Case.Prompt("v1").User, Case.Prompt("v2.1").User);
        Assert.Equal(PromptV2Draft.InstructionsV21, Case.Prompt("v2.1").System);
        var text = System.Text.RegularExpressions.Regex.Replace(PromptV2Draft.InstructionsV21, @"\s+", " ");
        foreach (var rule in new[]
                 {
                     "Use only the passages. Do not add any clinical fact, dose, threshold, test or advice that is not in them.",
                     "Never move a passage to another heading.", "put nothing after the tags, not even a full stop.",
                     "Keep each passage's strength and direction",
                     "\"We suggest not using X\" is written \"Consider not using X\", never \"Do not use X\".",
                     "\"Use\" and \"choose\" are never weakened to \"consider\".",
                     "Never leave out any other condition of the passage",
                     "Never put such a condition in front of a test whose purpose is to find out whether that condition is present.",
                     "Combine passages into one sentence only when they say the same thing with the same strength and direction",
                 })
            Assert.Contains(rule, text, StringComparison.Ordinal);
        Assert.NotEqual(PromptV2Draft.Instructions, PromptV2Draft.InstructionsV21);
    }

    // The recorded v1 baseline cannot drift, and the v2.1 the comparison measured is exactly what the service sends.
    [Fact]
    public void The_v1_baseline_is_the_old_approved_text_and_v21_is_the_services_prompt()
    {
        var v1 = Convert.ToHexStringLower(System.Security.Cryptography.SHA256.HashData(System.Text.Encoding.UTF8.GetBytes(PromptV1Baseline.Instructions)));
        Assert.Equal("a3152e7f3f444cd806670ef69ad658c0dddce94b3cae8ffef003a90c2f0b58d3", v1);
        Assert.Equal(PromptV1Baseline.Instructions, Case.Prompt("v1").System);
        Assert.Equal(PromptBuilder.Instructions, PromptV2Draft.InstructionsV21);
        Assert.Equal(PromptBuilder.Build(Case.Findings, Case.Sections), Case.Prompt("v2.1"));
    }
}
