// The words the corpus's stored queries know, per slot. A value outside them would match no stored query, so it is
// named for a 422 (decision 71) instead of failing later with a 5xx that the orchestrator would retry without end.

using WoundRag.Core.Cases;
using WoundRag.Core.Gating;
using WoundRag.Core.Healing;
using WoundRag.Core.Retrieval;

namespace RecommendationService.Tests.Core;

public class SlotVocabularyTests
{
    // The slot values iwgdf-2023.r3 stores (rag.query_vectors); PostgresCorpusRepositoryTests checks them against the
    // database. r3 added the precise ulcer sites (decision 89).
    internal static readonly Dictionary<string, string[]> CorpusWords = new()
    {
        [QuerySlots.HealingState] = ["not_computable", "not_stalled", "stalled"],
        [GateFields.InfectionGrade] = ["mild", "moderate", "not_recorded", "severe", "uninfected"],
        [GateFields.PedalPulses] = ["absent", "not_recorded", "present"],
        [GateFields.ProbeToBone] = ["negative", "not_recorded", "positive"],
        [GateFields.ProtectiveSensation] = ["absent", "not_recorded", "present"],
        [GateFields.UlcerLocation] = ["apex_hallux", "apex_lesser_toes", "dorsal", "interdigital", "lateral", "medial", "non_plantar",
            "not_recorded", "plantar_first_metatarsal_head", "plantar_forefoot", "plantar_forefoot_other", "plantar_hallux", "plantar_hindfoot",
            "plantar_lesser_metatarsal_heads", "plantar_lesser_toes", "plantar_midfoot"],
    };

    private static readonly SlotVocabulary Corpus = new(CorpusWords.ToDictionary(kv => kv.Key, kv => (IReadOnlyCollection<string>)kv.Value));

    private static readonly TrajectoryResult NotComputable = new(false, "no earlier measurement", null, null, false);

    private static IReadOnlyDictionary<string, string> Slots(string ulcerLocation, string infectionGrade, string triState = "present") =>
        QuerySlots.For(new ClinicalAssessment(ulcerLocation, triState, triState, triState, infectionGrade, null), NotComputable);

    public static TheoryData<string> TriStates => ["present", "absent", GateFields.NotRecorded];

    [Theory]
    [MemberData(nameof(TriStates))]
    public void Every_contract_tri_state_value_is_known_to_the_corpus_once_mapped(string value) =>
        Assert.Empty(Corpus.UnknownFields(Slots("non_plantar", "uninfected", value)));

    [Fact]
    public void A_location_the_corpus_does_not_hold_is_named() =>
        Assert.Equal([GateFields.UlcerLocation], Corpus.UnknownFields(Slots("heel", "mild")));

    [Fact]
    public void A_grade_the_corpus_does_not_hold_is_named() =>
        Assert.Equal([GateFields.InfectionGrade], Corpus.UnknownFields(Slots("plantar_midfoot", "PEDIS 3")));

    [Fact]
    public void Several_unknown_values_are_all_named_in_field_order() =>
        Assert.Equal([GateFields.UlcerLocation, GateFields.InfectionGrade], Corpus.UnknownFields(Slots("heel", "PEDIS 3")));

    [Fact]
    public void Not_recorded_is_always_known() =>
        Assert.Empty(Corpus.UnknownFields(Slots(GateFields.NotRecorded, GateFields.NotRecorded, GateFields.NotRecorded)));

    [Fact]
    public void The_known_words_are_listed_for_the_message() =>
        Assert.Equal(CorpusWords[GateFields.UlcerLocation], Corpus.KnownValues(GateFields.UlcerLocation));

    [Fact]
    public void A_slot_the_corpus_has_no_words_for_is_unknown()
    {
        var withoutGrades = new SlotVocabulary(CorpusWords.Where(kv => kv.Key != GateFields.InfectionGrade)
            .ToDictionary(kv => kv.Key, kv => (IReadOnlyCollection<string>)kv.Value));
        Assert.Equal([GateFields.InfectionGrade], withoutGrades.UnknownFields(Slots("non_plantar", "mild")));
    }
}
