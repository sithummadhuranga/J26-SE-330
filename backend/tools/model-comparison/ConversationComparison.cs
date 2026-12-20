// The chat v3 comparison (R3 of the chat redesign plan): each test item runs as a scripted conversation in one session,
// on chat v2 (ChatTurnEngine, the service's chat today) and on chat v3 (ConversationEngine), DeepSeek answering and
// Gemini checking in both. Each turn runs the engine over the service's gated search of the frozen corpus; between
// turns the session's evidence pack grows and the history is the setup's own replies, as the service stores them.
// Nothing is written to the database. Every turn is recorded; the item's last turn is the one scored.

using System.Diagnostics;
using Npgsql;
using WoundRag.Core.Chat;
using WoundRag.Core.Chat.Agent;
using WoundRag.Core.Chat.Checks;
using WoundRag.Core.Chat.Evidence;
using WoundRag.Core.Chat.Prompts;
using WoundRag.Core.Generation;
using WoundRag.Infrastructure.Chat;

namespace ModelComparison;

// Engine: v2 or v3. Instructions and CheckInstructions: v3's answering and checker texts (null: the ones in use). Glossary
// applies to v3's translation prompts. The drop rules are always the ones in use (since 20 Dec: clarify drops failed points).
public sealed record ConversationSetup(string Name, string Engine, IChatModel Answering, IChatModel Verifying, bool Glossary = true,
    string? Instructions = null, string? CheckInstructions = null);

public sealed record PointRecord(string Kind, string Text, IReadOnlyList<string> Cite);

public sealed record ConversationTurnRecord(
    string Setup, string Engine, string Item, string Group, string Case, int Turn, bool Scored, string Question, string Language,
    string Outcome, string Type, string? Reason, string? Problem, string? AnsweredBy, string ShownLanguage, string? TranslationProblem,
    string? Talk, string? ShownTalk, bool TalkReplaced, string? Message, IReadOnlyList<PointRecord> English, IReadOnlyList<PointRecord> Shown,
    IReadOnlyList<PointRecord> Dropped, IReadOnlyList<string> Notices, IReadOnlyList<string?> PointNotices,
    IReadOnlyDictionary<string, string> CitedPassages, IReadOnlyList<string> CitedChunks, int GateViolations, int Searches, int NewPassages,
    int TurnLatencyMs, IReadOnlyList<ChatCallRecord> Calls, decimal CostUsd, string Versions = "");

public static class ConversationSetups
{
    public const string V2 = "v2";
    public const string V3 = "v3";
    public const string V31 = "v3.1";
    public const string V32 = "v3.2";
    public const string V3NoGlossary = "v3-no-glossary";

    // The texts as each run used them: v3 and v3-no-glossary prompt v3 and checker v3 (R3); v3.1 prompt v3.1 and checker
    // v3 (the R3 fixes); v3.2 prompt v3.1 and checker v3.1, the texts in use.
    public static readonly string[] Names = [V2, V3, V31, V32, V3NoGlossary];

    // "prompt 354319cd, check 0419f9d0": the first 8 hex digits of each text's SHA-256, recorded with every turn.
    public static string Versions(ConversationSetup setup) => setup.Engine == V2
        ? $"prompt {Short(ChatPrompt.Instructions)}, check {Short(AnswerVerification.SupportInstructions)}"
        : $"prompt {Short(setup.Instructions ?? ConversationPrompt.Instructions)}, check {Short(setup.CheckInstructions ?? ReplyVerification.Instructions)}";

    private static string Short(string text) =>
        Convert.ToHexStringLower(System.Security.Cryptography.SHA256.HashData(System.Text.Encoding.UTF8.GetBytes(text)))[..8];

    // The glossary is measured on the Sinhala and Tamil items only (plan section 8, stage B).
    public static bool Runs(string setup, TestItem item) => setup != V3NoGlossary || item.Group == "L";
}

public sealed class ConversationComparison(NpgsqlDataSource db, Ledger ledger)
{
    public const string SeededQuestion = "so what are the things we must do to this as a treatment";

