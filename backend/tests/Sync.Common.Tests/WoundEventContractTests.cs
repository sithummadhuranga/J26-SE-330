using System.Text.Json;
using Json.Schema;
using Sync.Common.Contracts;

namespace Sync.Common.Tests;

public class WoundEventContractTests
{
    private static string Example(string name)
    {
        for (var dir = new DirectoryInfo(AppContext.BaseDirectory); dir is not null; dir = dir.Parent)
        {
            var path = Path.Combine(dir.FullName, "contracts", "examples", name);
            if (File.Exists(path)) return File.ReadAllText(path);
        }
        throw new FileNotFoundException(name);
    }

    [Fact]
    public void Valid_example_deserializes_with_tri_state_values()
    {
        var evt = JsonSerializer.Deserialize<WoundEvent>(
            Example("wound-event.minimal.valid.json"), WoundEvent.JsonOptions)!;

        Assert.Equal(WoundEvent.CurrentSchemaVersion, evt.SchemaVersion);
        Assert.Equal(TriState.NotRecorded, evt.ClinicalAssessment.PedalPulses);
        Assert.Equal(TriState.Absent, evt.ClinicalAssessment.ProtectiveSensation);
    }

    [Fact]
    public void Missing_clinical_key_is_rejected_not_defaulted()
    {
        Assert.Throws<JsonException>(() => JsonSerializer.Deserialize<WoundEvent>(
            Example("wound-event.missing-tristate.invalid.json"), WoundEvent.JsonOptions));
    }

    // DRAFT 1.1 (Member 3): the schema the gateway enforces, read from contracts/.
    private static JsonSchema Schema()
    {
        for (var dir = new DirectoryInfo(AppContext.BaseDirectory); dir is not null; dir = dir.Parent)
        {
            var path = Path.Combine(dir.FullName, "contracts", "wound-event.schema.json");
            if (File.Exists(path)) return JsonSchema.FromText(File.ReadAllText(path), new BuildOptions { SchemaRegistry = new SchemaRegistry() });
        }
        throw new FileNotFoundException("wound-event.schema.json");
    }

    private static bool Valid(string json) => Schema().Evaluate(JsonDocument.Parse(json).RootElement).IsValid;

    [Theory]
    [InlineData("wound-event.minimal.valid.json", true)]
    [InlineData("wound-event.full-1.1.valid.json", true)]
    [InlineData("wound-event.missing-tristate.invalid.json", false)]
    [InlineData("wound-event.1.1-missing-key.invalid.json", false)]
    public void The_schema_accepts_1_0_with_two_keys_and_1_1_only_with_all_seven(string example, bool valid) =>
        Assert.Equal(valid, Valid(Example(example)));

    [Fact]
    public void A_site_off_the_foot_map_is_refused_by_the_schema() =>
        Assert.False(Valid(Example("wound-event.full-1.1.valid.json").Replace("plantar_hallux", "left_foot")));

    [Fact]
    public void A_1_1_event_reaches_the_persisters_model_with_its_new_keys()
    {
        var evt = JsonSerializer.Deserialize<WoundEvent>(Example("wound-event.full-1.1.valid.json"), WoundEvent.JsonOptions)!;
        Assert.Equal("1.1", evt.SchemaVersion);
        Assert.Equal("plantar_hallux", evt.ClinicalAssessment.UlcerLocation);
        Assert.Equal(TriState.Absent, evt.ClinicalAssessment.ProbeToBone);
        Assert.Equal(("mild", "none", "no"), (evt.ClinicalAssessment.InfectionGrade, evt.ClinicalAssessment.ToeDeformity, evt.ClinicalAssessment.PreviousPlantarUlcer));
    }

    [Fact]
    public void A_1_0_event_still_reaches_the_model_with_the_new_keys_absent()
    {
        var evt = JsonSerializer.Deserialize<WoundEvent>(Example("wound-event.minimal.valid.json"), WoundEvent.JsonOptions)!;
        Assert.Null(evt.ClinicalAssessment.UlcerLocation);
        Assert.Null(evt.ClinicalAssessment.ProbeToBone);
    }

    [Fact]
    public void Unknown_tri_state_value_is_rejected()
    {
        var json = Example("wound-event.minimal.valid.json").Replace("\"absent\"", "\"no\"");
        Assert.Throws<JsonException>(() => JsonSerializer.Deserialize<WoundEvent>(json, WoundEvent.JsonOptions));
    }
}
