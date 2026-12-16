// Follow-up chat: how a turn's messages are built so the stable part comes first (cacheable)
// and old turns are compacted to questions and tags (demo decision 50). Texts are placeholders.

using WoundRag.Core.Chat;
using WoundRag.Core.Chat.Checks;
using WoundRag.Core.Chat.Evidence;
using WoundRag.Core.Chat.Prompts;
using WoundRag.Core.Generation;

namespace RecommendationService.Tests.Core.Chat;

public class ChatPromptTests
{
    private const string Findings = "Findings: placeholder.";

    private static readonly EvidencePassage[] Evidence =
    [
        new("S1", "C-1", "h1", "passage one"),
        new("S2", "C-2", "h2", "passage two"),
    ];

    private static PastTurn Answered(int n) =>
        new($"question {n}", ChatOutcome.Answered, [new AnswerItem($"answer {n}", ["S1"])]);

    // Live test, 19 Oct 2026: "footwear in sinhala pls" came back NOT_COVERED where "footwear" was answered. The
    // translation is done by code afterwards, so the model is asked the question without the request.
    [Fact]
    public void A_language_request_is_not_sent_to_the_answering_model()
    {
        var messages = ChatPrompt.Build(Findings, Evidence, [new PastTurn("offloading in tamil please", ChatOutcome.NotCovered, [])],
            "can you tell me about footwear in sinhala pls");

        Assert.Equal("can you tell me about footwear", messages[^1].Content);
        Assert.Equal("offloading", messages[1].Content);
        Assert.DoesNotContain(messages, m => (m.Content ?? "").Contains("sinhala", StringComparison.OrdinalIgnoreCase));
    }

    // Live test, 19 Oct 2026: footwear was answered NOT_COVERED once without any search.
    [Fact]
    public void The_model_is_told_to_search_before_answering_NOT_COVERED()
    {
        Assert.Contains("call search_guideline before answering NOT_COVERED", ChatPrompt.Instructions.ReplaceLineEndings(" ").Replace("  ", " "));
    }

    [Fact]
    public void A_first_question_is_the_system_message_then_the_question()
    {
        var messages = ChatPrompt.Build(Findings, Evidence, [], "What now?");

        Assert.Equal(2, messages.Count);
        Assert.Equal("system", messages[0].Role);
        Assert.StartsWith(ChatPrompt.Instructions, messages[0].Content);
        Assert.Contains(Findings, messages[0].Content);
        Assert.Contains("[S1] passage one\n[S2] passage two", messages[0].Content);
        Assert.Equal(("user", "What now?"), (messages[1].Role, messages[1].Content));
    }

    [Fact]
    public void Recent_turns_are_sent_verbatim_with_their_tags()
    {
        var messages = ChatPrompt.Build(Findings, Evidence,
            [Answered(1), new PastTurn("question 2", ChatOutcome.NotCovered, [])], "next");

        Assert.Equal(["system", "user", "assistant", "user", "assistant", "user"], messages.Select(m => m.Role));
        Assert.Equal("- answer 1 [S1]", messages[2].Content);
        Assert.Equal(ChatAnswerReader.NotCovered, messages[4].Content);
    }

    [Fact]
    public void Older_turns_are_compacted_to_their_question_and_tags_in_the_system_message()
    {
        var history = Enumerable.Range(1, 6).Select(Answered).ToList();
        var messages = ChatPrompt.Build(Findings, Evidence, history, "next");

        // 6 past turns: the oldest 2 are compacted, the last 4 are verbatim pairs.
        Assert.Equal(1 + 2 * ChatPrompt.VerbatimTurns + 1, messages.Count);
        Assert.Contains("- question 1 (answered from S1)", messages[0].Content);
        Assert.Contains("- question 2 (answered from S1)", messages[0].Content);
        Assert.DoesNotContain("answer 1", messages[0].Content);
        Assert.Equal("question 3", messages[1].Content);
    }

    [Fact]
    public void A_turn_without_a_checked_answer_is_marked_and_its_text_is_never_reused()
    {
        var messages = ChatPrompt.Build(Findings, Evidence, [new PastTurn("question 1", ChatOutcome.Blocked, [])], "next");
        Assert.Equal(ChatPrompt.NoCheckedAnswer, messages[2].Content);
    }

    [Fact]
    public void The_system_message_is_identical_while_only_the_question_changes()
    {
        // The stable prefix is what a provider can cache between turns.
        var a = ChatPrompt.Build(Findings, Evidence, [Answered(1)], "first");
        var b = ChatPrompt.Build(Findings, Evidence, [Answered(1)], "second");
        Assert.Equal(a[0].Content, b[0].Content);
        Assert.NotEqual(ChatPrompt.Hash(a), ChatPrompt.Hash(b));
    }

    // Chat prompt v2 (in use since 16 Dec 2026) and v1 (the comparison's baseline) are pinned by hash.
    [Fact]
    public void The_instructions_are_the_approved_v2_text_and_v1_is_kept_unchanged()
    {
        static string Sha(string text) =>
            Convert.ToHexStringLower(System.Security.Cryptography.SHA256.HashData(System.Text.Encoding.UTF8.GetBytes(text)));
        Assert.Equal("df9e9d3d62152481b988f4a897eccbd33a6af901bb157c53de6f1e0c33d740f6", Sha(ChatPrompt.Instructions));
        Assert.Equal("9bea300229787c52f6dbd322ba6f94b679d4d6d8f991b998f1e091b45560dd42", Sha(ChatPrompt.InstructionsV1));
        Assert.DoesNotContain("\r", ChatPrompt.Instructions);
    }

    // v2 keeps rules 1, 2 and 4-8 of v1 word for word and extends rule 3 as protocol v2.1.
    [Fact]
    public void V2_keeps_rules_1_to_8_and_extends_rule_3_only()
    {
        static string Flat(string t) => System.Text.RegularExpressions.Regex.Replace(t, @"\s+", " ");
        static string Rule(string text, int n)
        {
            var start = text.IndexOf($" {n}. ", StringComparison.Ordinal);
            var end = text.IndexOf($" {n + 1}. ", start + 1, StringComparison.Ordinal);
            return end < 0 ? text[start..] : text[start..end];
        }
        var v1 = Flat(ChatPrompt.InstructionsV1);
        var v2 = Flat(ChatPrompt.Instructions);
        Assert.StartsWith(v1[..v1.IndexOf(" 1. ", StringComparison.Ordinal)], v2, StringComparison.Ordinal);
        foreach (var n in new[] { 1, 2, 4, 5, 6, 7 })
            Assert.Equal(Rule(v1, n), Rule(v2, n));
        Assert.Contains(Rule(v1, 8).Trim(), v2, StringComparison.Ordinal);
        Assert.StartsWith(Rule(v1, 3).TrimEnd().TrimEnd('.'), Rule(v2, 3), StringComparison.Ordinal);
        Assert.Contains("\"We suggest not using X\" is written \"Consider not using X\", never \"Do not use X\".", v2, StringComparison.Ordinal);
        Assert.Contains("Never leave out any other condition of the passage", v2, StringComparison.Ordinal);
    }

    [Fact]
    public void The_given_instructions_open_the_system_message()
    {
        var messages = ChatPrompt.Build(Findings, Evidence, [], "What now?", ChatPrompt.InstructionsV1);
        Assert.StartsWith(ChatPrompt.InstructionsV1, messages[0].Content);
    }
}
