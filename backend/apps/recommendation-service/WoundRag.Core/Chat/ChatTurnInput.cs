// A question and the session context it is asked in. Observed is Obs(x), the fields the assessment recorded; chat v3
// uses it for the depends-on notice, and leaves the notice out when it is null.

namespace WoundRag.Core.Chat;

public sealed record ChatTurnInput(string Question, string LanguageChoice, string Findings,
    IReadOnlyList<string> WithheldFields, IReadOnlyList<PastTurn> History, IReadOnlyList<string>? Observed = null);
