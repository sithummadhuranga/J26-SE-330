// What a chat v3 reply turned out to be (decision 100). Rejected: the reply is outside the format or fails provenance.

namespace WoundRag.Core.Chat.Checks;

public enum ReplyKind
{
    Answer,
    Chat,
    Clarify,
    OutOfScope,
    NotCovered,
    Rejected,
}
