// Obs(x): the fields that were actually assessed, and the only fields the gate may treat as known.

using WoundRag.Core.Cases;
using WoundRag.Core.Gating;

namespace RecommendationService.Tests.Core;

public class ObservationsTests
{
    [Fact]
    public void Every_recorded_field_and_a_computable_trajectory_are_observed() =>
        Assert.Equal(GateFields.Gateable.Order(StringComparer.Ordinal),
            Observations.From(ClinicalAssessmentTests.EveryGateFieldRecorded(), trajectoryComputable: true).Order(StringComparer.Ordinal));

    [Theory]
    [InlineData(GateFields.UlcerLocation)]
    [InlineData(GateFields.ProtectiveSensation)]
    [InlineData(GateFields.PedalPulses)]
    [InlineData(GateFields.ProbeToBone)]
    [InlineData(GateFields.InfectionGrade)]
    [InlineData(GateFields.ToeDeformity)]
    [InlineData(GateFields.PreviousPlantarUlcer)]
    public void A_not_recorded_field_is_not_observed(string field)
    {
        string V(string f, string value) => f == field ? GateFields.NotRecorded : value;
        var clinical = new ClinicalAssessment(V(GateFields.UlcerLocation, "non_plantar"), V(GateFields.ProtectiveSensation, "present"),
            V(GateFields.PedalPulses, "present"), V(GateFields.ProbeToBone, "absent"), V(GateFields.InfectionGrade, "uninfected"), null,
            toeDeformity: V(GateFields.ToeDeformity, "none"), previousPlantarUlcer: V(GateFields.PreviousPlantarUlcer, "no"));
        var observed = Observations.From(clinical, trajectoryComputable: true);
        Assert.DoesNotContain(field, observed);
        Assert.Equal(GateFields.Gateable.Count - 1, observed.Count);
    }

    [Fact]
    public void The_trajectory_is_observed_only_when_it_can_be_computed()
    {
        Assert.Contains(GateFields.HealingTrajectory, Observations.From(ClinicalAssessmentTests.NothingRecorded(), trajectoryComputable: true));
        Assert.Empty(Observations.From(ClinicalAssessmentTests.NothingRecorded(), trajectoryComputable: false));
    }

    [Fact]
    public void Values_hold_each_recorded_field_and_the_healing_state()
    {
        var values = Observations.Values(ClinicalAssessmentTests.AllRecorded(), new(true, null, 10, 5, Stalled: true));
        Assert.Equal("plantar_forefoot", values[GateFields.UlcerLocation]);
        Assert.Equal("absent", values[GateFields.ProtectiveSensation]);
        Assert.Equal("stalled", values[GateFields.HealingTrajectory]);
        Assert.Equal("not_stalled", Observations.Values(ClinicalAssessmentTests.AllRecorded(), new(true, null, 60, 5, Stalled: false))[GateFields.HealingTrajectory]);
    }

    [Fact]
    public void Values_leave_out_what_was_not_recorded_or_cannot_be_computed()
    {
        var values = Observations.Values(ClinicalAssessmentTests.NothingRecorded(), new(false, "no earlier measurement", null, null, false));
        Assert.Empty(values);
    }

    [Fact]
    public void Wound_bed_labels_never_enter_the_observed_set() =>
        Assert.DoesNotContain(GateFields.WoundBedLabels, Observations.From(ClinicalAssessmentTests.AllRecorded(), trajectoryComputable: false));
}
