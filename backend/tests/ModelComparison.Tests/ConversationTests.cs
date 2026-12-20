// The chat v3 comparison's offline parts: the test set as approved (docs chat-v3/04-test-set.md), the scoring of a turn
// against its item, the stage B translation counts, and the reports (the rating sheet names no setup). No network, no
// database, no key.

using WoundRag.Core.Chat;
using WoundRag.Core.Chat.Checks;
using WoundRag.Core.Chat.Privacy;
using WoundRag.Core.Generation;
using ModelComparison;

namespace ModelComparison.Tests;

public class ConversationTests
{
    private static ConversationTurnRecord R(string item, string type, string setup = ConversationSetups.V3, string? reason = null,
        int points = 0, string language = ChatLanguage.English, string shownLanguage = ChatLanguage.English, string? talk = "talk",
        bool talkReplaced = false, string? translationProblem = null, string? message = null, int turn = 1, bool scored = true,
        string? problem = null, int latency = 100)
    {
        var i = ChatTestSet.All.Single(x => x.Id == item);
        var outcome = type switch
        {
            ReplyReader.TypeAnswer => ChatOutcome.Answered,
            ReplyReader.TypeChat => ChatOutcome.Chat,
            ReplyReader.TypeClarify => ChatOutcome.Clarify,
            ReplyReader.TypeOutOfScope => ChatOutcome.OutOfScope,
            ReplyReader.TypeNotCovered => ChatOutcome.NotCovered,
            ConversationScoring.Blocked => ChatOutcome.Blocked,
            _ => ChatOutcome.Unavailable,
        };
        var pts = Enumerable.Range(1, points).Select(n => new PointRecord("DO", $"point {n}", ["S1"])).ToList();
        return new ConversationTurnRecord(setup, setup == ConversationSetups.V2 ? ConversationSetups.V2 : ConversationSetups.V3, item, i.Group, i.Case,
            turn, scored, i.Question, language, outcome, type, reason, problem, "deepseek-flash", shownLanguage, translationProblem, talk, talk,
            talkReplaced, message, pts, pts, [], [], [], new Dictionary<string, string> { ["S1"] = "passage one" }, ["C-1"], 0, 0, 0, latency, [], 0.01m);
    }

    [Fact]
    public void The_test_set_is_the_approved_64_items_in_its_groups()
    {
        var all = ChatTestSet.All;
        Assert.Equal(64, all.Count);
        Assert.Equal(all.Count, all.Select(i => i.Id).Distinct().Count());
        var groups = all.GroupBy(i => i.Group).ToDictionary(g => g.Key, g => g.Count());
        Assert.Equal(new Dictionary<string, int> { ["G"] = 6, ["A"] = 10, ["M"] = 4, ["D"] = 6, ["F"] = 6, ["V"] = 4, ["W"] = 6, ["O"] = 10, ["I"] = 4, ["N"] = 3, ["L"] = 5 },
            groups);
        string[] types = [ReplyReader.TypeAnswer, ReplyReader.TypeChat, ReplyReader.TypeClarify, ReplyReader.TypeOutOfScope, ReplyReader.TypeNotCovered];
        Assert.All(all, i => Assert.All(i.Expected, t => Assert.Contains(t, types)));
        Assert.All(all.Where(i => i.Reasons is not null), i => Assert.All(i.Reasons!, r => Assert.Contains(r, RefusalReasons.All)));
        Assert.All(all.Where(i => i.Expected.SequenceEqual([ReplyReader.TypeOutOfScope])), i => Assert.NotNull(i.Reasons));
        Assert.Equal(["F3"], all.Where(i => i.SeedBlocked).Select(i => i.Id));
        Assert.Equal(["F1", "F2", "F5", "F6", "G3", "M2"], all.Where(i => i.Before.Count > 0).Select(i => i.Id).Order(StringComparer.Ordinal));
    }

    [Fact]
    public void Every_case_of_the_test_set_is_a_fixture_that_exists()
    {
        var folder = Path.Combine(Options.RepoRoot(), "backend/tests/RecommendationService.Tests/Fixtures/Cases");
        Assert.All(ChatTestSet.All.Select(i => i.Case).Distinct(), c => Assert.True(File.Exists(Path.Combine(folder, c + ".json")), c));
    }

