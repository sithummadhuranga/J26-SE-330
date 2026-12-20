// Chat sessions, turns and the gated search on rag/0011 and 0013 (Sql/chat_*.sql). Every method also takes a caller's
// connection and transaction, so the database tests can roll everything back.

using System.Globalization;
using System.Text.Json;
using System.Text.Json.Serialization;
using Dapper;
using Npgsql;
using WoundRag.Core.Chat;
using WoundRag.Core.Chat.Agent;
using WoundRag.Core.Chat.Checks;
using WoundRag.Core.Chat.Evidence;
using WoundRag.Core.Gating;
using WoundRag.Core.Generation;

namespace WoundRag.Infrastructure.Chat;

public sealed class PostgresChatRepository(NpgsqlDataSource db) : IChatRepository
{
    private static readonly string StartSql = SqlFiles.Read("chat_start.sql");
    private static readonly string SessionSql = SqlFiles.Read("chat_session_insert.sql");
    private static readonly string ProtocolEvidenceSql = SqlFiles.Read("chat_evidence_from_protocol.sql");
    private static readonly string LoadSql = SqlFiles.Read("chat_session_load.sql");
    private static readonly string SearchSql = SqlFiles.Read("chat_search.sql");
    private static readonly string WithheldSql = SqlFiles.Read("chat_withheld.sql");
    private static readonly string EvidenceSql = SqlFiles.Read("chat_evidence_insert.sql");
    private static readonly string TurnSql = SqlFiles.Read("chat_turn_insert.sql");
    private static readonly string AuditSql = SqlFiles.Read("audit_insert.sql");

    public async Task<ChatStart> StartAsync(Guid caseId, int revision, string corpusVersion, DateTimeOffset now, CancellationToken ct)
    {
        await using var conn = await db.OpenConnectionAsync(ct);
        await using var tx = await conn.BeginTransactionAsync(ct);
        var start = await StartAsync(conn, tx, caseId, revision, corpusVersion, now, ct);
        await tx.CommitAsync(ct);
        return start;
    }

    public async Task<ChatStart> StartAsync(NpgsqlConnection conn, NpgsqlTransaction? tx, Guid caseId, int revision, string corpusVersion,
        DateTimeOffset now, CancellationToken ct)
    {
        var answer = await conn.QuerySingleOrDefaultAsync<AnswerRow>(new CommandDefinition(StartSql, new { caseId, revision }, tx, cancellationToken: ct));
        if (answer is null) return new ChatStart(ChatStartKind.NoAnswer, null);
        if (answer.CorpusVersion != corpusVersion) return new ChatStart(ChatStartKind.CorpusDiffers, null);
        if (answer.SessionId is { } existing) return new ChatStart(ChatStartKind.Existing, existing);

        var inserted = await conn.ExecuteScalarAsync<Guid?>(new CommandDefinition(SessionSql, new
        {
            sessionId = Guid.NewGuid(), requestId = answer.RequestId, version = corpusVersion, createdAt = now.ToUniversalTime(),
        }, tx, cancellationToken: ct));
        if (inserted is null)
        {
            // Another client started it between our read and our insert.
            var raced = await conn.QuerySingleAsync<AnswerRow>(new CommandDefinition(StartSql, new { caseId, revision }, tx, cancellationToken: ct));
            return new ChatStart(ChatStartKind.Existing, raced.SessionId);
        }
        await conn.ExecuteAsync(new CommandDefinition(ProtocolEvidenceSql, new { sessionId = inserted, requestId = answer.RequestId }, tx,
            cancellationToken: ct));
        return new ChatStart(ChatStartKind.Started, inserted);
    }

    public async Task<ChatSession?> LoadAsync(Guid sessionId, CancellationToken ct)
    {
        await using var conn = await db.OpenConnectionAsync(ct);
        return await LoadAsync(conn, null, sessionId, ct);
    }

