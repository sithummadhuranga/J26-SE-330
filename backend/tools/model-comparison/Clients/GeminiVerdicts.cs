// Gemini as the support checker (author's decision of 14 Dec 2026, option A). Measured on 13 Dec 2026, Gemini answers
// "1. SUPPORTED" where the verdict reader expects "1 SUPPORTED". Rather than loosen the reader, Gemini is asked for
// JSON under an enforced schema, and each item is rewritten as the exact line the reader expects. The reader itself is
// unchanged and still checks the count, the numbering and the words. Anything that is not exactly the expected JSON
// is handed to the reader as it came, where it is unreadable and blocks.

using System.Globalization;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using WoundRag.Core.Generation;

namespace ModelComparison.Clients;

public static class GeminiVerdicts
{
    public const string JsonNote = """

        Give the answer as the JSON array the response schema defines: one item per statement, in
        order, with the statement's number and its verdict.
        """;

    // The same note for the translation check, which numbers pairs, not statements.
    public const string EquivalenceJsonNote = """

        Give the answer as the JSON array the response schema defines: one item per pair, in order,
        with the pair's number and its verdict.
        """;

    public static JsonObject SupportSchema() => Schema("SUPPORTED", "UNSUPPORTED");

    // The chat's translation check (AnswerVerification.EquivalenceInstructions) answers SAME or DIFFERENT.
    public static JsonObject EquivalenceSchema() => Schema("SAME", "DIFFERENT");

    private static JsonObject Schema(string pass, string fail) => new()
    {
        ["type"] = "ARRAY",
        ["items"] = new JsonObject
        {
            ["type"] = "OBJECT",
            ["properties"] = new JsonObject
            {
                ["number"] = new JsonObject { ["type"] = "INTEGER" },
                ["verdict"] = new JsonObject { ["type"] = "STRING", ["enum"] = new JsonArray(pass, fail) },
            },
            ["required"] = new JsonArray("number", "verdict"),
            ["propertyOrdering"] = new JsonArray("number", "verdict"),
        },
    };

    // The chat's support prompt, word for word, with only the note on the answer's form added.
    public static PromptText SupportPrompt(PromptText linePrompt) => new(linePrompt.System + JsonNote, linePrompt.User);

    // "[{"number":1,"verdict":"SUPPORTED"}]" -> "1 SUPPORTED". Extra keys, other types or other shapes: returned as is.
    public static string ToLines(string text)
    {
        try
        {
            using var doc = JsonDocument.Parse(text);
            if (doc.RootElement.ValueKind != JsonValueKind.Array) return text;
            var lines = new StringBuilder();
            foreach (var item in doc.RootElement.EnumerateArray())
            {
                if (item.ValueKind != JsonValueKind.Object || item.EnumerateObject().Count() != 2) return text;
                if (!item.TryGetProperty("number", out var n) || n.ValueKind != JsonValueKind.Number || !n.TryGetInt32(out var number)) return text;
                if (!item.TryGetProperty("verdict", out var v) || v.ValueKind != JsonValueKind.String) return text;
                lines.Append(number.ToString(CultureInfo.InvariantCulture)).Append(' ').Append(v.GetString()).Append('\n');
            }
            return lines.ToString();
        }
        catch (JsonException)
        {
            return text;
        }
    }
}
