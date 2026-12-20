// Reads a chat v3 reply (decision 100): "TYPE:" first; "REASON:" only with out_of_scope; an optional one-line
// "TALK:"; then point lines "DO:", "CONSIDER:", "AVOID:", "ASSESS:" or "EXPLAIN:", each ending in tags issued in
// this session. Anything else rejects the reply, and one bad tag rejects the whole reply (invariant 4, unchanged).
// For out_of_scope and not_covered only TYPE and REASON are read: nothing else the model wrote is ever shown.

using System.Text.RegularExpressions;
using WoundRag.Core.Generation;

namespace WoundRag.Core.Chat.Checks;

// Reads chat v3 replies.
public static class ReplyReader
{
    public const string TypeAnswer = "answer";
    public const string TypeChat = "chat";
    public const string TypeClarify = "clarify";
    public const string TypeOutOfScope = "out_of_scope";
    public const string TypeNotCovered = "not_covered";

    public const int MaxTalkWords = 35;
    public const int MaxPoints = 6;
    public const int MaxClarifyPoints = 4;

    private static readonly Regex TagInTalk = new(@"\[\s*S\s*\d", RegexOptions.CultureInvariant | RegexOptions.IgnoreCase);

    public static ReadReply Read(string text, IReadOnlySet<string> issuedTags)
    {
        var lines = text.Split('\n').Select((l, i) => (Text: l.Trim(), Number: i + 1)).Where(l => l.Text.Length > 0).ToList();
        if (lines.Count == 0) return Rejected("empty reply");

        var type = Value(lines[0].Text, "TYPE");
        if (type is null) return Rejected($"line {lines[0].Number}: not a TYPE line");
        switch (type)
        {
            case TypeNotCovered:
                return new ReadReply(ReplyKind.NotCovered, null, null, false, [], null);
            case TypeOutOfScope:
                var reason = lines.Count > 1 ? Value(lines[1].Text, "REASON") : null;
                return new ReadReply(ReplyKind.OutOfScope, RefusalReasons.All.Contains(reason) ? reason : null, null, false, [], null);
            case TypeAnswer or TypeChat or TypeClarify:
                break;
            default:
                return Rejected($"line {lines[0].Number}: unknown type");
        }
        var kind = type switch { TypeAnswer => ReplyKind.Answer, TypeChat => ReplyKind.Chat, _ => ReplyKind.Clarify };

        // R3 (20 Dec 2026): DeepSeek copied the format list and wrote an empty "REASON:" (once "REASON: other") under
        // an answer in 5 of 64 turns. A reason is only read with out_of_scope and never shown, so a REASON line right
        // after TYPE is skipped here; anywhere else it is still outside the format.
        var next = lines.Count > 1 && Value(lines[1].Text, "REASON") is not null ? 2 : 1;
        string? talk = null;
        if (next < lines.Count && Value(lines[next].Text, "TALK") is { } t)
        {
            talk = t.Length == 0 ? null : t;
            next++;
        }

        var kinds = new List<PointKind>();
        var bodies = new List<string>();
        for (var i = next; i < lines.Count; i++)
        {
            if (PointKinds.Split(lines[i].Text) is not { } point) return Rejected($"line {lines[i].Number}: not a point line");
            kinds.Add(point.Kind);
            bodies.Add(point.Body);
        }

        switch (kind)
        {
            case ReplyKind.Chat when talk is null: return Rejected("chat reply without TALK");
            case ReplyKind.Chat when bodies.Count > 0: return Rejected("chat reply with points");
            case ReplyKind.Answer when bodies.Count == 0: return Rejected("answer without points");
            case ReplyKind.Clarify when kinds.FindIndex(k => k != PointKind.Assess) is var bad and >= 0:
                return Rejected($"point {bad + 1}: only ASSESS points may come with clarify");
            case ReplyKind.Clarify when bodies.Count > MaxClarifyPoints: return Rejected($"more than {MaxClarifyPoints} points with clarify");
        }
        if (bodies.Count > MaxPoints) return Rejected($"more than {MaxPoints} points");

        IReadOnlyList<AnswerItem> items = [];
        if (bodies.Count > 0)
        {
            var (read, problem) = ChatAnswerReader.Items(bodies, issuedTags);
            if (problem is not null) return Rejected(problem.Replace("statement ", "point ", StringComparison.Ordinal));
            items = read;
        }
        var points = items.Select((item, i) => new ReplyPoint(kinds[i], item)).ToList();
        return new ReadReply(kind, null, talk, talk is not null && NeedsReplacing(talk), points, null);
    }

    public static int Words(string text) => text.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries).Length;

    // Over the word limit, or citing a passage (talk never carries a clinical claim, so it never needs a tag).
    private static bool NeedsReplacing(string talk) => Words(talk) > MaxTalkWords || TagInTalk.IsMatch(talk);

    // "KEY: value" -> "value"; any other line -> null.
    private static string? Value(string line, string key) =>
        line.StartsWith(key + ":", StringComparison.Ordinal) ? line[(key.Length + 1)..].Trim() : null;

    private static ReadReply Rejected(string problem) => new(ReplyKind.Rejected, null, null, false, [], problem);
}