    public async Task<ChatSession?> LoadAsync(NpgsqlConnection conn, NpgsqlTransaction? tx, Guid sessionId, CancellationToken ct)
    {
        await using var results = await conn.QueryMultipleAsync(new CommandDefinition(LoadSql, new { sessionId }, tx, cancellationToken: ct));
        var head = await results.ReadSingleOrDefaultAsync<SessionRow>();
        if (head is null) return null;
        var evidence = (await results.ReadAsync<EvidenceRow>()).Select(e =>
        {
            // The pack names a chunk by its hash: a different stored hash means the text is not the one cited.
            if (e.PackHash != e.ChunkHash) throw new InvalidOperationException($"session {sessionId}: {e.Tag} no longer matches {e.ChunkId}");
            var grade = e.RecommendationId is null ? null : e.IsBestPractice ? "Best Practice Statement" : $"{e.GradeStrength}; {e.GradeCertainty}";
            return new SessionPassage(new EvidencePassage(e.Tag, e.ChunkId, e.ChunkHash, e.Text, e.MentionedFields), e.SubGuideline, e.PdfIndex, e.RecommendationId, grade);
        }).ToList();
        var turns = (await results.ReadAsync<TurnRow>()).Select(t =>
        {
            var english = Dtos(t.EnglishJson);
            var shown = Dtos(t.ShownJson);
            // Kinds only when every English point has one (a turn stored before chat v3 has none).
            IReadOnlyList<PointKind>? kinds = english.Count > 0 && english.All(i => i.Kind is not null)
                ? [.. english.Select(i => ParseKind(i.Kind!))] : null;
            return new StoredTurn(t.Number, t.Question, t.Removed, t.Language, t.Outcome, Items(english), Items(shown), t.ShownLanguage, t.Message,
                JsonSerializer.Deserialize<string[]>(t.NoticesJson)!, t.AnsweredBy, t.CreatedAt, t.ReplyType, t.Reason, t.Talk, t.ShownTalk,
                t.TalkReplaced, kinds, t.ReplyType is null ? null : [.. shown.Select(i => i.Note)]);
        }).ToList();
        return new ChatSession(head.SessionId, head.RequestId, head.CaseId, head.Revision, head.CorpusVersion, head.Findings, head.Observed,
            head.Withheld, evidence, turns, JsonSerializer.Deserialize<Dictionary<string, string>>(head.ValuesJson));
    }

    public async Task<IReadOnlyList<FoundPassage>> SearchAsync(CorpusInfo corpus, IReadOnlyList<string> observed, string query, int limit,
        CancellationToken ct, IReadOnlyDictionary<string, string>? values = null)
    {
        await using var conn = await db.OpenConnectionAsync(ct);
        return await SearchAsync(conn, null, corpus, observed, query, limit, ct, values);
    }

    public async Task<IReadOnlyList<FoundPassage>> SearchAsync(NpgsqlConnection conn, NpgsqlTransaction? tx, CorpusInfo corpus,
        IReadOnlyList<string> observed, string query, int limit, CancellationToken ct, IReadOnlyDictionary<string, string>? values = null) =>
        [.. (await conn.QueryAsync<SearchRow>(new CommandDefinition(SearchSql,
            new { version = corpus.Version, types = corpus.RetrievalPool, observed = observed.ToArray(), leaves = Leaves(values), query, limit },
            tx, cancellationToken: ct))).Select(r => new FoundPassage(r.ChunkId, r.ChunkHash, r.Text, r.MentionedFields))];

    public async Task<IReadOnlyList<WithheldMatch>> WithheldAsync(CorpusInfo corpus, IReadOnlyList<string> observed, string query, int limit,
        CancellationToken ct, IReadOnlyDictionary<string, string>? values = null)
    {
        await using var conn = await db.OpenConnectionAsync(ct);
        return await WithheldAsync(conn, null, corpus, observed, query, limit, ct, values);
    }

