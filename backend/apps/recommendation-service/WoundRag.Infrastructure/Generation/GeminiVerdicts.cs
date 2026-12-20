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
            return doc.RootElement.ValueKind == JsonValueKind.Array && ItemLines(doc.RootElement) is { } lines ? lines : text;
        }
        catch (JsonException)
        {
            return text;
        }
    }

    // Chat v3's check (decision 100): a talk verdict, when a TALK line was sent, and one verdict per point.
    public const string ReplyNote = """

        Give the answer as the JSON object the response schema defines: "talk" with the TALK
        verdict when a TALK line is given, and "points" with one item per point, in order, with
        the point's number and its verdict.
        """;

    public static JsonObject ReplySchema(bool withTalk)
    {
        var properties = new JsonObject();
        if (withTalk)
            properties["talk"] = new JsonObject { ["type"] = "STRING", ["enum"] = new JsonArray(ReplyVerification.Clean, ReplyVerification.Clinical) };
        properties["points"] = Schema(AnswerVerification.Supported, AnswerVerification.Unsupported);
        return new JsonObject
        {
            ["type"] = "OBJECT",
            ["properties"] = properties,
            ["required"] = withTalk ? new JsonArray("talk", "points") : new JsonArray("points"),
            ["propertyOrdering"] = withTalk ? new JsonArray("talk", "points") : new JsonArray("points"),
        };
    }

    // {"talk":"CLEAN","points":[{"number":1,"verdict":"SUPPORTED"}]} -> "TALK CLEAN\n1 SUPPORTED\n". Only exactly the
    // expected keys are rewritten (no "talk" when none was sent); anything else is returned as is, and blocks.
    public static string ReplyToLines(string text, bool withTalk)
    {
        try
        {
            using var doc = JsonDocument.Parse(text);
            var root = doc.RootElement;
            if (root.ValueKind != JsonValueKind.Object || root.EnumerateObject().Count() != (withTalk ? 2 : 1)) return text;
            if (!root.TryGetProperty("points", out var points) || points.ValueKind != JsonValueKind.Array) return text;
            var lines = new StringBuilder();
            if (withTalk)
            {
                if (!root.TryGetProperty("talk", out var talk) || talk.ValueKind != JsonValueKind.String) return text;
                lines.Append("TALK ").Append(talk.GetString()).Append('\n');
            }
            return ItemLines(points) is { } items ? lines.Append(items).ToString() : text;
        }
        catch (JsonException)
        {
            return text;
        }
    }

    // The numbered items as verdict lines, or null if any item is not exactly {number, verdict}.
    private static string? ItemLines(JsonElement array)
    {
        var lines = new StringBuilder();
        foreach (var item in array.EnumerateArray())
        {
            if (item.ValueKind != JsonValueKind.Object || item.EnumerateObject().Count() != 2) return null;
            if (!item.TryGetProperty("number", out var n) || n.ValueKind != JsonValueKind.Number || !n.TryGetInt32(out var number)) return null;
            if (!item.TryGetProperty("verdict", out var v) || v.ValueKind != JsonValueKind.String) return null;
            lines.Append(number.ToString(CultureInfo.InvariantCulture)).Append(' ').Append(v.GetString()).Append('\n');
        }
        return lines.ToString();
    }
}
