// Every verdict, the refusals by field, what to record next (most unlocking first), and what does not apply.

namespace WoundRag.Core.Gating;

public sealed record GateResult(IReadOnlyList<GateDecision> Decisions, IReadOnlyList<Refusal> Refusals, IReadOnlyList<NextBest> NextBest)
{
    public IReadOnlyList<string> Admissible => [.. Decisions.Where(d => d.Admissible).Select(d => d.ChunkId)];

    // Excluded because a recorded value is outside what they apply to; audited, never refused.
    public IReadOnlyList<string> NotApplicable => [.. Decisions.Where(d => d.NotApplicableFields.Count > 0).Select(d => d.ChunkId)];
}