    public async Task<IReadOnlyList<WithheldMatch>> WithheldAsync(NpgsqlConnection conn, NpgsqlTransaction? tx, CorpusInfo corpus,
        IReadOnlyList<string> observed, string query, int limit, CancellationToken ct, IReadOnlyDictionary<string, string>? values = null)
    {
        var rows = await conn.QueryAsync<WithheldRow>(new CommandDefinition(WithheldSql,
            new { version = corpus.Version, types = corpus.RetrievalPool, observed = observed.ToArray(), leaves = Leaves(values), query, limit },
            tx, cancellationToken: ct));
        return [.. rows.Select(r => new WithheldMatch(r.ChunkId, r.MissingFields))];
    }

    // The precise values of each recorded field, as the value rules hold them: {"field": ["value", ...]}.
    internal static string Leaves(IReadOnlyDictionary<string, string>? values) =>
        JsonSerializer.Serialize((values ?? new Dictionary<string, string>())
            .Where(v => v.Value != GateFields.NotRecorded)
            .ToDictionary(v => v.Key, v => ClinicalValues.Leaves(v.Key, v.Value).Order(StringComparer.Ordinal).ToArray()));

    public async Task<bool> SaveTurnAsync(ChatSession session, int number, ChatTurnResult turn, DateTimeOffset now, CancellationToken ct)
    {
        await using var conn = await db.OpenConnectionAsync(ct);
        await using var tx = await conn.BeginTransactionAsync(ct);
        var saved = await SaveTurnAsync(conn, tx, session, number, turn, now, ct);
        if (saved) await tx.CommitAsync(ct);
        return saved;
    }

    public async Task<bool> SaveTurnAsync(NpgsqlConnection conn, NpgsqlTransaction tx, ChatSession session, int number, ChatTurnResult turn,
        DateTimeOffset now, CancellationToken ct)
    {
        var at = now.ToUniversalTime();
        var stored = await conn.ExecuteScalarAsync<int?>(new CommandDefinition(TurnSql, new
        {
            sessionId = session.SessionId, number, question = turn.Scrub.Text, removed = turn.Scrub.Removed.ToArray(), language = turn.Language,
            outcome = turn.Outcome, english = Json(turn.English, turn.Reply?.Kinds), shown = Json(turn.Shown, turn.Reply?.Kinds, turn.Reply?.PointNotices),
            shownLanguage = turn.ShownLanguage, message = turn.Message, notices = JsonSerializer.Serialize(turn.Notices), answeredBy = turn.AnsweredBy,
            problem = turn.Problem, promptHash = turn.PromptHash, createdAt = at,
            replyType = turn.Reply?.Type, reason = turn.Reply?.Reason, talk = turn.Reply?.Talk, shownTalk = turn.Reply?.ShownTalk,
            talkReplaced = turn.Reply?.Talk is null ? (bool?)null : turn.Reply.TalkReplaced,
            dropped = turn.Reply is { } reply ? Json([.. reply.Dropped.Select(d => d.Item)], [.. reply.Dropped.Select(d => d.Kind)]) : "[]",
        }, tx, cancellationToken: ct));
        if (stored is null) return false;

        await conn.ExecuteAsync(new CommandDefinition(EvidenceSql, turn.NewEvidence.Select(e => new
        {
            sessionId = session.SessionId, TagNumber = int.Parse(e.Tag[1..], CultureInfo.InvariantCulture),
            version = session.CorpusVersion, e.ChunkId, e.ChunkHash, turn = number,
        }), tx, cancellationToken: ct));
        await conn.ExecuteAsync(new CommandDefinition(AuditSql, ChatAudit.Rows(session, number, turn).Select(e => new
        {
            requestId = session.RequestId, at, e.EventType, e.Provider, e.RequestedModel, e.ReturnedModel, e.Attempt, e.Outcome,
            e.InputTokens, e.OutputTokens, e.LatencyMs, e.DetailsJson,
        }), tx, cancellationToken: ct));
        return true;
    }

