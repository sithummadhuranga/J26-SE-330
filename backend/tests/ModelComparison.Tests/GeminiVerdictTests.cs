// Gemini's JSON verdicts go through the chat's unchanged strict reader: only exactly the expected JSON becomes
// verdict lines, and anything else still blocks.

using ModelComparison.Clients;
using WoundRag.Core.Chat.Checks;
using WoundRag.Core.Generation;

namespace ModelComparison.Tests;

public class GeminiVerdictTests
{
    private static Verdict Read(string json, int count) => AnswerVerification.ReadSupport(GeminiVerdicts.ToLines(json), count);

    [Fact]
    public void Expected_json_passes_when_every_statement_is_supported()
    {
        Assert.Equal("1 SUPPORTED\n2 SUPPORTED\n", GeminiVerdicts.ToLines("""[{"number":1,"verdict":"SUPPORTED"},{"number":2,"verdict":"SUPPORTED"}]"""));
        Assert.True(Read("""[{"number":1,"verdict":"SUPPORTED"},{"number":2,"verdict":"SUPPORTED"}]""", 2).Passed);
    }

    [Fact]
    public void One_unsupported_statement_blocks() =>
        Assert.Equal("statement 2: unsupported", Read("""[{"number":1,"verdict":"SUPPORTED"},{"number":2,"verdict":"UNSUPPORTED"}]""", 2).Problem);

    [Theory]
    [InlineData("""[{"number":2,"verdict":"SUPPORTED"},{"number":1,"verdict":"SUPPORTED"}]""", 2)] // out of order
    [InlineData("""[{"number":1,"verdict":"SUPPORTED"}]""", 2)]                                       // one missing
    [InlineData("""[]""", 1)]                                                                         // empty
    [InlineData("""[{"number":1,"verdict":"supported"}]""", 1)]                                       // not the exact word
    [InlineData("""[{"number":1,"verdict":"SUPPORTED","note":"x"}]""", 1)]                            // extra key
    [InlineData("""[{"number":"1","verdict":"SUPPORTED"}]""", 1)]                                     // number as text
    [InlineData("""{"number":1,"verdict":"SUPPORTED"}""", 1)]                                         // not an array
    [InlineData("""[{"number":1,"verdict":"SUPPORTED"}""", 1)]                                        // broken JSON
    [InlineData("1. SUPPORTED", 1)]                                                                   // the old answer
    public void Anything_else_blocks(string json, int count) => Assert.False(Read(json, count).Passed);

    [Fact]
    public void The_checker_prompt_is_the_chat_prompt_with_only_the_json_note_added()
    {
        var line = new PromptText(AnswerVerification.SupportInstructions, "Passages: ...");
        var json = GeminiVerdicts.SupportPrompt(line);
        Assert.Equal(AnswerVerification.SupportInstructions + GeminiVerdicts.JsonNote, json.System);
        Assert.Equal(line.User, json.User);
    }
}
