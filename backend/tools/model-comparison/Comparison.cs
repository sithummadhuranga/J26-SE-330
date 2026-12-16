// One setup on one case: the writer through the service's own GenerationChain (so outcomes are classified exactly
// as in production, with no fallback: each model is measured alone), then, if the answer passed the provenance
// check, the other family's support check (decision 94). The final mode is what a clinician would have been shown.

using ModelComparison.Clients;
using WoundRag.Core.Chat.Checks;
using WoundRag.Core.Generation;

namespace ModelComparison;

public sealed record Setup(string Name, ITextGenerator Writer, ITextGenerator Checker, string Thinking);

public sealed record RunRecord(
    string Setup, string Case, int Run, string PromptVersion, string PromptHash, int Delivered, string Findings,
    string Writer, string? ReportedModel, string Thinking, string Outcome, string? Detail, string? Problem,
    int LatencyMs, int InputTokens, int OutputTokens, int ReasoningTokens, int CacheHitTokens, decimal WriterCostUsd,
    IReadOnlyDictionary<string, int> StatementsPerSection,
    string Checker, string CheckerOutcome, string? CheckerProblem, int CheckerLatencyMs, decimal CheckerCostUsd,
    string FinalMode, IReadOnlyDictionary<string, IReadOnlyList<AnswerItem>> Answer, string? WriterText, string? CheckerText);

public static class CheckerOutcomes
{
    public const string NotRun = "not_run";
    public const string Passed = "passed";
    public const string Blocked = "blocked";
    public const string Unavailable = "unavailable";
    public const string Rejected = "rejected";
}

public sealed class Comparison(Ledger ledger)
{
    public async Task<RunRecord?> RunAsync(Setup setup, CasePrompt c, int run, string promptVersion, CancellationToken ct)
    {
        var prompt = c.Prompt(promptVersion);
        var estimate = Ledger.Estimate(setup.Writer.Model, prompt.System.Length + prompt.User.Length)
            + Ledger.Estimate(setup.Checker.Model, prompt.User.Length);
        if (!ledger.Allows(estimate)) return null;

        var tags = c.Tags;
        var generation = await new GenerationChain([setup.Writer]).RunAsync(prompt, text => AnswerReader.Read(text, ResponseSections.All, tags).Problem, ct);
        var attempt = generation.Attempts.Single();
        var reply = attempt.Reply;
        var cacheHit = setup.Writer is DeepSeekGenerator ds ? ds.LastCacheHitTokens : 0;
        var writerCost = Prices.Cost(setup.Writer.Model, reply.InputTokens, cacheHit, reply.OutputTokens, reply.ReasoningTokens);
        ledger.Add(writerCost);

        var answer = generation.Mode == GenerationModes.Generated
            ? AnswerReader.Read(generation.Text!, ResponseSections.All, tags).Sections
            : ResponseSections.All.ToDictionary(s => s, _ => (IReadOnlyList<AnswerItem>)[], StringComparer.Ordinal);

        var (checkerOutcome, checkerProblem, checkerLatency, checkerCost, checkerText) = (CheckerOutcomes.NotRun, (string?)null, 0, 0m, (string?)null);
        if (generation.Mode == GenerationModes.Generated)
            (checkerOutcome, checkerProblem, checkerLatency, checkerCost, checkerText) = await CheckAsync(setup.Checker, answer, c.TextByTag, ct);

        return new RunRecord(setup.Name, c.Case, run, promptVersion, prompt.Hash, c.Delivered.Count, c.Findings,
            setup.Writer.Model, reply.ReportedModel, setup.Thinking, attempt.Outcome, reply.Detail, attempt.ProvenanceProblem,
            reply.LatencyMs, reply.InputTokens, reply.OutputTokens, reply.ReasoningTokens, cacheHit, writerCost,
            answer.ToDictionary(kv => kv.Key, kv => kv.Value.Count, StringComparer.Ordinal),
            setup.Checker.Model, checkerOutcome, checkerProblem, checkerLatency, checkerCost,
            checkerOutcome == CheckerOutcomes.Passed ? GenerationModes.Generated : GenerationModes.Extractive, answer, reply.Text, checkerText);
    }

    // The chat's verifier prompt and strict verdict reader, unchanged: every statement in section order. A Gemini checker
    // answers in schema-enforced JSON, rewritten as verdict lines before the same reader sees them (GeminiVerdicts).
    private async Task<(string Outcome, string? Problem, int LatencyMs, decimal Cost, string? Text)> CheckAsync(ITextGenerator checker,
        IReadOnlyDictionary<string, IReadOnlyList<AnswerItem>> answer, IReadOnlyDictionary<string, string> passages, CancellationToken ct)
    {
        var statements = ResponseSections.All.SelectMany(s => answer[s]).ToList();
        var json = checker is GeminiGenerator { JsonVerdicts: true };
        var prompt = AnswerVerification.SupportPrompt(statements, passages);
        var reply = await checker.GenerateAsync(json ? GeminiVerdicts.SupportPrompt(prompt) : prompt, ct);
        var cacheHit = checker is DeepSeekGenerator ds ? ds.LastCacheHitTokens : 0;
        var cost = Prices.Cost(checker.Model, reply.InputTokens, cacheHit, reply.OutputTokens, reply.ReasoningTokens);
        ledger.Add(cost);
        if (reply.Status != ReplyStatus.Ok)
            return (reply.Status == ReplyStatus.Unavailable ? CheckerOutcomes.Unavailable : CheckerOutcomes.Rejected, reply.Detail, reply.LatencyMs, cost, null);
        var text = reply.Text ?? "";
        var verdict = AnswerVerification.ReadSupport(json ? GeminiVerdicts.ToLines(text) : text, statements.Count);
        return (verdict.Passed ? CheckerOutcomes.Passed : CheckerOutcomes.Blocked, verdict.Problem, reply.LatencyMs, cost, reply.Text);
    }
}
