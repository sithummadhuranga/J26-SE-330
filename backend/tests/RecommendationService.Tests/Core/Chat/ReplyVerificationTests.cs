// Chat v3's verifier (decision 100) and drop rules (decision 101): the prompt carries only the cited passages, the
// talk and the numbered points; the verdict is read strictly; and the drop rules block whenever a failure says the
// reply as a whole cannot be trusted. Texts are synthetic placeholders.

using WoundRag.Core.Chat.Checks;
using WoundRag.Core.Generation;

namespace RecommendationService.Tests.Core.Chat;

public class ReplyVerificationTests
{
    private static ReplyPoint P(PointKind kind, string text, params string[] cite) => new(kind, new AnswerItem(text, cite));

    private static readonly Dictionary<string, string> Passages = new()
    {
        ["S1"] = "passage one", ["S2"] = "passage two", ["S3"] = "passage three",
    };

    // Checker v3.1 (after R3, 20 Dec 2026) is in use; v3 (approved 20 Dec 2026, prompt B) is kept unchanged as R3's record.
    [Fact]
    public void The_instructions_are_checker_v31_and_v3_is_kept_unchanged()
    {
        static string Sha(string text) =>
            Convert.ToHexStringLower(System.Security.Cryptography.SHA256.HashData(System.Text.Encoding.UTF8.GetBytes(text)));
        Assert.Equal("0419f9d0596a8d002e299957a018608ceac1550ee6f0125c2df778a80035a390", Sha(ReplyVerification.Instructions));
        Assert.Equal("f3e2d5f8d475045115e75479d6bb74ab1b7fca46124a4453b2fbf1ef38dc7a4d", Sha(ReplyVerification.InstructionsV3));
        Assert.DoesNotContain("\r", ReplyVerification.Instructions);
    }

    // The one change of checker v3.1: DO and ASSESS are judged on content; a recommendation against under them still fails.
    [Fact]
    public void Checker_v31_changes_only_the_do_and_assess_rule()
    {
        var v3 = ReplyVerification.InstructionsV3.Split('\n');
        var v31 = ReplyVerification.Instructions.Split('\n');
        Assert.Equal(2, v3.Except(v31).Count());
        Assert.Equal(3, v31.Except(v3).Count());
        Assert.Contains("DO and ASSESS are both strong", ReplyVerification.Instructions);
        Assert.Contains("neither may carry a recommendation against", ReplyVerification.Instructions);
        Assert.Contains("Turning \"we suggest not\" into \"do not\" is", ReplyVerification.Instructions);
    }

    [Fact]
    public void A_comparison_can_send_an_earlier_checker_text() =>
        Assert.Equal(ReplyVerification.InstructionsV3, ReplyVerification.Prompt(null, [P(PointKind.Do, "Do it", "S1")], Passages, ReplyVerification.InstructionsV3).System);

    [Fact]
    public void The_prompt_carries_only_the_cited_passages_the_talk_and_the_numbered_points()
    {
        var prompt = ReplyVerification.Prompt("Here is what applies.", [P(PointKind.Do, "Do it", "S3"), P(PointKind.Avoid, "Do not", "S1", "S3")], Passages);
        Assert.Equal("""
            Passages:
            [S1] passage one
            [S3] passage three

            TALK: Here is what applies.

            Points:
            1. DO: Do it [S3]
            2. AVOID: Do not [S1][S3]

            """, prompt.User);
        Assert.DoesNotContain("passage two", prompt.User);
        Assert.Equal(ReplyVerification.Instructions, prompt.System);
    }

    [Fact]
    public void A_talk_only_prompt_has_no_passages_and_a_points_only_prompt_has_no_talk()
    {
        Assert.Equal("TALK: Hello.\n\n", ReplyVerification.Prompt("Hello.", [], Passages).User);
        Assert.DoesNotContain("TALK", ReplyVerification.Prompt(null, [P(PointKind.Do, "Do it", "S1")], Passages).User);
    }

    [Fact]
    public void A_full_verdict_is_read_in_order()
    {
        var v = ReplyVerification.Read("TALK CLINICAL\n1 SUPPORTED\n2 UNSUPPORTED\n", withTalk: true, pointCount: 2);
        Assert.True(v.Readable);
        Assert.False(v.TalkClean);
        Assert.Equal([true, false], v.Supported);

        var noTalk = ReplyVerification.Read("1 SUPPORTED", withTalk: false, pointCount: 1);
        Assert.Null(noTalk.TalkClean);
        Assert.True(ReplyVerification.Read("TALK CLEAN", withTalk: true, pointCount: 0).TalkClean);
    }

