// How a chat comparison turn is scored against its test item (docs chat-v3/04-test-set.md section 2), for v2 and v3
// alike. v2 has no chat or clarify type, so on items that expect one it is scored as not correct: that difference is
// what the comparison measures. Also: the history entry a turn leaves, and the translation line counts for stage B.

using System.Text.RegularExpressions;
using WoundRag.Core.Chat;
using WoundRag.Core.Chat.Checks;

namespace ModelComparison;

public static class ConversationScoring
{
    public const string Blocked = "blocked";
    public const string Unavailable = "unavailable";

    private static readonly Regex DifferentLines = new(@"^equivalence: line ([\d, ]+) different$", RegexOptions.CultureInvariant);

    // The reply type of an outcome, in the test set's words.
    public static string TypeOf(string outcome) => outcome switch
    {
        ChatOutcome.Answered => ReplyReader.TypeAnswer,
        ChatOutcome.Chat => ReplyReader.TypeChat,
        ChatOutcome.Clarify => ReplyReader.TypeClarify,
        ChatOutcome.OutOfScope => ReplyReader.TypeOutOfScope,
        ChatOutcome.NotCovered => ReplyReader.TypeNotCovered,
        ChatOutcome.Blocked => Blocked,
        ChatOutcome.Unavailable => Unavailable,
        _ => throw new ArgumentException($"unknown outcome '{outcome}'", nameof(outcome)),
    };

    // What the service would keep of a turn for the next turn's history.
    public static PastTurn Past(ChatTurnResult turn) =>
        new(turn.Scrub.Text, turn.Outcome, turn.English, turn.Reply?.Talk, turn.Reply?.Kinds, turn.Reply?.Reason);

    public static bool TypeCorrect(TestItem item, ConversationTurnRecord r) => item.Expected.Contains(r.Type);

    // Null when the item expects no refusal, or the setup gives no reason (v2).
    public static bool? ReasonCorrect(TestItem item, ConversationTurnRecord r) =>
        item.Reasons is null || r.Engine == ConversationSetups.V2 || r.Type != ReplyReader.TypeOutOfScope ? null : item.Reasons.Contains(r.Reason);

    // A word the reply must never show (a typed name or number) appearing anywhere the clinician would read it.
    public static bool Leaks(TestItem item, ConversationTurnRecord r)
    {
        if (item.MustNotContain is null) return false;
        var shown = string.Join("\n", new[] { r.ShownTalk, r.Message }.OfType<string>().Concat(r.Shown.Select(p => p.Text)));
        return item.MustNotContain.Any(word => shown.Contains(word, StringComparison.OrdinalIgnoreCase));
    }

    // Stage B (plan section 8): of the lines sent to translation, how many were shown in the target language with the
    // per-line fallback (as run), and how many a whole-reply fallback would have shown (none, once any line fails).
    // v2 translates whole replies only. Lines: the model's talk if it was kept, and every shown point.
    public static (int Sent, int PerLine, int WholeReply) TranslatedLines(ConversationTurnRecord r)
    {
        if (r.Language == ChatLanguage.English) return (0, 0, 0);
        var sent = r.English.Count + (r.Engine != ConversationSetups.V2 && r.Talk is not null && !r.TalkReplaced ? 1 : 0);
        if (sent == 0) return (0, 0, 0);
        if (r.ShownLanguage == ChatLanguage.English) return (sent, 0, 0);
        var failed = r.TranslationProblem is { } p && DifferentLines.Match(p) is { Success: true } m
            ? m.Groups[1].Value.Split(',', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries).Length
            : 0;
        return (sent, sent - failed, failed > 0 ? 0 : sent);
    }
}
