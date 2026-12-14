// The admissibility gate: a recommendation may be delivered only when every field it requires was observed,
// Admissible(d, x) <=> Req(d) ⊆ Obs(x), and each observed value lies within the values it applies to (author-
// confirmed). A value outside them makes it not applicable: excluded and audited, never refused. A value that is
// only partly inside (a coarse ulcer site) withholds it by name until a precise one is recorded. Every blocked one
// is named under every field that blocks it, uncapped. Branch enumeration (capped at three fields) is a separate
// path and is not built, so no cap can reach a refusal.

namespace WoundRag.Core.Gating;

public static class Gate
{
    public static GateResult Evaluate(IReadOnlyList<Candidate> candidates, IReadOnlySet<string> observed, string? trajectoryReason) =>
        Evaluate(candidates, observed, new Dictionary<string, string>(), trajectoryReason);

    public static GateResult Evaluate(IReadOnlyList<Candidate> candidates, IReadOnlySet<string> observed,
        IReadOnlyDictionary<string, string> values, string? trajectoryReason)
    {
        var decisions = candidates.Select(c => Decide(c, observed, values)).ToList();

        var refusals = new List<Refusal>();
        var nextBest = new List<NextBest>();
        foreach (var field in GateFields.Gateable)
        {
            var blocked = decisions.Where(d => d.MissingFields.Contains(field)).ToList();
            if (blocked.Count == 0) continue;
            refusals.Add(new Refusal(field, [.. blocked.Select(d => d.ChunkId)], Message(field, blocked.Count, observed.Contains(field), trajectoryReason)));
            nextBest.Add(new NextBest(field, blocked.Count(d => d.MissingFields.Count == 1)));
        }
        // Most useful first; OrderByDescending is stable, so ties keep the field order.
        return new GateResult(decisions, refusals, [.. nextBest.OrderByDescending(n => n.Unlocks)]);
    }

    private static GateDecision Decide(Candidate candidate, IReadOnlySet<string> observed, IReadOnlyDictionary<string, string> values)
    {
        // An unknown field is a data error: ignoring it would let the candidate through.
        foreach (var field in candidate.Required)
            if (!GateFields.Gateable.Contains(field))
                throw new ArgumentException($"{candidate.ChunkId} requires unknown field '{field}'", nameof(candidate));
        var allowed = candidate.Allowed ?? new Dictionary<string, IReadOnlyCollection<string>>();
        foreach (var field in allowed.Keys)
            if (!candidate.Required.Contains(field))
                throw new ArgumentException($"{candidate.ChunkId} has a value rule on '{field}', which it does not require", nameof(candidate));

        var missing = new List<string>();
        var notApplicable = new List<string>();
        foreach (var field in GateFields.Gateable.Where(candidate.Required.Contains))
        {
            if (!observed.Contains(field)) { missing.Add(field); continue; }
            if (!allowed.TryGetValue(field, out var fits)) continue;
            if (!values.TryGetValue(field, out var value))
                throw new ArgumentException($"{field} is observed but its value was not given", nameof(values));

            var recorded = ClinicalValues.Leaves(field, value);
            var applies = ClinicalValues.Expand(field, fits);
            if (recorded.All(applies.Contains)) continue;
            if (recorded.Any(applies.Contains)) missing.Add(field);
            else notApplicable.Add(field);
        }
        // Not applicable wins: recording another field would not make advice for another site fit.
        return notApplicable.Count > 0
            ? new GateDecision(candidate.ChunkId, false, [], notApplicable)
            : new GateDecision(candidate.ChunkId, missing.Count == 0, missing);
    }

    private static string Message(string field, int count, bool observed, string? trajectoryReason)
    {
        var what = count == 1 ? "1 recommendation withheld" : $"{count} recommendations withheld";
        if (observed) return $"{what}: a more precise {GateFields.DisplayName(field)} is needed.";
        return field == GateFields.HealingTrajectory
            ? $"{what}: healing trajectory not available ({trajectoryReason ?? "not computed"})."
            : $"{what}: {GateFields.DisplayName(field)} not recorded.";
    }
}