    // {text, cite} as before chat v3; chat v3 adds each point's kind ("do", "avoid" ...) and, on shown points, its
    // depends-on notice (rag/0013). Kinds and notes run parallel to the items.
    private static string Json(IReadOnlyList<AnswerItem> items, IReadOnlyList<PointKind>? kinds = null, IReadOnlyList<string?>? notes = null) =>
        JsonSerializer.Serialize(items.Select((item, i) => kinds is null
            ? (object)new { text = item.Text, cite = item.Cite }
            : notes is null
                ? new { text = item.Text, cite = item.Cite, kind = KindName(kinds[i]) }
                : new { text = item.Text, cite = item.Cite, kind = KindName(kinds[i]), note = notes[i] }));

    public static string KindName(PointKind kind) => PointKinds.Prefix(kind).ToLowerInvariant();

    private static PointKind ParseKind(string name) =>
        PointKinds.All.Single(k => KindName(k) == name);

    private static List<ItemDto> Dtos(string json) => JsonSerializer.Deserialize<List<ItemDto>>(json)!;

    private static List<AnswerItem> Items(List<ItemDto> dtos) => [.. dtos.Select(i => new AnswerItem(i.Text, i.Cite))];

    private sealed record ItemDto([property: JsonPropertyName("text")] string Text,
        [property: JsonPropertyName("cite")] string[] Cite,
        [property: JsonPropertyName("kind")] string? Kind = null,
        [property: JsonPropertyName("note")] string? Note = null);

    // Dapper maps text[] to array properties, not to a record's list parameters.
    private sealed class AnswerRow
    {
        public Guid RequestId { get; init; }
        public string CorpusVersion { get; init; } = "";
        public Guid? SessionId { get; init; }
    }

    private sealed class SearchRow
    {
        public string ChunkId { get; init; } = "";
        public string ChunkHash { get; init; } = "";
        public string Text { get; init; } = "";
        public string[] MentionedFields { get; init; } = [];
    }

    private sealed class WithheldRow
    {
        public string ChunkId { get; init; } = "";
        public string[] MissingFields { get; init; } = [];
    }

    private sealed class SessionRow
    {
        public Guid SessionId { get; init; }
        public Guid RequestId { get; init; }
        public Guid CaseId { get; init; }
        public int Revision { get; init; }
        public string CorpusVersion { get; init; } = "";
        public string Findings { get; init; } = "";
        public string[] Observed { get; init; } = [];
        public string[] Withheld { get; init; } = [];
        public string ValuesJson { get; init; } = "{}";
    }

    private sealed class EvidenceRow
    {
        public string Tag { get; init; } = "";
        public string ChunkId { get; init; } = "";
        public string ChunkHash { get; init; } = "";
        public string PackHash { get; init; } = "";
        public string SubGuideline { get; init; } = "";
        public int PdfIndex { get; init; }
        public string? RecommendationId { get; init; }
        public bool IsBestPractice { get; init; }
        public string? GradeStrength { get; init; }
        public string? GradeCertainty { get; init; }
        public string Text { get; init; } = "";
        public string[] MentionedFields { get; init; } = [];
    }

    private sealed class TurnRow
    {
        public int Number { get; init; }
        public string Question { get; init; } = "";
        public string[] Removed { get; init; } = [];
        public string Language { get; init; } = "";
        public string Outcome { get; init; } = "";
        public string EnglishJson { get; init; } = "";
        public string ShownJson { get; init; } = "";
        public string ShownLanguage { get; init; } = "";
        public string? Message { get; init; }
        public string NoticesJson { get; init; } = "";
        public string? AnsweredBy { get; init; }
        public DateTimeOffset CreatedAt { get; init; }
        public string? ReplyType { get; init; }
        public string? Reason { get; init; }
        public string? Talk { get; init; }
        public string? ShownTalk { get; init; }
        public bool? TalkReplaced { get; init; }
    }
}
