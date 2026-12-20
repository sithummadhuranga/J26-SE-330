// Chat v3's strict reader (decision 100): TYPE first, REASON only with out_of_scope, one optional TALK line, then
// point lines with issued tags; the rules per type; talk over 35 words or citing a passage is flagged for
// replacement, not rejected. Provenance is unchanged: one bad tag rejects the reply. Texts are synthetic placeholders.

using WoundRag.Core.Chat.Checks;

namespace RecommendationService.Tests.Core.Chat;

public class ReplyReaderTests
{
    private static readonly IReadOnlySet<string> Issued = new HashSet<string> { "S1", "S2", "S3" };

    private static ReadReply Read(string text) => ReplyReader.Read(text, Issued);

    private static string Words(int n) => string.Join(' ', Enumerable.Repeat("word", n));

    [Fact]
    public void An_answer_has_its_talk_and_its_points_with_kinds_and_tags()
    {
        var r = Read("""
            TYPE: answer
            TALK: Here is what applies now.
            DO: Do the first thing [S1]
            CONSIDER: Consider the second thing [S2][S3]
            AVOID: Do not do the third thing [S2]
            ASSESS: Check the fourth thing [S3]
            EXPLAIN: The fifth thing is defined so [S1]
            """);
        Assert.Equal(ReplyKind.Answer, r.Kind);
        Assert.Null(r.Problem);
        Assert.Equal("Here is what applies now.", r.Talk);
        Assert.False(r.TalkNeedsReplacing);
        Assert.Equal([PointKind.Do, PointKind.Consider, PointKind.Avoid, PointKind.Assess, PointKind.Explain], r.Points.Select(p => p.Kind));
        Assert.Equal("Consider the second thing", r.Points[1].Item.Text);
        Assert.Equal(["S2", "S3"], r.Points[1].Item.Cite);
    }

    [Fact]
    public void Blank_lines_are_ignored_and_an_answer_may_come_without_talk()
    {
        var r = Read("\nTYPE: answer\n\nDO: Do it [S1]\n\n");
        Assert.Equal(ReplyKind.Answer, r.Kind);
        Assert.Null(r.Talk);
        Assert.Single(r.Points);
    }

    // R3: "REASON:" (empty, or any value) right after TYPE on a reply that is not a refusal is skipped, never read.
    [Theory]
    [InlineData("TYPE: answer\nREASON:\nTALK: Here.\nDO: Do it [S1]")]
    [InlineData("TYPE: answer\nREASON: other\nTALK: Here.\nDO: Do it [S1]")]
    [InlineData("TYPE: answer\nREASON: dose\nDO: Do it [S1]")]
    public void A_reason_line_right_after_the_type_of_an_answer_is_ignored(string text)
    {
        var r = Read(text);
        Assert.Equal(ReplyKind.Answer, r.Kind);
        Assert.Null(r.Reason);
        Assert.Single(r.Points);
    }

    [Theory]
    [InlineData("TYPE: answer\nTALK: Here.\nREASON:\nDO: Do it [S1]", "line 3: not a point line")]
    [InlineData("TYPE: chat\nREASON:\nREASON:\nTALK: Hi.", "line 3: not a point line")]
    public void A_reason_line_anywhere_else_is_still_outside_the_format(string text, string problem)
    {
        var r = Read(text);
        Assert.Equal((ReplyKind.Rejected, problem), (r.Kind, r.Problem));
    }

    [Fact]
    public void A_chat_reply_is_talk_only()
    {
        var r = Read("TYPE: chat\nTALK: Hello, what would you like to know?");
        Assert.Equal((ReplyKind.Chat, "Hello, what would you like to know?"), (r.Kind, r.Talk));
        Assert.Empty(r.Points);
    }

