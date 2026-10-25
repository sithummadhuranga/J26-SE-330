// Obs(x): the fields actually assessed; not_recorded fields and an uncomputable trajectory are outside it.
// Values gives the recorded value of each, for the value-aware gate; the trajectory's is stalled or not_stalled.

using WoundRag.Core.Cases;
using WoundRag.Core.Healing;

namespace WoundRag.Core.Gating;

public static class Observations
{
    public const string Stalled = "stalled";
    public const string NotStalled = "not_stalled";

    public static IReadOnlySet<string> From(ClinicalAssessment clinical, bool trajectoryComputable)
    {
        var observed = GateFields.Gateable
            .Where(f => f != GateFields.HealingTrajectory && clinical.IsRecorded(f))
            .ToHashSet(StringComparer.Ordinal);
        if (trajectoryComputable) observed.Add(GateFields.HealingTrajectory);
        return observed;
    }

    public static IReadOnlyDictionary<string, string> Values(ClinicalAssessment clinical, TrajectoryResult trajectory)
    {
        var values = GateFields.Gateable
            .Where(f => f != GateFields.HealingTrajectory && clinical.IsRecorded(f))
            .ToDictionary(f => f, clinical.ValueOf, StringComparer.Ordinal);
        if (trajectory.Computable) values[GateFields.HealingTrajectory] = trajectory.Stalled ? Stalled : NotStalled;
        return values;
    }
}
