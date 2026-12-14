// The values the value-aware gate compares. Ulcer sites form a hierarchy: a coarse site (contract 1.0's words)
// stands for every precise site under it. Other fields stand for their own value. Not recorded has no value.

namespace WoundRag.Core.Gating;

public static class ClinicalValues
{
    // The precise sites, matched to the IWGDF 2023 offloading clauses (plantar vs apex, hallux vs digits 2-5,
    // first vs lesser metatarsal heads, rearfoot).
    public static readonly IReadOnlyList<string> SiteLeaves =
    [
        "plantar_hallux", "plantar_lesser_toes", "plantar_first_metatarsal_head", "plantar_lesser_metatarsal_heads",
        "plantar_forefoot_other", "plantar_midfoot", "plantar_hindfoot",
        "apex_hallux", "apex_lesser_toes", "dorsal", "medial", "lateral", "interdigital",
    ];

    private static readonly Dictionary<string, string[]> SiteGroups = new(StringComparer.Ordinal)
    {
        ["plantar_forefoot"] = ["plantar_hallux", "plantar_lesser_toes", "plantar_first_metatarsal_head", "plantar_lesser_metatarsal_heads", "plantar_forefoot_other"],
        ["non_plantar"] = ["apex_hallux", "apex_lesser_toes", "dorsal", "medial", "lateral", "interdigital"],
    };

    // The words a recorded value may take, not_recorded aside (sites: precise ones and the two groups).
    public static IReadOnlyList<string> KnownValues(string field) => field switch
    {
        GateFields.UlcerLocation => [.. SiteLeaves, .. SiteGroups.Keys],
        GateFields.ProtectiveSensation or GateFields.PedalPulses or GateFields.ProbeToBone => ["present", "absent"],
        GateFields.InfectionGrade => ["uninfected", "mild", "moderate", "severe"],
        GateFields.ToeDeformity => ["flexible", "rigid", "none"],
        GateFields.PreviousPlantarUlcer => ["yes", "no"],
        GateFields.HealingTrajectory => [Observations.Stalled, Observations.NotStalled],
        _ => throw new ArgumentOutOfRangeException(nameof(field), field, "not a field the gate uses"),
    };

    public static IReadOnlyCollection<string> Leaves(string field, string value)
    {
        if (value == GateFields.NotRecorded) throw new ArgumentException($"{field} is not recorded, so it has no value to compare", nameof(value));
        if (field != GateFields.UlcerLocation) return [value];
        if (SiteGroups.TryGetValue(value, out var group)) return group;
        return SiteLeaves.Contains(value) ? [value] : throw new ArgumentException($"'{value}' is not an ulcer site the gate knows", nameof(value));
    }

    public static IReadOnlySet<string> Expand(string field, IEnumerable<string> allowed) =>
        allowed.SelectMany(v => Leaves(field, v)).ToHashSet(StringComparer.Ordinal);
}
