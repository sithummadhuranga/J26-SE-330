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

    // Approved by the author on 20 Dec 2026 (chat-v3/02-prompts-v3.md, prompt B).
    [Fact]
    public void The_instructions_are_the_approved_text()
    {
        static string Sha(string text) =>
            Convert.ToHexStringLower(System.Security.Cryptography.SHA256.HashData(System.Text.Encoding.UTF8.GetBytes(text)));
        Assert.Equal("f3e2d5f8d475045115e75479d6bb74ab1b7fca46124a4453b2fbf1ef38dc7a4d", Sha(ReplyVerification.Instructions));
        Assert.DoesNotContain("\r", ReplyVerification.Instructions);
    }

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