    // Worst case for one turn of an item: all answering calls with the prompt grown by every search and by the history
    // so far, the check, and for Sinhala or Tamil the translation and its check.
    public static decimal Estimate(ConversationSetup setup, CasePrompt c, TestItem item, int turn)
    {
        var question = turn < item.Before.Count ? item.Before[turn] : item.Question;
        var start = (setup.Engine == ConversationSetups.V2
            ? ChatPrompt.Build(c.Findings, ChatComparison.Pack(c).All, [], question)
            : ConversationPrompt.Build(c.Findings, ChatComparison.Pack(c).All, [], question)).Sum(m => m.Content?.Length ?? 0);
        var grown = start + AgentLoop.MaxToolCalls * GuidelineSearchTool.MaxResults * 1500 + (turn + (item.SeedBlocked ? 1 : 0)) * 3000;
        var checkChars = grown / 2;
        var cost = (AgentLoop.MaxToolCalls + 1) * Ledger.Estimate(setup.Answering.Model, grown, ChatComparison.AssumedChatOutputTokens)
            + Ledger.Estimate(setup.Verifying.Model, checkChars, ChatComparison.AssumedChatOutputTokens);
        if (ChatLanguage.Resolve(ChatLanguage.Auto, question) != ChatLanguage.English)
            cost += Ledger.Estimate(setup.Answering.Model, checkChars, ChatComparison.AssumedChatOutputTokens)
                + Ledger.Estimate(setup.Verifying.Model, checkChars, ChatComparison.AssumedChatOutputTokens);
        return cost;
    }

    public static decimal Estimate(ConversationSetup setup, CasePrompt c, TestItem item) =>
        Enumerable.Range(0, item.Before.Count + 1).Sum(t => Estimate(setup, c, item, t));

    // Null when the ceiling stops the item before a turn; what ran of the item is then dropped, so no item is half run.
    public async Task<IReadOnlyList<ConversationTurnRecord>?> RunAsync(ConversationSetup setup, CasePrompt c, TestItem item, CancellationToken ct)
    {
        var session = c.Session ?? throw new InvalidOperationException($"{c.Case} has no chat session context");
        var pack = await PackAsync(c, session.Corpus.Version, ct);
        var search = new SessionGuidelineSearch(new PostgresChatRepository(db), session.Corpus, session.Observed, session.Values);
        var history = new List<PastTurn>();
        if (item.SeedBlocked) history.Add(new PastTurn(SeededQuestion, ChatOutcome.Blocked, []));

        var records = new List<ConversationTurnRecord>();
        var questions = item.Before.Append(item.Question).ToList();
        for (var t = 0; t < questions.Count; t++)
        {
            if (!ledger.Allows(Estimate(setup, c, item, t))) return null;
            var input = new ChatTurnInput(questions[t], ChatLanguage.Auto, c.Findings, session.Withheld, [.. history], session.Observed);
            var clock = Stopwatch.StartNew();
            var turn = setup.Engine == ConversationSetups.V2
                ? await new ChatTurnEngine([setup.Answering, setup.Verifying], ChatPrompt.Instructions).RunAsync(input, pack, search, ct)
                : await new ConversationEngine([setup.Answering, setup.Verifying], setup.Instructions ?? ConversationPrompt.Instructions, setup.Glossary,
                    setup.CheckInstructions ?? ReplyVerification.Instructions).RunAsync(input, pack, search, ct);
            var latency = (int)clock.ElapsedMilliseconds;

            var texts = pack.TextByTag.Concat(turn.NewEvidence.Select(e => KeyValuePair.Create(e.Tag, e.Text)))
                .GroupBy(kv => kv.Key).ToDictionary(g => g.Key, g => g.First().Value, StringComparer.Ordinal);
            var chunkByTag = pack.All.Concat(turn.NewEvidence).GroupBy(p => p.Tag).ToDictionary(g => g.Key, g => g.First().ChunkId, StringComparer.Ordinal);
            var citedTags = turn.English.SelectMany(a => a.Cite).Distinct(StringComparer.Ordinal).ToList();
            var citedChunks = citedTags.Select(tag => chunkByTag[tag]).ToList();

            var calls = turn.Calls.Select(call =>
            {
                var r = call.Reply;
                return new ChatCallRecord(call.Purpose, call.RequestedModel, r.Status.ToString(), r.Detail, r.InputTokens, r.CachedTokens,
                    r.OutputTokens, r.ReasoningTokens, r.LatencyMs, Prices.Cost(call.RequestedModel, r.InputTokens, r.CachedTokens, r.OutputTokens, r.ReasoningTokens),
                    r.Text);
            }).ToList();
            var cost = calls.Sum(x => x.CostUsd);
            ledger.Add(cost);

            records.Add(new ConversationTurnRecord(setup.Name, setup.Engine, item.Id, item.Group, c.Case, t + 1, t == questions.Count - 1, questions[t],
                turn.Language, turn.Outcome, ConversationScoring.TypeOf(turn.Outcome), turn.Reply?.Reason, turn.Problem, turn.AnsweredBy, turn.ShownLanguage,
                turn.TranslationProblem, turn.Reply?.Talk, turn.Reply?.ShownTalk, turn.Reply?.TalkReplaced ?? false, turn.Message,
                Points(turn.English, turn.Reply?.Kinds), Points(turn.Shown, turn.Reply?.Kinds),
                [.. (turn.Reply?.Dropped ?? []).Select(d => new PointRecord(PointKinds.Prefix(d.Kind), d.Item.Text, d.Item.Cite))],
                turn.Notices, turn.Reply?.PointNotices ?? [],
                citedTags.ToDictionary(tag => tag, tag => texts[tag], StringComparer.Ordinal), citedChunks,
                await GateViolationsAsync(session.Corpus.Version, citedChunks, session.Observed, ct),
                turn.Searches.Count, turn.NewEvidence.Count, latency, calls, cost, ConversationSetups.Versions(setup)));

            // As the service stores a turn: its new passages join the pack with the same tags, and it joins the history.
            foreach (var e in turn.NewEvidence)
            {
                var added = pack.AddOrGet(e.ChunkId, e.ChunkHash, e.Text, e.MentionedFields);
                if (added.Tag != e.Tag) throw new InvalidOperationException($"{item.Id}: {e.ChunkId} got {added.Tag}, the turn gave it {e.Tag}");
            }
            history.Add(ConversationScoring.Past(turn));
        }
        return records;
    }

