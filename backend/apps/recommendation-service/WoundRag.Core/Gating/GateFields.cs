// The request contract's clinical field names (1.0 required, 1.1 optional) and the ones Req(d) may name; tests hold
// them to the contract and to the newest rag migration that defines the vocabulary.

namespace WoundRag.Core.Gating;

public static class GateFields
{
    public const string UlcerLocation = "ulcerLocation";
    public const string ProtectiveSensation = "protectiveSensation";
    public const string PedalPulses = "pedalPulses";
    public const string ProbeToBone = "probeToBone";
    public const string InfectionGrade = "infectionGrade";
    public const string WoundBedLabels = "woundBedLabels";
    public const string ToeDeformity = "toeDeformity";
    public const string PreviousPlantarUlcer = "previousPlantarUlcer";

    // Derived, never sent: observed only when the healing trajectory can be computed.
    public const string HealingTrajectory = "healingTrajectory";

    public const string NotRecorded = "not_recorded";

    public static readonly IReadOnlyList<string> RequestFields =
        [UlcerLocation, ProtectiveSensation, PedalPulses, ProbeToBone, InfectionGrade, WoundBedLabels];

    // Contract 1.1: an absent key means not_recorded.
    public static readonly IReadOnlyList<string> OptionalRequestFields = [ToeDeformity, PreviousPlantarUlcer];

    // What Req(d) may name, in the order refusals are listed. Wound bed labels are not here: the label set is not
    // agreed with Member 1, so they are accepted and never gate.
    public static readonly IReadOnlyList<string> Gateable =
        [UlcerLocation, ProtectiveSensation, PedalPulses, ProbeToBone, InfectionGrade, ToeDeformity, PreviousPlantarUlcer, HealingTrajectory];

    public static string DisplayName(string field) => field switch
    {
        UlcerLocation => "ulcer location",
        ProtectiveSensation => "protective sensation",
        PedalPulses => "pedal pulses",
        ProbeToBone => "probe-to-bone test",
        InfectionGrade => "infection grade",
        ToeDeformity => "toe deformity",
        PreviousPlantarUlcer => "previous plantar ulcer",
        HealingTrajectory => "healing trajectory",
        _ => throw new ArgumentOutOfRangeException(nameof(field), field, "not a field the gate uses"),
    };
}
