// Gemini's checker verdicts as JSON (option A, 14 Dec 2026): the schema, the one sentence added to the check's own
// prompt, and the strict rewrite into verdict lines. Only exactly the expected JSON is rewritten; anything else is
// returned as it came, where the unchanged reader finds it unreadable and blocks.

using System.Globalization;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using WoundRag.Core.Chat.Checks;

namespace WoundRag.Infrastructure.Generation;

public static class GeminiVerdicts
{
    // The wording measured in Stage 1 for the support check; the translation check numbers pairs, not statements.
    public const string StatementNote = """

        Give the answer as the JSON array the response schema defines: one item per statement, in
        order, with the statement's number and its verdict.
        """;

    public const string PairNote = """

        Give the answer as the JSON array the response schema defines: one item per pair, in order,
        with the pair's number and its verdict.
        """;

    public static string Note(string pass) => pass == AnswerVerification.Same ? PairNote : StatementNote;

    public static JsonObject Schema(string pass, string fail) => new()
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

    // [{"number":1,"verdict":"SUPPORTED"}] -> "1 SUPPORTED\n". Extra keys, other types or other shapes: returned as is.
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
