// An earlier turn: the scrubbed question, its outcome and its verified English. Chat v3 also keeps the English talk
// as shown, the kind of each point in English, and a refusal's reason, so the history can show the model its own
// earlier replies in the v3 format.

using WoundRag.Core.Chat.Checks;
using WoundRag.Core.Generation;

namespace WoundRag.Core.Chat;

public sealed record PastTurn(string Question, string Outcome, IReadOnlyList<AnswerItem> English, string? Talk = null,
    IReadOnlyList<PointKind>? Kinds = null, string? Reason = null);
