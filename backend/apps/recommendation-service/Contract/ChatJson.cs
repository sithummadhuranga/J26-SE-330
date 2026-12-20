// Writes the chat's session and turn bodies (draft rag-chat.schema.json, 0.2). A turn lists the citation of every tag its
// statements and its verified English cite, so the phone can show each passage's source, grade and page. Chat v3 adds
// the reply type, a refusal's reason, the talk as shown, each point's kind and depends-on note, and code's group
// headings in the shown language; all null for a turn stored before chat v3.

using System.Globalization;
using System.Text.Json.Nodes;
using WoundRag.Core.Chat;
using WoundRag.Core.Chat.Checks;
using WoundRag.Core.Generation;
using WoundRag.Infrastructure.Chat;

namespace RecommendationService.Contract;

public static class ChatJson
{
    public static JsonObject Session(ChatSession session) => new()
    {
        ["sessionId"] = session.SessionId.ToString(),
        ["caseId"] = session.CaseId.ToString(),
        ["revision"] = session.Revision,
        ["corpusVersion"] = session.CorpusVersion,
        ["turns"] = new JsonArray([.. session.Turns.Select(t => (JsonNode)Turn(session, t))]),
    };

    public static JsonObject Turn(ChatSession session, StoredTurn turn) => new()
    {
        ["turn"] = turn.Number,
        ["question"] = turn.Question,
        ["removed"] = Strings(turn.Removed),
        ["language"] = turn.Language,
        ["outcome"] = turn.Outcome,
        ["shownLanguage"] = turn.ShownLanguage,
        ["statements"] = Statements(turn.Shown, turn.Kinds, turn.Notes),
        ["english"] = Statements(turn.English, turn.Kinds, null),
        ["message"] = turn.Message,
        ["notices"] = Strings(turn.Notices),
        ["citations"] = Citations(session, turn),
        ["answeredBy"] = turn.AnsweredBy,
        ["createdAt"] = turn.CreatedAt.ToUniversalTime().ToString("O", CultureInfo.InvariantCulture),
        ["type"] = turn.Type,
        ["reason"] = turn.Reason,
        ["talk"] = turn.ShownTalk,
        ["headings"] = Headings(turn),
    };

    // The headings of the kinds this turn shows, in the language it is shown in; null when it shows no points.
    private static JsonObject? Headings(StoredTurn turn)
    {
        if (turn.Kinds is not { Count: > 0 } kinds || turn.Shown.Count == 0) return null;
        var texts = ChatTexts.Replies(turn.ShownLanguage);
        var headings = new JsonObject();
        foreach (var kind in PointKinds.All.Where(kinds.Contains)) headings[PostgresChatRepository.KindName(kind)] = texts.Heading(kind);
        return headings;
    }

    private static JsonObject Citations(ChatSession session, StoredTurn turn)
    {
        var byTag = session.Evidence.ToDictionary(e => e.Passage.Tag, StringComparer.Ordinal);
        var cited = turn.Shown.Concat(turn.English).SelectMany(s => s.Cite).Distinct(StringComparer.Ordinal)
            .OrderBy(t => int.Parse(t[1..], CultureInfo.InvariantCulture));
        var citations = new JsonObject();
        foreach (var tag in cited)
        {
            var e = byTag[tag];
            citations[tag] = new JsonObject
            {
                ["chunkId"] = e.Passage.ChunkId,
                ["source"] = e.SubGuideline,
                ["pdfIndex"] = e.PdfIndex,
                ["recommendation"] = e.RecommendationId,
                ["grade"] = e.Grade,
                ["chunkHash"] = e.Passage.ChunkHash,
            };
        }
        return citations;
    }

    private static JsonArray Strings(IEnumerable<string> values) => new([.. values.Select(v => (JsonNode)JsonValue.Create(v))]);

    // kinds and notes run parallel to items; either may be null (a turn stored before chat v3, or the English).
    private static JsonArray Statements(IReadOnlyList<AnswerItem> items, IReadOnlyList<PointKind>? kinds, IReadOnlyList<string?>? notes) =>
        new([.. items.Select((item, i) => (JsonNode)new JsonObject
        {
            ["text"] = item.Text,
            ["cite"] = Strings(item.Cite),
            ["kind"] = kinds is { } k && k.Count == items.Count ? PostgresChatRepository.KindName(k[i]) : null,
            ["note"] = notes is { } n && n.Count == items.Count ? n[i] : null,
        })]);
}
