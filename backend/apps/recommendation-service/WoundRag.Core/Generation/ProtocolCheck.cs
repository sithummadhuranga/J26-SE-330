// The protocol's support check (decision 94). After an answer passes the provenance check, the model that did not
// write it judges every statement against its cited passages, with the chat verifier's prompt and strict verdict
// reader, unchanged (AnswerVerification). It can only block: an unsupported statement, an unreadable verdict, or a
// checker that is down or refuses all serve extractive mode. There is no retry and no third model; either would make
// the result depend on which model happened to pass. A setting turns it off so results can be reported both ways.

using WoundRag.Core.Chat.Agent;
using WoundRag.Core.Chat.Checks;

namespace WoundRag.Core.Generation;

// What became of the check, as the audit records it.
public static class CheckOutcomes
{
    public const string Passed = "passed";
    public const string Blocked = "blocked";
    public const string Unavailable = "unavailable";
    public const string Rejected = "rejected";
}

// One check: the checker, its outcome, the reader's first problem ("statement 3: unsupported", "line 2: unreadable
// verdict") or the transport's detail, and the reply with its usage.
public sealed record CheckRecord(string Provider, string RequestedModel, string Outcome, string? Problem, GeneratorReply Reply)
{
    public bool Passed => Outcome == CheckOutcomes.Passed;
}

public sealed class ProtocolCheck
{
    public ProtocolCheck(IReadOnlyList<ITextGenerator> models, bool enabled)
    {
        // With no models nothing is ever generated, so there is nothing to check; one model alone cannot check itself.
        if (enabled && models.Count == 1) throw new ArgumentException("the support check needs a second model", nameof(models));
        Models = models;
        Enabled = enabled;
    }

    public IReadOnlyList<ITextGenerator> Models { get; }

    public bool Enabled { get; }

    // The model that did not write: if Gemini wrote because DeepSeek was down, DeepSeek checks, and if it is still
    // down the answer is extractive.
    public ITextGenerator CheckerFor(string writerProvider) =>
        Models.FirstOrDefault(m => m.Provider != writerProvider)
        ?? throw new InvalidOperationException($"no model other than {writerProvider} to check with");

    // A generated result with the check applied; anything else is returned as it came.
    public async Task<GenerationResult> ApplyAsync(GenerationResult generation, AnswerResult answer,
        IReadOnlyDictionary<string, string> passages, CancellationToken ct)
    {
        if (!Enabled || generation.Mode != GenerationModes.Generated) return generation;
        var check = await CheckAsync(CheckerFor(generation.Attempts[^1].Provider), Statements(answer), passages, ct);
        return check.Passed
            ? generation with { Check = check }
            // A refusal is a configuration fault someone must fix, as it is for a writer.
            : generation with { Mode = GenerationModes.Extractive, Text = null, Check = check, Alert = generation.Alert || check.Outcome == CheckOutcomes.Rejected };
    }

    // Every statement, in section order, as the checker numbers them.
    public static IReadOnlyList<AnswerItem> Statements(AnswerResult answer) =>
        [.. ResponseSections.All.SelectMany(s => answer.Sections.TryGetValue(s, out var items) ? items : [])];

    // A model that offers structured verdicts (Gemini, IVerdictModel) is asked for them, as the chat engine does; the
    // reply is read by the same reader either way.
    public static async Task<CheckRecord> CheckAsync(ITextGenerator checker, IReadOnlyList<AnswerItem> statements,
        IReadOnlyDictionary<string, string> passages, CancellationToken ct)
    {
        var prompt = AnswerVerification.SupportPrompt(statements, passages);
        var reply = checker is IVerdictModel structured
            ? From(await structured.VerdictsAsync(prompt, AnswerVerification.Supported, AnswerVerification.Unsupported, ct))
            : await checker.GenerateAsync(prompt, ct);
        CheckRecord Record(string outcome, string? problem) => new(checker.Provider, checker.Model, outcome, problem, reply);

        switch (reply.Status)
        {
            case ReplyStatus.Unavailable:
                return Record(CheckOutcomes.Unavailable, reply.Detail);
            case ReplyStatus.Rejected:
                return Record(CheckOutcomes.Rejected, reply.Detail);
            case ReplyStatus.Ok:
                var verdict = AnswerVerification.ReadSupport(reply.Text ?? "", statements.Count);
                return Record(verdict.Passed ? CheckOutcomes.Passed : CheckOutcomes.Blocked, verdict.Problem);
            default:
                throw new InvalidOperationException($"unknown reply status {reply.Status}");
        }
    }

    private static GeneratorReply From(ChatReply r) =>
        new(r.Status, r.Text, r.ReportedModel, r.InputTokens, r.OutputTokens, r.ReasoningTokens, r.LatencyMs, r.Detail, r.ReasoningReturned, r.CachedTokens);
}
