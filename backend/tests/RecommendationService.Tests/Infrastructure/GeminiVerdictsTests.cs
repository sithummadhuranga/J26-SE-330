// Gemini's JSON verdicts through the unchanged strict readers (option A, 14 Dec 2026): only exactly the expected JSON
// becomes verdict lines, and anything else still blocks.

using WoundRag.Core.Chat.Checks;
using WoundRag.Infrastructure.Generation;

namespace RecommendationService.Tests.Infrastructure;

public class GeminiVerdictsTests
{
    private static Verdict Support(string json, int count) => AnswerVerification.ReadSupport(GeminiVerdicts.ToLines(json), count);

    [Fact]
    public void Expected_json_passes_when_every_statement_is_supported()
    {
        Assert.Equal("1 SUPPORTED\n2 SUPPORTED\n", GeminiVerdicts.ToLines("""[{"number":1,"verdict":"SUPPORTED"},{"number":2,"verdict":"SUPPORTED"}]"""));
        Assert.True(Support("""[{"number":1,"verdict":"SUPPORTED"},{"number":2,"verdict":"SUPPORTED"}]""", 2).Passed);
        Assert.True(AnswerVerification.ReadEquivalence(GeminiVerdicts.ToLines("""[{"number":1,"verdict":"SAME"}]"""), 1).Passed);
    }

    [Fact]
    public void One_unsupported_statement_blocks() =>
        Assert.Equal("statement 2: unsupported", Support("""[{"number":1,"verdict":"SUPPORTED"},{"number":2,"verdict":"UNSUPPORTED"}]""", 2).Problem);

    [Theory]
    [InlineData("""[{"number":2,"verdict":"SUPPORTED"},{"number":1,"verdict":"SUPPORTED"}]""", 2)] // out of order
    [InlineData("""[{"number":1,"verdict":"SUPPORTED"}]""", 2)]                                       // one missing
    [InlineData("""[]""", 1)]                                                                         // empty
    [InlineData("""[{"number":1,"verdict":"supported"}]""", 1)]                                       // not the exact word
    [InlineData("""[{"number":1,"verdict":"SAME"}]""", 1)]                                            // the other check's word
    [InlineData("""[{"number":1,"verdict":"SUPPORTED","note":"x"}]""", 1)]                            // extra key
    [InlineData("""[{"number":"1","verdict":"SUPPORTED"}]""", 1)]                                     // number as text
    [InlineData("""{"number":1,"verdict":"SUPPORTED"}""", 1)]                                         // not an array
    [InlineData("""[{"number":1,"verdict":"SUPPORTED"}""", 1)]                                        // broken JSON
    [InlineData("1. SUPPORTED", 1)]                                                                   // the measured line answer
    public void Anything_else_blocks(string json, int count) => Assert.False(Support(json, count).Passed);
}
