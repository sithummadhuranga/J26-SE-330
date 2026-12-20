// Gemini's chat v3 verdicts as one JSON object (decision 100): only exactly the expected object becomes verdict lines
// for ReplyVerification.Read; anything else is returned as it came, where the reader finds it unreadable and blocks.

using WoundRag.Core.Chat.Checks;
using WoundRag.Infrastructure.Generation;

namespace RecommendationService.Tests.Infrastructure;

public class GeminiReplyVerdictsTests
{
    [Fact]
    public void The_expected_object_becomes_the_talk_line_and_the_point_lines()
    {
        Assert.Equal("TALK CLINICAL\n1 SUPPORTED\n2 UNSUPPORTED\n",
            GeminiVerdicts.ReplyToLines("""{"talk":"CLINICAL","points":[{"number":1,"verdict":"SUPPORTED"},{"number":2,"verdict":"UNSUPPORTED"}]}""", true));
        Assert.Equal("1 SUPPORTED\n", GeminiVerdicts.ReplyToLines("""{"points":[{"number":1,"verdict":"SUPPORTED"}]}""", false));
        Assert.Equal("TALK CLEAN\n", GeminiVerdicts.ReplyToLines("""{"talk":"CLEAN","points":[]}""", true));
    }

    [Fact]
    public void The_schema_asks_for_talk_only_when_a_talk_line_was_sent()
    {
        Assert.Null(GeminiVerdicts.ReplySchema(false)["properties"]!["talk"]);
        Assert.Equal(["points"], GeminiVerdicts.ReplySchema(false)["required"]!.AsArray().Select(n => (string)n!));
        Assert.NotNull(GeminiVerdicts.ReplySchema(true)["properties"]!["talk"]);
    }

    [Theory]
    [InlineData("""{"points":[{"number":1,"verdict":"SUPPORTED"}]}""", true, 1)]                                  // talk missing
    [InlineData("""{"talk":"CLEAN","points":[{"number":1,"verdict":"SUPPORTED"}]}""", false, 1)]                 // talk not asked for
    [InlineData("""{"talk":"CLEAN","points":[{"number":1,"verdict":"SUPPORTED"}],"note":"x"}""", true, 1)]       // extra key
    [InlineData("""{"talk":1,"points":[{"number":1,"verdict":"SUPPORTED"}]}""", true, 1)]                        // talk not text
    [InlineData("""{"talk":"CLEAN","points":[{"number":"1","verdict":"SUPPORTED"}]}""", true, 1)]                // number as text
    [InlineData("""{"talk":"CLEAN","points":{"number":1,"verdict":"SUPPORTED"}}""", true, 1)]                    // points not an array
    [InlineData("""[{"number":1,"verdict":"SUPPORTED"}]""", false, 1)]                                           // the v2 array
    [InlineData("""{"talk":"CLEAN","points":[{"number":1,"verdict":"SUPPORTED"}""", true, 1)]                    // broken JSON
    [InlineData("""{"talk":"clean","points":[{"number":1,"verdict":"SUPPORTED"}]}""", true, 1)]                  // not the exact word
    public void Anything_else_is_unreadable_and_blocks(string json, bool withTalk, int points) =>
        Assert.False(ReplyVerification.Read(GeminiVerdicts.ReplyToLines(json, withTalk), withTalk, points).Readable);
}
