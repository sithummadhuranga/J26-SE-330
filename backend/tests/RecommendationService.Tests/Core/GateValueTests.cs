// The value-aware gate: a recommendation may also name the values it applies to (author-confirmed). A recorded
// value outside them makes it not applicable (excluded, audited, never refused); a value that covers both
// (a coarse site) withholds it by name until a precise one is recorded. All candidates are synthetic.

using WoundRag.Core.Gating;

namespace RecommendationService.Tests.Core;

public class GateValueTests
{
    private static readonly string Site = GateFields.UlcerLocation;
    private static readonly string Sensation = GateFields.ProtectiveSensation;

    private static Candidate C(string id, Dictionary<string, string[]> allowed) =>
        new(id, [.. allowed.Keys], allowed.ToDictionary(kv => kv.Key, kv => (IReadOnlyCollection<string>)kv.Value));

    private static readonly Candidate Hallux = C("HALLUX", new() { [Site] = ["plantar_hallux", "apex_hallux"] });
    private static readonly Candidate Heel = C("HEEL", new() { [Site] = ["plantar_hindfoot"] });
    private static readonly Candidate ForefootNeuropathic = C("FF-NEURO", new() { [Site] = ["plantar_forefoot", "plantar_midfoot"], [Sensation] = ["absent"] });

    private static GateResult Run(Dictionary<string, string> values, params Candidate[] candidates) =>
        Gate.Evaluate(candidates, values.Keys.ToHashSet(), values, null);

    [Fact]
    public void A_matching_precise_site_is_admissible()
    {
        var result = Run(new() { [Site] = "plantar_hallux" }, Hallux);
        Assert.Equal(["HALLUX"], result.Admissible);
        Assert.Empty(result.Refusals);
        Assert.Empty(result.NotApplicable);
    }

    [Fact]
    public void A_site_the_recommendation_is_not_for_makes_it_not_applicable_and_never_a_refusal()
    {
        var result = Run(new() { [Site] = "plantar_hindfoot" }, Hallux, Heel);
        Assert.Equal(["HEEL"], result.Admissible);
        Assert.Equal(["HALLUX"], result.NotApplicable);
        Assert.Empty(result.Refusals);
        var excluded = result.Decisions.Single(d => d.ChunkId == "HALLUX");
        Assert.False(excluded.Admissible);
        Assert.Empty(excluded.MissingFields);
        Assert.Equal([Site], excluded.NotApplicableFields);
    }

    [Fact]
    public void A_coarse_site_withholds_a_recommendation_for_part_of_it_by_name()
    {
        var result = Run(new() { [Site] = "plantar_forefoot" }, Hallux, Heel);
        Assert.Equal(["HEEL"], result.NotApplicable);
        var refusal = Assert.Single(result.Refusals);
        Assert.Equal(Site, refusal.MissingField);
        Assert.Equal(["HALLUX"], refusal.ChunkIds);
        Assert.Equal("1 recommendation withheld: a more precise ulcer location is needed.", refusal.Message);
    }

    [Fact]
    public void A_coarse_site_inside_the_allowed_set_is_admissible()
    {
        var result = Run(new() { [Site] = "plantar_forefoot", [Sensation] = "absent" }, ForefootNeuropathic);
        Assert.Equal(["FF-NEURO"], result.Admissible);
    }

    [Fact]
    public void Every_field_must_match_one_mismatch_excludes()
    {
        var result = Run(new() { [Site] = "plantar_midfoot", [Sensation] = "present" }, ForefootNeuropathic);
        Assert.Equal(["FF-NEURO"], result.NotApplicable);
        Assert.Equal([Sensation], result.Decisions.Single().NotApplicableFields);
    }

    [Fact]
    public void Not_applicable_wins_over_an_unrecorded_field()
    {
        // Not applicable wins: telling the nurse to record sensation would not unlock advice for another site.
        var result = Gate.Evaluate([ForefootNeuropathic], new HashSet<string> { Site }, new Dictionary<string, string> { [Site] = "plantar_hindfoot" }, null);
        Assert.Equal(["FF-NEURO"], result.NotApplicable);
        Assert.Empty(result.Refusals);
    }

    [Fact]
    public void An_unrecorded_field_withholds_a_recommendation_that_would_otherwise_fit()
    {
        var result = Gate.Evaluate([ForefootNeuropathic], new HashSet<string> { Site }, new Dictionary<string, string> { [Site] = "plantar_hallux" }, null);
        var refusal = Assert.Single(result.Refusals);
        Assert.Equal(Sensation, refusal.MissingField);
        Assert.Equal("1 recommendation withheld: protective sensation not recorded.", refusal.Message);
    }

    [Fact]
    public void Next_best_counts_a_field_that_needs_more_precision()
    {
        var result = Run(new() { [Site] = "plantar_forefoot" }, Hallux, C("MTH", new() { [Site] = ["plantar_first_metatarsal_head"] }));
        Assert.Equal([new NextBest(Site, 2)], result.NextBest);
    }

    [Fact]
    public void A_stalled_requirement_excludes_a_healing_wound()
    {
        var stalled = C("STALLED", new() { [GateFields.HealingTrajectory] = ["stalled"] });
        Assert.Equal(["STALLED"], Run(new() { [GateFields.HealingTrajectory] = "not_stalled" }, stalled).NotApplicable);
        Assert.Equal(["STALLED"], Run(new() { [GateFields.HealingTrajectory] = "stalled" }, stalled).Admissible);
    }

    [Fact]
    public void A_value_rule_on_a_field_it_does_not_require_is_a_data_error() =>
        Assert.Throws<ArgumentException>(() => Gate.Evaluate(
            [new Candidate("X", [], new Dictionary<string, IReadOnlyCollection<string>> { [Site] = ["plantar_hallux"] })],
            new HashSet<string> { Site }, new Dictionary<string, string> { [Site] = "plantar_hallux" }, null));

    [Fact]
    public void An_observed_field_without_its_value_is_a_caller_error_not_a_pass() =>
        Assert.Throws<ArgumentException>(() => Gate.Evaluate([Hallux], new HashSet<string> { Site }, new Dictionary<string, string>(), null));

    [Fact]
    public void Candidates_without_value_rules_behave_exactly_as_before()
    {
        var plain = new Candidate("PLAIN", [Site]);
        Assert.Equal(["PLAIN"], Run(new() { [Site] = "dorsal" }, plain).Admissible);
    }
}
