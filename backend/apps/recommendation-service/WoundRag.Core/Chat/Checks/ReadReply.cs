// A read chat v3 reply. Reason is a known refusal reason or null. TalkNeedsReplacing: the talk is over the word limit
// or cites a passage, so code replaces it without asking the verifier. Problem names a line or point number, never
// text.

namespace WoundRag.Core.Chat.Checks;

public sealed record ReadReply(ReplyKind Kind, string? Reason, string? Talk, bool TalkNeedsReplacing, IReadOnlyList<ReplyPoint> Points,
    string? Problem);
