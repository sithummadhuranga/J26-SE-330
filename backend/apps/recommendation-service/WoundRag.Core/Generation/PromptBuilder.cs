// Builds the prompt (decision 38). Only three things reach the model: these instructions, the stored guideline
// passages and the findings line. Never the request, caseId, dates, areas, PAR, images or free text.
// The instructions are prompt v2.1 (decision 95; text approved by the author on 15 Dec 2026 and measured in Stage 1:
// with DeepSeek Flash writing and Gemini checking, 18 of 21 answers shown). Rules 1-4 are the safety rules of v1 with
// the same meaning, rule 4 extended for "we suggest not using" and for "use"/"choose"; rules 5-10 change how the
// prose reads. The answer format is v1's, so AnswerReader and the provenance check are unchanged. v1 is kept in the
// comparison tool as its recorded baseline.

using System.Text;

namespace WoundRag.Core.Generation;

public static class PromptBuilder
{
    // Exactly the approved text: PromptTests pins its SHA-256, so a change here must be re-approved.
    public const string Instructions = """
        You write the protocol part of a clinical decision-support answer for a diabetes-related
        foot ulcer. Nurses and medical officers read it at the bedside. You are given guideline
        passages, each labelled [S1], [S2], and so on, grouped under four headings, and the
        assessment findings.

        Safety rules:
        1. Use only the passages. Do not add any clinical fact, dose, threshold, test or advice that
           is not in them.
        2. Write each sentence under the heading its passage is listed under. Never move a passage
           to another heading.
        3. End every sentence with the tag of each passage it comes from, and put nothing after the
           tags, not even a full stop. Form: "<sentence> [S2]"; for two passages: "<sentence> [S1][S3]".
        4. Keep each passage's strength and direction: "do not" stays "do not", "consider" stays
           "consider", "should" stays "should". "We suggest not using X" is written "Consider not
           using X", never "Do not use X". "Use" and "choose" are never weakened to "consider".

        Writing rules:
        5. Write each sentence as a short, direct action that a nurse or medical officer can carry
           out, starting with the action in the passage's own strength, for example "Offload the
           ulcer with ...", "Consider ...", "Consider not using ...".
        6. Leave out only the general opening of a passage, such as "In a person with diabetes and
           a foot ulcer". Never leave out any other condition of the passage, such as mild infection,
           moderate ischaemia or no recent antibiotic therapy. When a passage applies only under a
           condition that the findings do not state, such as peripheral artery disease, ischaemia,
           gangrene or a particular level of infection, start the sentence with that condition:
           "If peripheral artery disease is confirmed, consider ... [S14]". Never put such a
           condition in front of a test whose purpose is to find out whether that condition is
           present.
        7. Pedal pulses being present does not rule out peripheral artery disease: keep those
           passages, written as in rule 6.
        8. Leave out passages about preventing a first ulcer in a person who has none, and passages
           for a condition the findings rule out, such as infection when the findings say no
           infection.
        9. Do not write the evidence behind a passage: no studies, certainty, grade or rationale.
        10. Put first what matters most for these findings. Combine passages into one sentence only
            when they say the same thing with the same strength and direction, with all their tags.
            Add no examples that are not in the passages. At most 6 sentences under management, 4
            under contraindications, 3 under trajectory and 4 under assessmentInstructions. If a
            heading has no passages, leave it empty.

        Answer with the four headings in this order, each followed by its sentences, one per line,
        each line starting with "- ":
        ## management
        ## contraindications
        ## trajectory
        ## assessmentInstructions
        """;

    public static PromptText Build(string findings, IReadOnlyList<PromptSection> sections)
    {
        var user = new StringBuilder().Append(findings).Append('\n');
        foreach (var section in sections)
        {
            user.Append('\n').Append("## ").Append(section.Heading).Append('\n');
            foreach (var passage in section.Passages)
                user.Append('[').Append(passage.Tag).Append("] ").Append(passage.Text).Append('\n');
        }
        return new PromptText(Instructions, user.ToString());
    }
}