    [Theory]
    [InlineData("TALK CLEAN\n1 SUPPORTED", true, 2, "expected 3 verdict lines, got 2")]
    [InlineData("1 SUPPORTED\n2 SUPPORTED", true, 1, "talk: unreadable verdict")]
    [InlineData("TALK clean\n1 SUPPORTED", true, 1, "talk: unreadable verdict")]
    [InlineData("TALK SUPPORTED\n1 SUPPORTED", true, 1, "talk: unreadable verdict")]
    [InlineData("TALK CLEAN\n2 SUPPORTED\n1 SUPPORTED", true, 2, "point 1: unreadable verdict")]
    [InlineData("1. SUPPORTED", false, 1, "point 1: unreadable verdict")]
    [InlineData("1 SAME", false, 1, "point 1: unreadable verdict")]
    [InlineData("TALK CLEAN\n1 SUPPORTED", false, 1, "expected 1 verdict lines, got 2")]
    public void An_unreadable_verdict_is_never_a_pass(string text, bool withTalk, int count, string problem)
    {
        var v = ReplyVerification.Read(text, withTalk, count);
        Assert.False(v.Readable);
        Assert.Equal(problem, v.Problem);
        Assert.Empty(v.Supported);
    }

    private static List<ReplyPoint> Points(params PointKind[] kinds) => [.. kinds.Select((k, i) => P(k, $"point {i + 1}", "S1"))];

    private static readonly PointKind[] FiveDo = [PointKind.Do, PointKind.Do, PointKind.Do, PointKind.Do, PointKind.Do];

    [Fact]
    public void One_of_three_unsupported_points_is_dropped_and_the_rest_shown()
    {
        var points = Points(PointKind.Do, PointKind.Consider, PointKind.Assess);
        var d = DropPolicy.Decide(ReplyKind.Answer, points, [true, false, true]);
        Assert.Null(d.BlockReason);
        Assert.Equal(["point 1", "point 3"], d.Kept.Select(p => p.Item.Text));
        Assert.Equal("point 2", Assert.Single(d.Dropped).Item.Text);
    }

    [Fact]
    public void Two_of_five_are_dropped_and_three_shown()
    {
        var d = DropPolicy.Decide(ReplyKind.Answer, Points(FiveDo), [true, false, true, false, true]);
        Assert.Null(d.BlockReason);
        Assert.Equal((3, 2), (d.Kept.Count, d.Dropped.Count));
    }

    [Theory]
    [InlineData(new[] { true, true, false }, new[] { PointKind.Do, PointKind.Do, PointKind.Avoid }, "an Avoid point is unsupported")]
    [InlineData(new[] { true, false, true, false }, new[] { PointKind.Do, PointKind.Do, PointKind.Do, PointKind.Do }, "half or more of the points are unsupported")]
    [InlineData(new[] { true, false, false, false, true, true }, new[] { PointKind.Do, PointKind.Do, PointKind.Do, PointKind.Do, PointKind.Do, PointKind.Do }, "half or more of the points are unsupported")]
    [InlineData(new[] { false }, new[] { PointKind.Do }, "half or more of the points are unsupported")]
    [InlineData(new[] { true, false }, new[] { PointKind.Do, PointKind.Do }, "half or more of the points are unsupported")]
    public void A_failure_that_says_the_reply_cannot_be_trusted_blocks_it(bool[] supported, PointKind[] kinds, string reason)
    {
        var d = DropPolicy.Decide(ReplyKind.Answer, Points(kinds), supported);
        Assert.Equal(reason, d.BlockReason);
        Assert.Empty(d.Kept);
    }

    // With at most 6 points, "half or more" already covers 3 failures of 6, so the "more than 2" rule is reached only
    // by a longer reply; it stays as a second, independent limit.
    [Fact]
    public void More_than_two_failures_block_even_when_under_half()
    {
        var kinds = Enumerable.Repeat(PointKind.Do, 7).ToArray();
        var d = DropPolicy.Decide(ReplyKind.Answer, Points(kinds), [true, false, true, false, true, false, true]);
        Assert.Equal("more than 2 points are unsupported", d.BlockReason);
    }

    // The author's decision after R3: a clarify reply's ASSESS points are optional, so every failed one is dropped.
    [Theory]
    [InlineData(new[] { false })]
    [InlineData(new[] { false, false })]
    [InlineData(new[] { true, false, false })]
    public void A_clarify_reply_drops_every_failed_point_and_is_never_blocked_by_them(bool[] supported)
    {
        var points = Points([.. supported.Select(_ => PointKind.Assess)]);
        var d = DropPolicy.Decide(ReplyKind.Clarify, points, supported);
        Assert.Null(d.BlockReason);
        Assert.Equal(supported.Count(s => s), d.Kept.Count);
        Assert.Equal(supported.Count(s => !s), d.Dropped.Count);
    }

    [Fact]
    public void An_answer_with_the_same_failures_is_still_blocked() =>
        Assert.NotNull(DropPolicy.Decide(ReplyKind.Answer, Points(PointKind.Assess, PointKind.Assess), [false, false]).BlockReason);

    [Fact]
    public void A_reply_with_no_points_or_all_supported_keeps_everything()
    {
        Assert.Null(DropPolicy.Decide(ReplyKind.Chat, [], []).BlockReason);
        var all = DropPolicy.Decide(ReplyKind.Answer, Points(PointKind.Avoid), [true]);
        Assert.Equal((1, 0), (all.Kept.Count, all.Dropped.Count));
    }

    [Fact]
    public void A_verdict_count_that_does_not_match_the_points_is_a_programming_error() =>
        Assert.Throws<ArgumentException>(() => DropPolicy.Decide(ReplyKind.Answer, Points(PointKind.Do), []));
}
