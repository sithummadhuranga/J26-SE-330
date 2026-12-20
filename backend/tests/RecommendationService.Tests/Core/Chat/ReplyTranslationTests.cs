// Chat v3 translation (plan rule 10): the prompt with and without the glossary, the structure check that every line,
// prefix and tag survived, and the per-line equivalence verdicts. Texts are synthetic placeholders.

using WoundRag.Core.Chat;
using WoundRag.Core.Chat.Checks;
using WoundRag.Core.Generation;

namespace RecommendationService.Tests.Core.Chat;

public class ReplyTranslationTests
{
    private static ReplyPoint P(PointKind kind, string text, params string[] cite) => new(kind, new AnswerItem(text, cite));

    private static readonly List<ReplyPoint> Points = [P(PointKind.Do, "Do it", "S1"), P(PointKind.Avoid, "Do not", "S2", "S3")];

    [Fact]
    public void The_prompt_sends_the_talk_and_points_with_their_prefixes_and_the_glossary_for_the_language()
    {
        var prompt = ReplyTranslation.Prompt(ChatLanguage.Sinhala, "Here it is.", Points);
        Assert.Equal("TALK: Here it is.\nDO: Do it [S1]\nAVOID: Do not [S2][S3]\n", prompt.User);
        Assert.Contains("into Sinhala", prompt.System);
        Assert.Contains("Glossary:\noffloading: keep\n", prompt.System);
        Assert.Contains("consider not using X: X භාවිත නොකිරීම සලකා බලන්න", prompt.System);

        var bare = ReplyTranslation.Prompt(ChatLanguage.Tamil, null, Points, withGlossary: false);
        Assert.DoesNotContain("Glossary", bare.System);
        Assert.DoesNotContain("TALK: ", bare.User);
    }

    [Fact]
    public void English_is_never_translated_and_has_no_glossary()
    {
        Assert.Throws<ArgumentException>(() => ReplyTranslation.Prompt(ChatLanguage.English, null, Points));
        Assert.Throws<ArgumentException>(() => TranslationGlossary.Block(ChatLanguage.English));
    }

    [Fact]
    public void A_translation_that_keeps_every_line_prefix_and_tag_passes_the_structure_check()
    {
        var r = ReplyTranslation.Read("TALK: මෙන්න.\nDO: කරන්න [S1]\nAVOID: නොකරන්න [S2][S3]", "Here it is.", Points);
        Assert.Null(r.Problem);
        Assert.Equal("මෙන්න.", r.Talk);
        Assert.Equal(["කරන්න", "නොකරන්න"], r.Points.Select(p => p.Text));
        Assert.Equal(["S2", "S3"], r.Points[1].Cite);
    }

    [Theory]
    [InlineData("TALK: t\nDO: a [S1]", "expected 3 lines, got 2")]
    [InlineData("t\nDO: a [S1]\nAVOID: b [S2][S3]", "line 1: no TALK prefix")]
    [InlineData("TALK: t\nCONSIDER: a [S1]\nAVOID: b [S2][S3]", "point 1: kind prefix changed or missing")]
    [InlineData("TALK: t\nDO: a [S1]\nAVOID: b [S3][S2]", "point 2: tags differ from the English")]
    [InlineData("TALK: t\nDO: a [S1]\nAVOID: b [S2]", "point 2: tags differ from the English")]
    [InlineData("TALK: t\nDO: a [S9]\nAVOID: b [S2][S3]", "point 1: tag [S9] was not issued")]
    [InlineData("TALK:\nDO: a [S1]\nAVOID: b [S2][S3]", "line 1: empty talk")]
    public void A_translation_that_loses_a_line_prefix_or_tag_is_refused(string text, string problem) =>
        Assert.Equal(problem, ReplyTranslation.Read(text, "talk", Points).Problem);

    [Fact]
    public void The_equivalence_prompt_numbers_the_talk_first_then_each_point()
    {
        var translation = new ReplyTranslationResult("මෙන්න.", [new AnswerItem("කරන්න", ["S1"]), new AnswerItem("නොකරන්න", ["S2", "S3"])], null);
        var prompt = ReplyTranslation.EquivalencePrompt(ChatLanguage.Sinhala, "Here it is.", Points, translation);
        Assert.Equal("""
            1. English: TALK: Here it is.
               Sinhala: TALK: මෙන්න.
            2. English: DO: Do it [S1]
               Sinhala: DO: කරන්න [S1]
            3. English: AVOID: Do not [S2][S3]
               Sinhala: AVOID: නොකරන්න [S2][S3]

            """, prompt.User);
        Assert.Contains("Glossary:", prompt.System);
        Assert.DoesNotContain("Glossary", ReplyTranslation.EquivalenceInstructions(ChatLanguage.Sinhala, withGlossary: false));
    }

    [Fact]
    public void Equivalence_verdicts_are_read_per_line_and_anything_malformed_is_null()
    {
        Assert.Equal([true, false, true], ReplyTranslation.ReadEquivalence("1 SAME\n2 DIFFERENT\n3 SAME", 3));
        Assert.Null(ReplyTranslation.ReadEquivalence("1 SAME", 2));
        Assert.Null(ReplyTranslation.ReadEquivalence("2 SAME\n1 SAME", 2));
        Assert.Null(ReplyTranslation.ReadEquivalence("1 SUPPORTED", 1));
    }

    [Fact]
    public void The_glossary_keeps_guideline_terms_in_english_and_gives_one_wording_per_language()
    {
        var si = TranslationGlossary.Block(ChatLanguage.Sinhala);
        var ta = TranslationGlossary.Block(ChatLanguage.Tamil);
        Assert.All(TranslationGlossary.Keep, term => Assert.Contains(term + ": keep\n", si));
        Assert.Contains("do not X: X නොකරන්න\n", si);
        Assert.Contains("do not X: X செய்ய வேண்டாம்\n", ta);
        Assert.DoesNotContain("செய்ய", si);
        Assert.Equal(si.Split('\n').Length, ta.Split('\n').Length);
    }
}