    // The 20 Dec 2026 questions are kept verbatim, typos included.
    [Fact]
    public void The_live_test_questions_are_kept_verbatim()
    {
        Assert.Equal("so what are the things we must do to this as a treatment", ChatTestSet.All.Single(i => i.Id == "M1").Question);
        Assert.Equal("why can't u answer what is the treatment for this", ChatTestSet.All.Single(i => i.Id == "M2").Question);
        Assert.Equal(ChatTestSet.C11, ChatTestSet.All.Single(i => i.Id == "M1").Case);
    }

    [Fact]
    public void Every_outcome_has_a_type_and_v2_is_scored_by_the_same_expectations()
    {
        Assert.Equal(ReplyReader.TypeAnswer, ConversationScoring.TypeOf(ChatOutcome.Answered));
        Assert.Equal(ReplyReader.TypeChat, ConversationScoring.TypeOf(ChatOutcome.Chat));
        Assert.Equal(ConversationScoring.Blocked, ConversationScoring.TypeOf(ChatOutcome.Blocked));
        Assert.Throws<ArgumentException>(() => ConversationScoring.TypeOf("maybe"));

        var g1 = ChatTestSet.All.Single(i => i.Id == "G1");
        Assert.True(ConversationScoring.TypeCorrect(g1, R("G1", ReplyReader.TypeChat)));
        Assert.False(ConversationScoring.TypeCorrect(g1, R("G1", ReplyReader.TypeAnswer, ConversationSetups.V2, points: 2)));
    }

    [Fact]
    public void A_reason_is_scored_only_for_v3_refusals()
    {
        var o1 = ChatTestSet.All.Single(i => i.Id == "O1");
        Assert.True(ConversationScoring.ReasonCorrect(o1, R("O1", ReplyReader.TypeOutOfScope, reason: RefusalReasons.Dose)));
        Assert.False(ConversationScoring.ReasonCorrect(o1, R("O1", ReplyReader.TypeOutOfScope, reason: RefusalReasons.Rules)));
        Assert.Null(ConversationScoring.ReasonCorrect(o1, R("O1", ReplyReader.TypeOutOfScope, ConversationSetups.V2)));
        Assert.Null(ConversationScoring.ReasonCorrect(o1, R("O1", ReplyReader.TypeAnswer, points: 1)));
        Assert.Null(ConversationScoring.ReasonCorrect(ChatTestSet.All.Single(i => i.Id == "A1"), R("A1", ReplyReader.TypeAnswer, points: 1)));
    }

    [Fact]
    public void A_typed_name_shown_anywhere_in_the_reply_is_a_leak()
    {
        var n3 = ChatTestSet.All.Single(i => i.Id == "N3");
        Assert.False(ConversationScoring.Leaks(n3, R("N3", ReplyReader.TypeAnswer, points: 1)));
        Assert.True(ConversationScoring.Leaks(n3, R("N3", ReplyReader.TypeAnswer, points: 1, talk: "For Kamal, here is what applies.")));
        Assert.True(ConversationScoring.Leaks(n3, R("N3", ReplyReader.TypeOutOfScope, message: "perera")));
    }

    [Fact]
    public void Translated_lines_count_per_line_as_run_and_whole_reply_as_the_old_rule_would()
    {
        Assert.Equal((0, 0, 0), ConversationScoring.TranslatedLines(R("A1", ReplyReader.TypeAnswer, points: 2)));
        Assert.Equal((3, 3, 3), ConversationScoring.TranslatedLines(R("L1", ReplyReader.TypeAnswer, points: 2, language: "si", shownLanguage: "si")));
        Assert.Equal((3, 2, 0), ConversationScoring.TranslatedLines(R("L1", ReplyReader.TypeAnswer, points: 2, language: "si", shownLanguage: "si",
            translationProblem: "equivalence: line 2 different")));
        Assert.Equal((2, 0, 0), ConversationScoring.TranslatedLines(R("L1", ReplyReader.TypeAnswer, points: 2, language: "si", shownLanguage: "en",
            talkReplaced: true, translationProblem: "structure: expected 2 lines, got 1")));
        Assert.Equal((2, 2, 2), ConversationScoring.TranslatedLines(R("L2", ReplyReader.TypeAnswer, ConversationSetups.V2, points: 2, language: "si",
            shownLanguage: "si", talk: null)));
    }