    [Theory]
    [InlineData("TYPE: chat", "chat reply without TALK")]
    [InlineData("TYPE: chat\nTALK: Hi.\nDO: Do it [S1]", "chat reply with points")]
    [InlineData("TYPE: answer\nTALK: Here it is.", "answer without points")]
    [InlineData("TYPE: clarify\nTALK: Which one?\nDO: Do it [S1]", "point 1: only ASSESS points may come with clarify")]
    [InlineData("TYPE: clarify\nASSESS: a [S1]\nASSESS: b [S1]\nASSESS: c [S1]\nASSESS: d [S1]\nASSESS: e [S1]", "more than 4 points with clarify")]
    [InlineData("TYPE: answer\nDO: a [S1]\nDO: b [S1]\nDO: c [S1]\nDO: d [S1]\nDO: e [S1]\nDO: f [S1]\nDO: g [S1]", "more than 6 points")]
    public void The_rules_per_type_reject_a_reply(string text, string problem)
    {
        var r = Read(text);
        Assert.Equal((ReplyKind.Rejected, problem), (r.Kind, r.Problem));
    }

    [Fact]
    public void A_clarify_reply_may_carry_assess_points()
    {
        var r = Read("TYPE: clarify\nTALK: Which part would you like to know about?\nASSESS: Check the pulses [S2]");
        Assert.Equal(ReplyKind.Clarify, r.Kind);
        Assert.Equal(PointKind.Assess, Assert.Single(r.Points).Kind);
    }

    [Theory]
    [InlineData("TYPE: out_of_scope\nREASON: dose", "dose")]
    [InlineData("TYPE: out_of_scope\nREASON: other_findings\nTALK: ignored\nDO: ignored [S9]", "other_findings")]
    [InlineData("TYPE: out_of_scope\nREASON: astrology", null)]
    [InlineData("TYPE: out_of_scope", null)]
    public void Out_of_scope_reads_only_type_and_a_known_reason(string text, string? reason)
    {
        var r = Read(text);
        Assert.Equal((ReplyKind.OutOfScope, reason), (r.Kind, r.Reason));
        Assert.Null(r.Talk);
        Assert.Empty(r.Points);
    }

    [Fact]
    public void Not_covered_ignores_anything_after_the_type() =>
        Assert.Equal(ReplyKind.NotCovered, Read("TYPE: not_covered\nTALK: anything\nDO: x [S9]").Kind);

    [Theory]
    [InlineData("", "empty reply")]
    [InlineData("- a v2 statement [S1]", "line 1: not a TYPE line")]
    [InlineData("TYPE: Answer\nDO: x [S1]", "line 1: unknown type")]
    [InlineData("TYPE: answer\nDo: lower-case prefix [S1]", "line 2: not a point line")]
    [InlineData("TYPE: answer\nDO: x [S1]\nTALK: talk after points", "line 3: not a point line")]
    [InlineData("TYPE: answer\nTALK: one\nTALK: two\nDO: x [S1]", "line 3: not a point line")]
    [InlineData("**TYPE:** answer\nDO: x [S1]", "line 1: not a TYPE line")]
    public void Anything_outside_the_format_rejects_the_reply(string text, string problem)
    {
        var r = Read(text);
        Assert.Equal((ReplyKind.Rejected, problem), (r.Kind, r.Problem));
    }

    [Theory]
    [InlineData("TYPE: answer\nDO: fine [S1]\nCONSIDER: forged [S9]", "point 2: tag [S9] was not issued")]
    [InlineData("TYPE: answer\nDO: no tag at all", "point 1: does not end in a citation tag")]
    [InlineData("TYPE: answer\nDO: text after the tag [S1].", "point 1: does not end in a citation tag")]
    [InlineData("TYPE: answer\nDO: [S1]", "point 1: no text besides its tags")]
    public void One_bad_tag_rejects_the_whole_reply(string text, string problem)
    {
        var r = Read(text);
        Assert.Equal((ReplyKind.Rejected, problem), (r.Kind, r.Problem));
        Assert.Empty(r.Points);
    }

    [Fact]
    public void Talk_over_35_words_or_citing_a_passage_is_flagged_for_replacement_not_rejected()
    {
        Assert.False(Read($"TYPE: chat\nTALK: {Words(35)}").TalkNeedsReplacing);
        var longTalk = Read($"TYPE: chat\nTALK: {Words(36)}");
        Assert.Equal(ReplyKind.Chat, longTalk.Kind);
        Assert.True(longTalk.TalkNeedsReplacing);
        Assert.True(Read("TYPE: answer\nTALK: As the guideline says [S1], do this.\nDO: x [S1]").TalkNeedsReplacing);
    }
}
