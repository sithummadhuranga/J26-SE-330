// Outcome codes of a turn (stored, audited and shown).

namespace WoundRag.Core.Chat;

public static class ChatOutcome
{
    public const string Answered = "answered";
    public const string NotCovered = "not_covered";
    public const string OutOfScope = "out_of_scope";
    public const string Blocked = "blocked";
    public const string Unavailable = "unavailable";

    // Chat v3 (decision 100): a talk-only reply, and a clarifying reply with at most 4 Assess points.
    public const string Chat = "chat";
    public const string Clarify = "clarify";
}
