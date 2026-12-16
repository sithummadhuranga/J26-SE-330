// The prompt (decision 38): the approved instructions are pinned by hash, the user message holds only the findings
// line and the tagged passages, and the findings line is fixed phrases only, never a measured number.

using System.Security.Cryptography;
using System.Text;
using WoundRag.Core.Gating;
using WoundRag.Core.Generation;
using WoundRag.Core.Healing;
using WoundRag.Core.Retrieval;

namespace RecommendationService.Tests.Core;

public class PromptTests
{
    // SHA-256 of prompt v2.1, approved by the author on 15 Dec 2026 (decision 95). v1 (a3152e7f...) is pinned in the
    // comparison tool as its baseline.
    private const string ApprovedInstructionsSha256 = "e5c9332ca3c68486e3fbd850a7b3cbe6819ec243955815859c9b4cefe33f3273";

    private static readonly StalledHealingRule R2Rule = new(StalledHealingRule.PadBps15, 50, 4);

    [Fact]
    public void The_instructions_are_the_approved_text()
    {
        var hash = Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(PromptBuilder.Instructions)));
        Assert.Equal(ApprovedInstructionsSha256, hash);
        Assert.DoesNotContain("\r", PromptBuilder.Instructions);
    }

    // The safety rules every version keeps (only the passages, the heading, a tag on every sentence with nothing after
    // it, strength and direction), and v2.1's additions to rule 4 and rule 6.
    [Theory]
    [InlineData("Use only the passages. Do not add any clinical fact, dose, threshold, test or advice that is not in them.")]
    [InlineData("Write each sentence under the heading its passage is listed under. Never move a passage to another heading.")]
    [InlineData("End every sentence with the tag of each passage it comes from, and put nothing after the tags, not even a full stop.")]
    [InlineData("Keep each passage's strength and direction: \"do not\" stays \"do not\", \"consider\" stays \"consider\"")]
    [InlineData("\"We suggest not using X\" is written \"Consider not using X\", never \"Do not use X\".")]
    [InlineData("\"Use\" and \"choose\" are never weakened to \"consider\".")]
    [InlineData("Never leave out any other condition of the passage")]
    public void The_instructions_keep_the_safety_rules(string rule) =>
        Assert.Contains(rule, System.Text.RegularExpressions.Regex.Replace(PromptBuilder.Instructions, @"\s+", " "), StringComparison.Ordinal);

    [Fact]
    public void The_instructions_name_the_response_sections_in_order()
    {
        var listed = PromptBuilder.Instructions.Split('\n').Where(l => l.StartsWith("## ", StringComparison.Ordinal)).Select(l => l[3..]);
        Assert.Equal(ResponseSections.All, listed);
    }

    [Fact]
    public void The_user_message_is_the_findings_then_each_heading_with_its_tagged_passages()
    {
        var prompt = PromptBuilder.Build("Findings: x. Healing: not stalled.",
        [
            new("management", [new("S1", "[H1]\nbody one"), new("S2", "[H2]\nbody two")]),
            new("contraindications", []),
        ]);

        Assert.Equal(PromptBuilder.Instructions, prompt.System);
        Assert.Equal("Findings: x. Healing: not stalled.\n\n## management\n[S1] [H1]\nbody one\n[S2] [H2]\nbody two\n\n## contraindications\n",
            prompt.User);
        Assert.Matches("^sha256:[0-9a-f]{64}$", prompt.Hash);
        Assert.NotEqual(prompt.Hash, new PromptText(prompt.System + prompt.User, "").Hash);   // the two parts stay apart
    }

    private static Dictionary<string, string> Slots(string healingState) =>
        QuerySlots.Names.ToDictionary(n => n, n => n == QuerySlots.HealingState ? healingState : GateFields.NotRecorded);

    [Fact]
    public void Every_word_the_corpus_holds_has_a_phrase_and_no_measured_number_appears()
    {
        foreach (var (slot, words) in SlotVocabularyTests.CorpusWords)
            foreach (var word in words)
            {
                var slots = Slots(QuerySlots.NotStalled);
                slots[slot] = word;
                var line = FindingsSummary.Build(slots, R2Rule);
                Assert.StartsWith("Findings: ", line);
                // The one number allowed is the rule's own threshold in the stalled phrase.
                Assert.DoesNotMatch("[0-9]", line.Replace("less than 50% after 4 weeks", ""));
            }
    }

    [Fact]
    public void Every_ulcer_site_the_gate_knows_has_its_own_phrase()
    {
        var phrases = new HashSet<string>();
        foreach (var site in ClinicalValues.KnownValues(GateFields.UlcerLocation))
        {
            var slots = Slots(QuerySlots.NotStalled);
            slots[GateFields.UlcerLocation] = site;
            var line = FindingsSummary.Build(slots, R2Rule);
            Assert.True(phrases.Add(line.Split(';')[0]), $"{site} shares its phrase with another site");
            Assert.DoesNotMatch("[0-9]", line);
        }
    }

    [Fact]
    public void The_findings_line_reads_as_expected()
    {
        var slots = new Dictionary<string, string>
        {
            [GateFields.UlcerLocation] = "plantar_forefoot",
            [GateFields.ProtectiveSensation] = "absent",
            [GateFields.PedalPulses] = GateFields.NotRecorded,
            [GateFields.ProbeToBone] = "positive",
            [GateFields.InfectionGrade] = "moderate",
            [QuerySlots.HealingState] = QuerySlots.Stalled,
        };
        Assert.Equal("Findings: ulcer on the plantar forefoot; protective sensation absent; pedal pulses not recorded; " +
                     "probe-to-bone test positive; infection moderate. Healing: stalled (area reduced by less than 50% after 4 weeks or more).",
            FindingsSummary.Build(slots, R2Rule));
    }

    [Fact]
    public void The_stalled_phrase_quotes_the_corpus_rule_not_a_number_in_code()
    {
        var line = FindingsSummary.Build(Slots(QuerySlots.Stalled), new StalledHealingRule(StalledHealingRule.PadBps15, 40, 6));
        Assert.EndsWith("Healing: stalled (area reduced by less than 40% after 6 weeks or more).", line);
    }

    [Fact]
    public void An_unknown_value_is_refused_not_passed_through()
    {
        var slots = Slots(QuerySlots.NotStalled);
        slots[GateFields.InfectionGrade] = "patient says it hurts";
        Assert.Throws<ArgumentException>(() => FindingsSummary.Build(slots, R2Rule));
        Assert.Throws<ArgumentException>(() => FindingsSummary.Build(Slots("unknown"), R2Rule));
        slots = Slots(QuerySlots.NotStalled);
        slots.Remove(GateFields.PedalPulses);
        Assert.Throws<ArgumentException>(() => FindingsSummary.Build(slots, R2Rule));
    }
}