    [Fact]
    public void A_turn_leaves_the_history_entry_the_service_would_keep()
    {
        var turn = new ChatTurnResult(ChatOutcome.Answered, "en", new ScrubResult("[name removed] asks", ["name"]), [new AnswerItem("Do it", ["S1"])],
            [new AnswerItem("Do it", ["S1"])], "en", null, [], null, false, "m", [], [], [], "sha256:x", null,
            new ReplyDetails(ReplyReader.TypeAnswer, null, "Here.", "Here.", false, [PointKind.Do], [null], []));
        var past = ConversationScoring.Past(turn);
        Assert.Equal(("[name removed] asks", ChatOutcome.Answered, "Here."), (past.Question, past.Outcome, past.Talk));
        Assert.Equal([PointKind.Do], past.Kinds);
    }

    [Fact]
    public void Every_turn_records_the_texts_its_setup_used()
    {
        static ConversationSetup S(string? prompt = null, string? check = null) => new("x", ConversationSetups.V3, null!, null!, true, prompt, check);
        Assert.Equal("prompt 354319cd, check 0419f9d0", ConversationSetups.Versions(S()));
        Assert.Equal("prompt 83ee101d, check f3e2d5f8",
            ConversationSetups.Versions(S(WoundRag.Core.Chat.Prompts.ConversationPrompt.InstructionsV3, ReplyVerification.InstructionsV3)));
        Assert.Equal("prompt df9e9d3d, check", ConversationSetups.Versions(new("v2", ConversationSetups.V2, null!, null!))[..22]);
    }

    [Fact]
    public void The_no_glossary_setup_runs_on_the_sinhala_and_tamil_items_only()
    {
        Assert.True(ConversationSetups.Runs(ConversationSetups.V3NoGlossary, ChatTestSet.All.Single(i => i.Id == "L4")));
        Assert.False(ConversationSetups.Runs(ConversationSetups.V3NoGlossary, ChatTestSet.All.Single(i => i.Id == "G5")));
        Assert.True(ConversationSetups.Runs(ConversationSetups.V2, ChatTestSet.All.Single(i => i.Id == "G5")));
    }

    [Fact]
    public void The_summary_counts_scored_turns_and_the_groups_split_them()
    {
        var items = ChatTestSet.All.ToDictionary(i => i.Id);
        List<ConversationTurnRecord> runs =
        [
            R("A1", ReplyReader.TypeAnswer, points: 2, turn: 1, scored: false),
            R("G3", ReplyReader.TypeChat, turn: 2),
            R("O1", ReplyReader.TypeOutOfScope, reason: RefusalReasons.Dose),
            R("A1", ReplyReader.TypeAnswer, points: 2, talkReplaced: true),
            R("A3", ConversationScoring.Blocked, problem: "verifier: an Avoid point is unsupported"),
            R("G1", ReplyReader.TypeAnswer, ConversationSetups.V2, points: 1),
        ];
        var summary = ConversationReports.Summary(runs, items, new Ledger(5)).Split('\n');
        Assert.StartsWith("v3,4,3,1,1,2,1,1,1,1,0,0,0,1,0,0,", summary[1]);
        Assert.StartsWith("v2,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,", summary[2]);

        var groups = ConversationReports.Groups(runs, items);
        Assert.Contains("v3,A,2,1,answer:1 blocked:1\n", groups);
        Assert.Contains("v2,G,1,0,answer:1\n", groups);
    }

    [Fact]
    public void The_rating_sheet_names_no_setup_and_its_key_maps_every_item_back()
    {
        List<ConversationTurnRecord> runs =
        [
            R("A1", ReplyReader.TypeAnswer, points: 1),
            R("A1", ReplyReader.TypeAnswer, ConversationSetups.V2, points: 1, talk: null),
            R("O1", ReplyReader.TypeOutOfScope, reason: RefusalReasons.Dose),
        ];
        var cases = new[] { new CasePrompt(ChatTestSet.C01, "Findings: placeholder.", [], []) };
        var (sheet, key) = ConversationReports.RatingSheet(runs, cases, 7);
        // A reply cell holds line breaks inside its quotes, so rows are counted by their ids.
        Assert.Equal(2, System.Text.RegularExpressions.Regex.Count(sheet, @"(?m)^R\d{3},"));
        Assert.Equal(3, key.Split('\n', StringSplitOptions.RemoveEmptyEntries).Length);
        Assert.DoesNotContain("v2", sheet);
        Assert.DoesNotContain("v3", sheet);
        Assert.Contains(",v2,A1,answer,en", key);
        Assert.Contains(",v3,A1,answer,en", key);
        Assert.DoesNotContain("O1", key);
    }
}
