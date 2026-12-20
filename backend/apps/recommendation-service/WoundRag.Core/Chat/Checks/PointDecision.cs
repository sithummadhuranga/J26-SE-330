// What the drop rules decided: the points shown, the points dropped, or why the whole reply is blocked.

namespace WoundRag.Core.Chat.Checks;

public sealed record PointDecision(IReadOnlyList<ReplyPoint> Kept, IReadOnlyList<ReplyPoint> Dropped, string? BlockReason);
