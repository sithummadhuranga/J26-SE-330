// What a chat v3 turn adds to ChatTurnResult (decision 100), present when the model's reply was read and shown or
// refused. Type is the reply type on the wire (ReplyReader.Type*). Talk is the English talk as shown (the model's
// after a CLEAN verdict, otherwise the neutral line), ShownTalk the same in the shown language. Kinds and PointNotices
// run parallel to ChatTurnResult.English: one kind and one depends-on notice (or null) per shown point. Dropped are
// the points removed by the verifier (decision 101), kept for the audit and never shown.

using WoundRag.Core.Chat.Checks;

namespace WoundRag.Core.Chat;

public sealed record ReplyDetails(
    string Type,
    string? Reason,
    string? Talk,
    string? ShownTalk,
    bool TalkReplaced,
    IReadOnlyList<PointKind> Kinds,
    IReadOnlyList<string?> PointNotices,
    IReadOnlyList<ReplyPoint> Dropped);
