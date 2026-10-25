// The field names Core uses, checked against their two sources of truth: Member 4's request contract (1.0) and the
// Req(d) vocabulary the corpus schema allows (rag/0003). A rename in either fails here, not at runtime.

using System.Text.Json.Nodes;
using System.Text.RegularExpressions;
using WoundRag.Core.Gating;

namespace RecommendationService.Tests.Core;

public class GateFieldsTests
{
    private static JsonNode Contract() =>
        JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "contracts", "rag-request.schema.json")))!;

    [Fact]
    public void The_request_fields_are_the_contracts_clinical_keys_in_its_order()
    {
        var required = Contract()["properties"]!["clinicalAssessment"]!["required"]!.AsArray().Select(n => (string)n!);
        Assert.Equal(required, GateFields.RequestFields);
    }

    [Fact]
    public void The_optional_request_fields_are_the_contracts_other_clinical_keys_in_its_order()
    {
        var clinical = Contract()["properties"]!["clinicalAssessment"]!;
        var required = clinical["required"]!.AsArray().Select(n => (string)n!).ToHashSet();
        var optional = clinical["properties"]!.AsObject().Select(p => p.Key).Where(k => !required.Contains(k));
        Assert.Equal(optional, GateFields.OptionalRequestFields);
    }

    [Theory]
    [InlineData(GateFields.ToeDeformity)]
    [InlineData(GateFields.PreviousPlantarUlcer)]
    public void A_new_fields_known_values_are_the_contracts_words_without_not_recorded(string field)
    {
        var words = Contract()["properties"]!["clinicalAssessment"]!["properties"]![field]!["enum"]!.AsArray().Select(n => (string)n!);
        Assert.Equal(words.Where(w => w != GateFields.NotRecorded), ClinicalValues.KnownValues(field));
    }

    [Fact]
    public void Not_recorded_is_the_contracts_own_word()
    {
        var contract = Contract();
        Assert.Contains(GateFields.NotRecorded, contract["$defs"]!["triState"]!["enum"]!.AsArray().Select(n => (string)n!));
        Assert.Equal(GateFields.NotRecorded, (string)contract["properties"]!["clinicalAssessment"]!["properties"]![GateFields.WoundBedLabels]!["oneOf"]![0]!["const"]!);
    }

    [Fact]
    public void The_gate_vocabulary_is_what_the_corpus_schema_allows()
    {
        // The newest migration that (re)defines the vocabulary is the one in force.
        var pattern = new Regex(@"req_prerequisites_vocabulary CHECK \(req_prerequisites <@ ARRAY\[(?<fields>[^\]]+)\]");
        var latest = Directory.GetFiles(Path.Combine(AppContext.BaseDirectory, "migrations"), "*.sql").Order(StringComparer.Ordinal)
            .Select(File.ReadAllText).Last(pattern.IsMatch);
        var array = pattern.Match(latest).Groups["fields"].Value;
        var allowed = Regex.Matches(array, "'([A-Za-z]+)'").Select(m => m.Groups[1].Value);
        Assert.Equal(allowed.Order(StringComparer.Ordinal), GateFields.Gateable.Order(StringComparer.Ordinal));
    }

    [Fact]
    public void Wound_bed_labels_are_accepted_but_never_gate()
    {
        Assert.Contains(GateFields.WoundBedLabels, GateFields.RequestFields);
        Assert.DoesNotContain(GateFields.WoundBedLabels, GateFields.Gateable);
    }

    [Fact]
    public void Every_gate_field_has_a_display_name_and_nothing_else_does()
    {
        Assert.All(GateFields.Gateable, f => Assert.False(string.IsNullOrWhiteSpace(GateFields.DisplayName(f))));
        Assert.Throws<ArgumentOutOfRangeException>(() => GateFields.DisplayName(GateFields.WoundBedLabels));
    }
}
