// The verifier's verdict on a chat v3 reply. Readable is false when any line is missing, extra, out of order or
// not a verdict; then TalkClean and Supported mean nothing. TalkClean is null when no talk was sent.

namespace WoundRag.Core.Chat.Checks;

public sealed record ReplyVerdict(bool Readable, bool? TalkClean, IReadOnlyList<bool> Supported, string? Problem);
