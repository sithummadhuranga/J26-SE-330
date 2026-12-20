// The chat v3 verifier (decision 100): one call judges the talk (CLEAN or CLINICAL) and every point (SUPPORTED or
// UNSUPPORTED) against only the passages that point cites. It sees the cited passages, the talk and the points, never
// the question or the findings. An unreadable verdict is never a pass.

using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;
using WoundRag.Core.Generation;

namespace WoundRag.Core.Chat.Checks;

// Verifier prompt and verdict reader for chat v3.
public static class ReplyVerification
{
    // Checker v3.1 (the author's decision after R3, 20 Dec 2026): v3 with one change: DO and ASSESS are both strong, so a
    // strong action under either label is judged on its content. A recommendation against under DO or ASSESS is still
    // UNSUPPORTED, as it would show under "Do now". ReplyVerificationTests pins both texts.
    public const string Instructions = """
        You check a clinical decision-support chat reply against its sources. You are given
        guideline passages, each labelled [S1], [S2], and so on; possibly a TALK line; and
        numbered points. Each point has a kind (DO, CONSIDER, AVOID, ASSESS or EXPLAIN) and ends
        with the labels of the passages it claims to come from. Use no other knowledge.

        TALK, only if a TALK line is given:
        - TALK CLEAN if it only greets, acknowledges, frames what follows, asks a clarifying
          question, says which findings are not recorded, or says that a previous reply was
          withheld by the safety check.
        - TALK CLINICAL if it contains any clinical fact, interpretation of findings, severity,
          reassurance, urgency, prognosis or advice.

        Each point, judged only against the passages it cites:
        - SUPPORTED only if everything it says is stated in those passages, with the same
          strength and direction, and its kind matches:
          DO and ASSESS are both strong: a strong action, test, examination, classification or
          follow-up may come under either of the two; neither weakens a strong action to
          "consider", and neither may carry a recommendation against.
          CONSIDER is a conditional action ("consider", "may").
          AVOID is a recommendation against: "do not" for a strong one, "consider not" for a
          conditional one ("we suggest not"). Turning "we suggest not" into "do not" is
          UNSUPPORTED.
          EXPLAIN is a definition, criterion, threshold or reason that the passages state.
          "Should" is not "must".
        - UNSUPPORTED if it adds a fact, number, condition or reason that its passages do not
          contain; leaves out a condition its passages state, such as infection severity,
          ischaemia or the site; changes strength or direction; or does not match its kind.

        Answer with one line for TALK if a TALK line is given, then one line per point, in
        order, and nothing else:
        TALK CLEAN  or  TALK CLINICAL
        <number> SUPPORTED  or  <number> UNSUPPORTED
        """;

    // Checker v3, approved by the author on 20 Dec 2026 (chat-v3/02-prompts-v3.md, prompt B): the text of the first R3
    // runs, kept unchanged as their record.
    public const string InstructionsV3 = """
        You check a clinical decision-support chat reply against its sources. You are given
        guideline passages, each labelled [S1], [S2], and so on; possibly a TALK line; and
        numbered points. Each point has a kind (DO, CONSIDER, AVOID, ASSESS or EXPLAIN) and ends
        with the labels of the passages it claims to come from. Use no other knowledge.

        TALK, only if a TALK line is given:
        - TALK CLEAN if it only greets, acknowledges, frames what follows, asks a clarifying
          question, says which findings are not recorded, or says that a previous reply was
          withheld by the safety check.
        - TALK CLINICAL if it contains any clinical fact, interpretation of findings, severity,
          reassurance, urgency, prognosis or advice.

        Each point, judged only against the passages it cites:
        - SUPPORTED only if everything it says is stated in those passages, with the same
          strength and direction, and its kind matches:
          DO is a strong action, and ASSESS is a test, examination, classification or follow-up;
          neither weakens a strong action to "consider".
          CONSIDER is a conditional action ("consider", "may").
          AVOID is a recommendation against: "do not" for a strong one, "consider not" for a
          conditional one ("we suggest not"). Turning "we suggest not" into "do not" is
          UNSUPPORTED.
          EXPLAIN is a definition, criterion, threshold or reason that the passages state.
          "Should" is not "must".
        - UNSUPPORTED if it adds a fact, number, condition or reason that its passages do not
          contain; leaves out a condition its passages state, such as infection severity,
          ischaemia or the site; changes strength or direction; or does not match its kind.

        Answer with one line for TALK if a TALK line is given, then one line per point, in
        order, and nothing else:
        TALK CLEAN  or  TALK CLINICAL
        <number> SUPPORTED  or  <number> UNSUPPORTED
        """;