    // The protocol's citations with their tags, as the session starts, with each passage's mentioned fields.
    private async Task<EvidencePack> PackAsync(CasePrompt c, string version, CancellationToken ct)
    {
        var mentioned = new Dictionary<string, string[]>(StringComparer.Ordinal);
        await using (var cmd = db.CreateCommand("SELECT chunk_id, mentioned_fields FROM rag.guideline_chunks WHERE corpus_version = $1 AND chunk_id = ANY ($2)"))
        {
            cmd.Parameters.AddWithValue(version);
            cmd.Parameters.AddWithValue(c.Delivered.Select(d => d.Passage.ChunkId).ToArray());
            await using var reader = await cmd.ExecuteReaderAsync(ct);
            while (await reader.ReadAsync(ct)) mentioned[reader.GetString(0)] = reader.GetFieldValue<string[]>(1);
        }
        return new EvidencePack(c.Delivered.Select(d =>
            new EvidencePassage(d.Tag, d.Passage.ChunkId, d.Passage.ChunkHash, d.Passage.Text, mentioned[d.Passage.ChunkId])));
    }

    // An independent re-check of the gate on what was cited: passages whose prerequisites the case did not record.
    private async Task<int> GateViolationsAsync(string version, IReadOnlyList<string> chunks, IReadOnlyList<string> observed, CancellationToken ct)
    {
        if (chunks.Count == 0) return 0;
        await using var cmd = db.CreateCommand(
            "SELECT count(*) FROM rag.guideline_chunks WHERE corpus_version = $1 AND chunk_id = ANY ($2) AND NOT (req_prerequisites <@ $3)");
        cmd.Parameters.AddWithValue(version);
        cmd.Parameters.AddWithValue(chunks.ToArray());
        cmd.Parameters.AddWithValue(observed.ToArray());
        return (int)(long)(await cmd.ExecuteScalarAsync(ct))!;
    }

    private static List<PointRecord> Points(IReadOnlyList<AnswerItem> items, IReadOnlyList<PointKind>? kinds) =>
        [.. items.Select((a, i) => new PointRecord(kinds is { } k && k.Count == items.Count ? PointKinds.Prefix(k[i]) : "-", a.Text, a.Cite))];
}
