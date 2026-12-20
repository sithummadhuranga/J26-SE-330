// One chat turn as stored and shown again later. Chat v3 (rag/0013) adds the reply type, a refusal's reason, the talk as
// checked (English) and as shown, whether code replaced it, each point's kind (from the English items) and each shown
// point's depends-on notice; all null for a turn stored before chat v3.

using WoundRag.Core.Chat.Checks;
using WoundRag.Core.Generation;

namespace WoundRag.Infrastructure.Chat;

public sealed record StoredTurn(int Number, string Question, IReadOnlyList<string> Removed, string Language, string Outcome,
    IReadOnlyList<AnswerItem> English, IReadOnlyList<AnswerItem> Shown, string ShownLanguage, string? Message,
    IReadOnlyList<string> Notices, string? AnsweredBy, DateTimeOffset CreatedAt, string? Type = null, string? Reason = null,
    string? Talk = null, string? ShownTalk = null, bool? TalkReplaced = null, IReadOnlyList<PointKind>? Kinds = null,
    IReadOnlyList<string?>? Notes = null);
