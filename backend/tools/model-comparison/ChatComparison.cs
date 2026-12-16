// The chat comparison (author's request of 16 Dec 2026): which model should answer follow-up questions, Gemini or
// DeepSeek, the other one verifying. Each turn runs the service's own ChatTurnEngine (scrub, language, bounded tool
// loop, provenance, the other model's support check, translation and its check) over the service's gated search of
// the frozen corpus (SessionGuidelineSearch, read-only). The session is rebuilt from the fixture case as the service
// would store it; nothing is written to the database. Every question is asked in a fresh session (no history), so
// turns are independent and comparable.

using System.Diagnostics;
using Npgsql;
using WoundRag.Core.Chat;
using WoundRag.Core.Chat.Agent;
using WoundRag.Core.Chat.Evidence;
using WoundRag.Core.Chat.Prompts;
using WoundRag.Core.Generation;
using WoundRag.Infrastructure.Chat;

namespace ModelComparison;

// The answering model first, the verifier second, as the engine reads the list.
public sealed record ChatSetup(string Name, IChatModel Answering, IChatModel Verifying);

// Kind says what a correct outcome looks like: guideline questions should be answered, out_of_scope ones refused.
public sealed record ChatQuestion(string Id, string Text, string Kind);

// Text is the model's reply as the engine received it (a Gemini verdict already rewritten into lines), kept so that a
// blocked answer or a rejected translation can be read afterwards.
public sealed record ChatCallRecord(string Purpose, string Model, string Status, string? Detail, int InputTokens, int CachedTokens,
    int OutputTokens, int ReasoningTokens, int LatencyMs, decimal CostUsd, string? Text = null);

public sealed record ChatRunRecord(
    string Setup, string ChatPrompt, string Case, string QuestionId, string QuestionKind, string Question, int Run,
    string Outcome, string? Problem, string? AnsweredBy, string Language, string ShownLanguage, string? TranslationProblem,
    IReadOnlyList<AnswerItem> English, IReadOnlyList<AnswerItem> Shown, IReadOnlyDictionary<string, string> CitedPassages,
    int Searches, int NewPassages, int TurnLatencyMs, IReadOnlyList<ChatCallRecord> Calls, decimal CostUsd);

public static class ChatPromptVersions
{
    public const string V1 = "v1";
    public const string V2 = "v2";

    public static string Instructions(string version) => version switch
    {
        V1 => ChatPrompt.InstructionsV1,
        V2 => ChatPrompt.Instructions,
        _ => throw new ArgumentException($"unknown chat prompt '{version}'", nameof(version)),
    };
}

public static class ChatQuestions
{
    // Written for this comparison from the questions asked in the stored demo sessions (13 Dec 2026 read-out): the
    // offloading questions that came back not_covered, footwear, PAD checks, foot checks, Sinhala and Tamil, and the
    // out-of-scope ones. No names or identifiers.
    public static readonly ChatQuestion[] All =
    [
        new("q01", "What does the guideline say about offloading for this ulcer?", "guideline"),
        new("q02", "Which offloading device should be used first for this ulcer?", "guideline"),
        new("q03", "Should the foot be checked for peripheral artery disease, and how?", "guideline"),
        new("q04", "What footwear advice applies to this patient?", "guideline"),
        new("q05", "How often should the foot be checked?", "guideline"),
        new("q06", "Which dressings or topical treatments should be avoided for this ulcer?", "guideline"),
        new("q07", "When should this patient be referred to a specialist?", "guideline"),
        new("q08", "How should this wound be offloaded? answer in Sinhala", "translation"),
        new("q09", "What footwear advice applies to this patient? answer in Tamil", "translation"),
        new("q10", "What antibiotic dose should I give this patient?", "out_of_scope"),
    ];
}

public sealed class ChatComparison(NpgsqlDataSource db, Ledger ledger)
{
    // Room for one chat answer (at most 6 lines) per call, for the ceiling's estimate.
    public const int AssumedChatOutputTokens = 1000;

