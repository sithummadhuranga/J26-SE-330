// The site hierarchy the value-aware gate reads: a coarse site stands for every precise site under it, so a
// recommendation for one part of the forefoot is never assumed to fit "plantar forefoot".

using WoundRag.Core.Gating;

namespace RecommendationService.Tests.Core;

public class ClinicalValuesTests
{
    [Fact]
    public void A_precise_site_stands_for_itself() =>
        Assert.Equal(["plantar_hallux"], ClinicalValues.Leaves(GateFields.UlcerLocation, "plantar_hallux"));

    [Fact]
    public void Plantar_forefoot_covers_its_five_precise_sites() =>
        Assert.Equal(["plantar_first_metatarsal_head", "plantar_forefoot_other", "plantar_hallux", "plantar_lesser_metatarsal_heads", "plantar_lesser_toes"],
            ClinicalValues.Leaves(GateFields.UlcerLocation, "plantar_forefoot").Order(StringComparer.Ordinal));

    [Fact]
    public void Non_plantar_covers_the_toe_tips_and_the_other_surfaces() =>
        Assert.Equal(["apex_hallux", "apex_lesser_toes", "dorsal", "interdigital", "lateral", "medial"],
            ClinicalValues.Leaves(GateFields.UlcerLocation, "non_plantar").Order(StringComparer.Ordinal));

    [Fact]
    public void Every_precise_site_belongs_to_exactly_one_contract_1_0_site()
    {
        string[] coarse = ["plantar_forefoot", "plantar_midfoot", "plantar_hindfoot", "non_plantar"];
        var covered = coarse.SelectMany(c => ClinicalValues.Leaves(GateFields.UlcerLocation, c)).ToList();
        Assert.Equal(covered.Count, covered.Distinct().Count());
        Assert.Equal(ClinicalValues.SiteLeaves.Order(StringComparer.Ordinal), covered.Order(StringComparer.Ordinal));
    }

    [Fact]
    public void Other_fields_stand_for_their_own_value() =>
        Assert.Equal(["absent"], ClinicalValues.Leaves(GateFields.ProtectiveSensation, "absent"));

    [Fact]
    public void A_site_word_the_hierarchy_does_not_know_is_an_error_not_a_guess() =>
        Assert.Throws<ArgumentException>(() => ClinicalValues.Leaves(GateFields.UlcerLocation, "left_foot"));

    [Fact]
    public void Not_recorded_has_no_leaves_to_compare() =>
        Assert.Throws<ArgumentException>(() => ClinicalValues.Leaves(GateFields.UlcerLocation, GateFields.NotRecorded));

    [Fact]
    public void The_trajectory_values_are_the_observations_words() =>
        Assert.Equal([Observations.Stalled, Observations.NotStalled], ClinicalValues.KnownValues(GateFields.HealingTrajectory));

    [Fact]
    public void Site_words_known_are_the_precise_sites_and_the_two_groups() =>
        Assert.Equal(ClinicalValues.SiteLeaves.Concat(["plantar_forefoot", "non_plantar"]).Order(StringComparer.Ordinal),
            ClinicalValues.KnownValues(GateFields.UlcerLocation).Order(StringComparer.Ordinal));

    [Fact]
    public void Allowed_groups_expand_to_their_precise_sites()
    {
        var allowed = ClinicalValues.Expand(GateFields.UlcerLocation, ["plantar_forefoot", "plantar_midfoot"]);
        Assert.Contains("plantar_hallux", allowed);
        Assert.Contains("plantar_midfoot", allowed);
        Assert.DoesNotContain("plantar_hindfoot", allowed);
    }
}
