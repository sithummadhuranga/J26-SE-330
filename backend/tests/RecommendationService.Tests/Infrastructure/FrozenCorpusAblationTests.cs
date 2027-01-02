// The field-ablation suite on the real frozen corpus: for each field, every recommendation whose Req(d) names it is
// withheld by name under that field, and nothing else is. Then the value ablation (r3, decision 88): with every field
// recorded, the ulcer site decides which offloading recommendations apply. Reads chunk IDs, Req(d) and value rules
// only, never text.

using Npgsql;
using RecommendationService.Tests.Core;
using WoundRag.Core.Gating;

namespace RecommendationService.Tests.Infrastructure;

public class FrozenCorpusAblationTests
{
    // Recommendations per Req(d) field in iwgdf-2023.r3, as measured on 26 Oct 2026 (r2: ulcer location 20, before
    // PRE-R08a/c and PRE-R10a/b moved to previous plantar ulcer and toe deformity).
    public static TheoryData<string, int> Fields => new()
    {
        { GateFields.UlcerLocation, 16 },
        { GateFields.ProtectiveSensation, 16 },
        { GateFields.PedalPulses, 26 },
        { GateFields.ProbeToBone, 0 },
        { GateFields.InfectionGrade, 18 },
        { GateFields.ToeDeformity, 3 },
        { GateFields.PreviousPlantarUlcer, 2 },
        { GateFields.HealingTrajectory, 8 },
    };

    private static string[] Offloading(IEnumerable<string> ids) => [.. ids.Where(id => id.StartsWith("OFF-R", StringComparison.Ordinal)).Order(StringComparer.Ordinal)];

    // Everything recorded: a neuropathic ulcer, no toe deformity, no earlier plantar ulcer, at the given site and state.
    private static Dictionary<string, string> Recorded(string site, string healing) => new()
    {
        [GateFields.UlcerLocation] = site, [GateFields.ProtectiveSensation] = "absent", [GateFields.PedalPulses] = "present",
        [GateFields.ProbeToBone] = "absent", [GateFields.InfectionGrade] = "mild", [GateFields.ToeDeformity] = "none",
        [GateFields.PreviousPlantarUlcer] = "no", [GateFields.HealingTrajectory] = healing,
    };

    private static async Task<GateResult> GateAsync(Dictionary<string, string> values) =>
        Gate.Evaluate(await RecommendationsAsync(withRules: true), values.Keys.ToHashSet(), values, null);

    [DatabaseFact]
    public async Task A_heel_ulcer_gets_the_rearfoot_recommendation_and_no_advice_written_for_another_site()
    {
        var result = await GateAsync(Recorded("plantar_hindfoot", "not_stalled"));
        Assert.Equal(["OFF-R08", "OFF-R10"], Offloading(result.Admissible));
        Assert.Contains("OFF-R01a", result.NotApplicable);
        Assert.Contains("OFF-R05c", result.NotApplicable);
        Assert.Contains("OFF-R09", result.NotApplicable);
        Assert.Empty(result.Refusals);
    }

    [DatabaseFact]
    public async Task A_stalled_hallux_ulcer_gets_joint_arthroplasty_not_the_metatarsal_head_surgery()
    {
        var result = await GateAsync(Recorded("plantar_hallux", "stalled"));
        Assert.Contains("OFF-R05c", result.Admissible);
        Assert.Contains("OFF-R01a", result.Admissible);
        Assert.All(["OFF-R05a", "OFF-R05b", "OFF-R05d", "OFF-R06", "OFF-R08", "OFF-R09"], id => Assert.Contains(id, result.NotApplicable));
    }

    [DatabaseFact]
    public async Task Surgery_for_failed_offloading_does_not_apply_while_the_ulcer_is_healing()
    {
        var result = await GateAsync(Recorded("plantar_first_metatarsal_head", "not_stalled"));
        Assert.All(["OFF-R05a", "OFF-R05b", "OFF-R05c", "OFF-R05d"], id => Assert.Contains(id, result.NotApplicable));
    }

    [DatabaseFact]
    public async Task A_coarse_forefoot_site_asks_for_the_precise_site_before_site_specific_surgery()
    {
        var result = await GateAsync(Recorded("plantar_forefoot", "stalled"));
        var refusal = Assert.Single(result.Refusals);
        Assert.Equal(GateFields.UlcerLocation, refusal.MissingField);
        Assert.Equal(["OFF-R05a", "OFF-R05b", "OFF-R05c", "OFF-R05d"], refusal.ChunkIds.Order(StringComparer.Ordinal));
        Assert.Contains("OFF-R06", result.NotApplicable);   // toe deformity "none": not applicable wins over imprecise
        Assert.Contains("a more precise ulcer location is needed", refusal.Message);
        Assert.Contains("OFF-R01a", result.Admissible);
    }

    [DatabaseFact]
    public async Task A_non_plantar_ulcer_gets_only_the_non_plantar_offloading_recommendation()
    {
        var result = await GateAsync(Recorded("dorsal", "not_stalled"));
        Assert.Equal(["OFF-R09", "OFF-R10"], Offloading(result.Admissible));
    }

    [DatabaseTheory]
    [MemberData(nameof(Fields))]
    public async Task Removing_a_field_withholds_exactly_the_recommendations_that_require_it(string field, int requiring)
    {
        var candidates = await RecommendationsAsync();
        Assert.Equal(151, candidates.Count);

        var result = Gate.Evaluate(candidates, GateTests.AllObservedExcept(field), "test reason");

        var expected = candidates.Where(c => c.Required.Contains(field)).Select(c => c.ChunkId).ToList();
        Assert.Equal(requiring, expected.Count);
        if (requiring == 0)
            Assert.Empty(result.Refusals);
        else
            Assert.Equal(expected, Assert.Single(result.Refusals).ChunkIds);
        Assert.Equal(candidates.Count - requiring, result.Admissible.Count);
    }

    [DatabaseFact]
    public async Task With_nothing_recorded_every_withholdable_recommendation_is_named()
    {
        var candidates = await RecommendationsAsync();
        var result = Gate.Evaluate(candidates, new HashSet<string>(), "no earlier measurement");
        var named = result.Refusals.SelectMany(r => r.ChunkIds).ToHashSet();
        Assert.Equal(55, named.Count);
        Assert.Equal(candidates.Where(c => c.Required.Count > 0).Select(c => c.ChunkId).Order(StringComparer.Ordinal),
            named.Order(StringComparer.Ordinal));
        Assert.Equal(96, result.Admissible.Count);
    }

    private static async Task<List<Candidate>> RecommendationsAsync(bool withRules = false)
    {
        await using var conn = new NpgsqlConnection(TestDatabase.RagConnectionString());
        await conn.OpenAsync();
        await using var cmd = new NpgsqlCommand("""
            SELECT chunk_id, req_prerequisites, req_values::text FROM rag.guideline_chunks
            WHERE corpus_version = @v AND chunk_type = 'RECOMMENDATION' ORDER BY chunk_id COLLATE "C"
            """, conn);
        cmd.Parameters.AddWithValue("v", TestDatabase.CorpusVersion);
        var candidates = new List<Candidate>();
        await using var reader = await cmd.ExecuteReaderAsync();
        while (await reader.ReadAsync())
            candidates.Add(new Candidate(reader.GetString(0), reader.GetFieldValue<string[]>(1),
                withRules ? System.Text.Json.JsonSerializer.Deserialize<Dictionary<string, string[]>>(reader.GetString(2))!
                    .ToDictionary(r => r.Key, r => (IReadOnlyCollection<string>)r.Value) : null));
        return candidates;
    }
}
