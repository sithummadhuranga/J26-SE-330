// The wire prefixes of the point kinds ("DO:", "CONSIDER:" ...), as the answering model writes them and the
// translator keeps them.

namespace WoundRag.Core.Chat.Checks;

public static class PointKinds
{
    public static readonly IReadOnlyList<PointKind> All = [PointKind.Do, PointKind.Consider, PointKind.Avoid, PointKind.Assess, PointKind.Explain];

    public static string Prefix(PointKind kind) => kind switch
    {
        PointKind.Do => "DO",
        PointKind.Consider => "CONSIDER",
        PointKind.Avoid => "AVOID",
        PointKind.Assess => "ASSESS",
        PointKind.Explain => "EXPLAIN",
        _ => throw new ArgumentOutOfRangeException(nameof(kind), kind, "unknown point kind"),
    };

    // "DO: text [S1]" -> (Do, "text [S1]"); a line with no known prefix gives null. Case-sensitive, as the format is.
    public static (PointKind Kind, string Body)? Split(string line)
    {
        foreach (var kind in All)
        {
            var prefix = Prefix(kind) + ":";
            if (line.StartsWith(prefix, StringComparison.Ordinal)) return (kind, line[prefix.Length..].Trim());
        }
        return null;
    }
}
