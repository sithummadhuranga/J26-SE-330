// Decision 101: an unsupported point is dropped, unless the failure says the reply as a whole cannot be trusted.
// The whole reply is blocked when a failed point is an Avoid point (dropping a prohibition is unsafe), when half or
// more of the points failed, when more than 2 failed, or when an answer would keep no point. So a point is dropped
// only from a reply with 3 or more points. Provenance is not decided here: one bad tag has already rejected the reply.
// Clarify (the author's decision after R3, 20 Dec 2026): its points are optional ASSESS points, so every failed one is
// dropped and the checked talk is still shown; a clarify reply may end with no point. Answers keep every rule above.

namespace WoundRag.Core.Chat.Checks;

public static class DropPolicy
{
    public const int MaxDropped = 2;

    public static PointDecision Decide(ReplyKind kind, IReadOnlyList<ReplyPoint> points, IReadOnlyList<bool> supported)
    {
        if (supported.Count != points.Count)
            throw new ArgumentException($"{supported.Count} verdicts for {points.Count} points", nameof(supported));

        var kept = points.Where((_, i) => supported[i]).ToList();
        var dropped = points.Where((_, i) => !supported[i]).ToList();
        if (dropped.Count == 0 || kind == ReplyKind.Clarify) return new PointDecision(kept, dropped, null);

        string? block = null;
        if (dropped.Any(p => p.Kind == PointKind.Avoid)) block = "an Avoid point is unsupported";
        else if (dropped.Count * 2 >= points.Count) block = "half or more of the points are unsupported";
        else if (dropped.Count > MaxDropped) block = $"more than {MaxDropped} points are unsupported";
        else if (kind == ReplyKind.Answer && kept.Count == 0) block = "no point remains";
        return block is null ? new PointDecision(kept, dropped, null) : new PointDecision([], [], block);
    }
}
