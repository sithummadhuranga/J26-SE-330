// Chat v3 translation (plan rule 10): the checked English talk and points go to the answering model line by line,
// with the clinical glossary. Code checks that every line, its "TALK:" or kind prefix, and its tags survived; the
// other family's model then judges each line SAME or DIFFERENT, so one failed line falls back alone.

using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;
using WoundRag.Core.Generation;

namespace WoundRag.Core.Chat.Checks;

// Translation prompt, structure check, and the per-line equivalence check for chat v3.
public static class ReplyTranslation
{
    private static readonly Regex VerdictLine = new(@"^(\d+)\s+([A-Z]+)$", RegexOptions.CultureInvariant);

    public static PromptText Prompt(string language, string? talk, IReadOnlyList<ReplyPoint> points, bool withGlossary = true)
    {
        var name = AnswerTranslation.LanguageName(language);
        if (language == ChatLanguage.English) throw new ArgumentException("an English reply is not translated", nameof(language));
        var glossaryRule = withGlossary
            ? $"""
              5. Follow the glossary below. A term marked "keep" stays in English as written. For any
                 other clinical term with no standard {name} word, write the English term in brackets.
              """
            : $"""
              5. For any clinical term with no standard {name} word, write the English term in brackets.
              """;
        var system = new StringBuilder($"""
            You translate a checked clinical decision-support reply from English into {name},
            for a nurse or medical officer in Sri Lanka. The first line may start with "TALK:" and
            has no labels. Every other line starts with a kind (DO:, CONSIDER:, AVOID:, ASSESS: or
            EXPLAIN:) and ends with source labels such as [S2] or [S1][S3].

            Rules:
            1. Translate each line into one line, in the same order. Keep the same number of lines.
            2. Keep "TALK:" and each kind exactly as they are, in English, at the start of the line.
            3. Keep the labels exactly as they are, at the end of the line, with nothing after them.
            4. Keep every number, unit, condition, strength and direction exactly: "do not" stays a
               strong prohibition, "consider not" stays conditional, "consider" stays conditional,
               and a strong action stays direct.
            {glossaryRule}
            6. Write nothing else.
            """);
        if (withGlossary) system.Append("\n\nGlossary:\n").Append(TranslationGlossary.Block(language));

        var user = new StringBuilder();
        if (talk is not null) user.Append("TALK: ").Append(talk).Append('\n');
        foreach (var point in points) user.Append(ReplyVerification.Line(point)).Append('\n');
        return new PromptText(system.ToString(), user.ToString());
    }

    public static ReplyTranslationResult Read(string text, string? talk, IReadOnlyList<ReplyPoint> points)
    {
        var lines = text.Split('\n').Select(l => l.Trim()).Where(l => l.Length > 0).ToList();
        var expected = points.Count + (talk is null ? 0 : 1);
        if (lines.Count != expected) return Refused($"expected {expected} lines, got {lines.Count}");

        string? translatedTalk = null;
        var first = 0;
        if (talk is not null)
        {
            if (!lines[0].StartsWith("TALK:", StringComparison.Ordinal)) return Refused("line 1: no TALK prefix");
            translatedTalk = lines[0]["TALK:".Length..].Trim();
            if (translatedTalk.Length == 0) return Refused("line 1: empty talk");
            first = 1;
        }

        var bodies = new List<string>();
        for (var i = 0; i < points.Count; i++)
        {
            var split = PointKinds.Split(lines[first + i]);
            if (split is not { } s || s.Kind != points[i].Kind) return Refused($"point {i + 1}: kind prefix changed or missing");
            bodies.Add(s.Body);
        }
        if (bodies.Count == 0) return new ReplyTranslationResult(translatedTalk, [], null);

        var issued = points.SelectMany(p => p.Item.Cite).ToHashSet(StringComparer.Ordinal);
        var (items, problem) = ChatAnswerReader.Items(bodies, issued);
        if (problem is not null) return Refused(problem.Replace("statement ", "point ", StringComparison.Ordinal));
        for (var i = 0; i < items.Count; i++)
        {
            if (!items[i].Cite.SequenceEqual(points[i].Item.Cite, StringComparer.Ordinal))
                return Refused($"point {i + 1}: tags differ from the English");
        }
        return new ReplyTranslationResult(translatedTalk, items, null);
    }

    public static string EquivalenceInstructions(string language, bool withGlossary = true)
    {
        var name = AnswerTranslation.LanguageName(language);
        var text = new StringBuilder($"""
            You check a translation of a clinical decision-support reply into {name}. You are
            given numbered pairs: an English line and its translation. A pair may be the TALK line,
            which has no labels; other pairs end with the same source labels.{(withGlossary ? " You are also given\nthe glossary the translator followed." : "")}

            For each pair, decide whether the translation says what the English says: the same
            facts, numbers, sites, conditions, strength and direction, with nothing added or left
            out. Natural {name} grammar{(withGlossary ? ", and English terms kept as the glossary says," : "")} are the
            SAME.

            Answer with one line per pair, in order, and nothing else:
            <number> SAME
            or
            <number> DIFFERENT
            """);
        if (withGlossary) text.Append("\n\nGlossary:\n").Append(TranslationGlossary.Block(language));
        return text.ToString();
    }

    public static PromptText EquivalencePrompt(string language, string? talk, IReadOnlyList<ReplyPoint> points,
        ReplyTranslationResult translation, bool withGlossary = true)
    {
        var name = AnswerTranslation.LanguageName(language);
        var user = new StringBuilder();
        var number = 0;
        if (talk is not null)
        {
            number++;
            user.Append(number).Append(". English: TALK: ").Append(talk).Append('\n');
            user.Append("   ").Append(name).Append(": TALK: ").Append(translation.Talk).Append('\n');
        }
        for (var i = 0; i < points.Count; i++)
        {
            number++;
            user.Append(number).Append(". English: ").Append(ReplyVerification.Line(points[i])).Append('\n');
            user.Append("   ").Append(name).Append(": ").Append(ReplyVerification.Line(points[i] with { Item = translation.Points[i] })).Append('\n');
        }
        return new PromptText(EquivalenceInstructions(language, withGlossary), user.ToString());
    }

    // One SAME (true) or DIFFERENT (false) per pair, in order; null when any line is missing, extra, out of order or
    // unreadable, which never counts as a pass.
    public static IReadOnlyList<bool>? ReadEquivalence(string text, int count)
    {
        var lines = text.Split('\n').Select(l => l.Trim()).Where(l => l.Length > 0).ToList();
        if (lines.Count != count) return null;
        var same = new List<bool>();
        for (var i = 0; i < lines.Count; i++)
        {
            var m = VerdictLine.Match(lines[i]);
            var word = m.Groups[2].Value;
            if (!m.Success || m.Groups[1].Value != (i + 1).ToString(CultureInfo.InvariantCulture)
                || (word != AnswerVerification.Same && word != AnswerVerification.Different))
                return null;
            same.Add(word == AnswerVerification.Same);
        }
        return same;
    }

    private static ReplyTranslationResult Refused(string problem) => new(null, [], problem);
}
