// A chat v3 point: its kind, and its text with the tags it cites.

using WoundRag.Core.Generation;

namespace WoundRag.Core.Chat.Checks;

public sealed record ReplyPoint(PointKind Kind, AnswerItem Item);
