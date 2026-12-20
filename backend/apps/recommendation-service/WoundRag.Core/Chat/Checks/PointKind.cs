// The kind of a chat v3 point (decision 100): the group it is shown in, and the strength the verifier holds it to.

namespace WoundRag.Core.Chat.Checks;

public enum PointKind
{
    Do,
    Consider,
    Avoid,
    Assess,
    Explain,
}