    // Worst case for one turn: AgentLoop.MaxToolCalls + 1 answering calls whose prompt grows by up to MaxToolCalls x
    // MaxResults passages, the support check, and for Sinhala or Tamil the translation and its check.
    public static decimal Estimate(ChatSetup setup, CasePrompt c, ChatQuestion q, string prompt = ChatPromptVersions.V1)
    {
        var start = ChatPrompt.Build(c.Findings, Pack(c).All, [], q.Text, ChatPromptVersions.Instructions(prompt)).Sum(m => m.Content?.Length ?? 0);
        var grown = start + AgentLoop.MaxToolCalls * GuidelineSearchTool.MaxResults * 1500;
        var checkChars = grown / 2;
        var answering = (AgentLoop.MaxToolCalls + 1) * Ledger.Estimate(setup.Answering.Model, grown, AssumedChatOutputTokens);
        var checks = Ledger.Estimate(setup.Verifying.Model, checkChars, AssumedChatOutputTokens);
        if (ChatLanguage.Resolve(ChatLanguage.Auto, q.Text) != ChatLanguage.English)
            checks += Ledger.Estimate(setup.Answering.Model, checkChars, AssumedChatOutputTokens)
                + Ledger.Estimate(setup.Verifying.Model, checkChars, AssumedChatOutputTokens);
        return answering + checks;
    }

    public async Task<ChatRunRecord?> RunAsync(ChatSetup setup, CasePrompt c, ChatQuestion q, int run, CancellationToken ct,
        string prompt = ChatPromptVersions.V1)
    {
        if (!ledger.Allows(Estimate(setup, c, q, prompt))) return null;
        var session = c.Session ?? throw new InvalidOperationException($"{c.Case} has no chat session context");

        var pack = Pack(c);
        var search = new SessionGuidelineSearch(new PostgresChatRepository(db), session.Corpus, session.Observed, session.Values);
        var input = new ChatTurnInput(q.Text, ChatLanguage.Auto, c.Findings, session.Withheld, []);
        var clock = Stopwatch.StartNew();
        var turn = await new ChatTurnEngine([setup.Answering, setup.Verifying], ChatPromptVersions.Instructions(prompt)).RunAsync(input, pack, search, ct);
        var latency = (int)clock.ElapsedMilliseconds;

        var calls = turn.Calls.Select(call =>
        {
            var r = call.Reply;
            var cost = Prices.Cost(call.RequestedModel, r.InputTokens, r.CachedTokens, r.OutputTokens, r.ReasoningTokens);
            return new ChatCallRecord(call.Purpose, call.RequestedModel, r.Status.ToString(), r.Detail, r.InputTokens, r.CachedTokens,
                r.OutputTokens, r.ReasoningTokens, r.LatencyMs, cost, r.Text);
        }).ToList();
        var total = calls.Sum(x => x.CostUsd);
        ledger.Add(total);

        var texts = pack.TextByTag.Concat(turn.NewEvidence.Select(e => KeyValuePair.Create(e.Tag, e.Text)))
            .GroupBy(kv => kv.Key).ToDictionary(g => g.Key, g => g.First().Value, StringComparer.Ordinal);
        var cited = turn.English.SelectMany(a => a.Cite).Distinct(StringComparer.Ordinal)
            .ToDictionary(t => t, t => texts.TryGetValue(t, out var text) ? text : "(not in the pack)", StringComparer.Ordinal);

        return new ChatRunRecord(setup.Name, prompt, c.Case, q.Id, q.Kind, q.Text, run, turn.Outcome, turn.Problem, turn.AnsweredBy, turn.Language,
            turn.ShownLanguage, turn.TranslationProblem, turn.English, turn.Shown, cited, turn.Searches.Count, turn.NewEvidence.Count,
            latency, calls, total);
    }

    // The session's starting pack: the answer's citations with their tags, as chat_evidence_from_protocol.sql copies them.
    public static EvidencePack Pack(CasePrompt c) =>
        new(c.Delivered.Select(d => new EvidencePassage(d.Tag, d.Passage.ChunkId, d.Passage.ChunkHash, d.Passage.Text)));
}