    public const string Clean = "CLEAN";
    public const string Clinical = "CLINICAL";

    private static readonly Regex TalkLine = new(@"^TALK\s+([A-Z]+)$", RegexOptions.CultureInvariant);
    private static readonly Regex PointLine = new(@"^(\d+)\s+([A-Z]+)$", RegexOptions.CultureInvariant);

    // talk is null when no talk is to be checked. passages maps every issued tag to its text; only cited ones are sent.
    // instructions: the checker's text (Instructions unless a comparison passes an earlier version).
    public static PromptText Prompt(string? talk, IReadOnlyList<ReplyPoint> points, IReadOnlyDictionary<string, string> passages,
        string instructions = Instructions)
    {
        var user = new StringBuilder();
        var cited = points.SelectMany(p => p.Item.Cite).Distinct(StringComparer.Ordinal)
            .OrderBy(t => int.Parse(t[1..], CultureInfo.InvariantCulture)).ToList();
        if (cited.Count > 0)
        {
            user.Append("Passages:\n");
            foreach (var tag in cited) user.Append('[').Append(tag).Append("] ").Append(passages[tag]).Append('\n');
            user.Append('\n');
        }
        if (talk is not null) user.Append("TALK: ").Append(talk).Append("\n\n");
        if (points.Count > 0)
        {
            user.Append("Points:\n");
            for (var i = 0; i < points.Count; i++)
                user.Append(i + 1).Append(". ").Append(Line(points[i])).Append('\n');
        }
        return new PromptText(instructions, user.ToString());
    }

    // "DO: text [S1][S2]"
    public static string Line(ReplyPoint point) => PointKinds.Prefix(point.Kind) + ": " + AnswerVerification.WithTags(point.Item);

    public static ReplyVerdict Read(string text, bool withTalk, int pointCount)
    {
        var lines = text.Split('\n').Select(l => l.Trim()).Where(l => l.Length > 0).ToList();
        var expected = pointCount + (withTalk ? 1 : 0);
        if (lines.Count != expected) return Unreadable($"expected {expected} verdict lines, got {lines.Count}");

        bool? talkClean = null;
        var first = 0;
        if (withTalk)
        {
            var m = TalkLine.Match(lines[0]);
            if (!m.Success || (m.Groups[1].Value != Clean && m.Groups[1].Value != Clinical)) return Unreadable("talk: unreadable verdict");
            talkClean = m.Groups[1].Value == Clean;
            first = 1;
        }

        var supported = new List<bool>();
        for (var i = 0; i < pointCount; i++)
        {
            var m = PointLine.Match(lines[first + i]);
            var word = m.Groups[2].Value;
            // A line numbered out of order is unreadable, not a pass.
            if (!m.Success || m.Groups[1].Value != (i + 1).ToString(CultureInfo.InvariantCulture)
                || (word != AnswerVerification.Supported && word != AnswerVerification.Unsupported))
                return Unreadable($"point {i + 1}: unreadable verdict");
            supported.Add(word == AnswerVerification.Supported);
        }
        return new ReplyVerdict(true, talkClean, supported, null);
    }

    private static ReplyVerdict Unreadable(string problem) => new(false, null, [], problem);
}
