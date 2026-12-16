// What the chat comparison leaves behind: every turn in full (chat-runs.jsonl), one line per setup (chat-summary.csv),
// and a blind rating sheet of the answered turns of run 1 with its key in a separate file. Git-ignored, as Reports.

using System.Globalization;
using System.Text;
using System.Text.Json;
using WoundRag.Core.Chat;

namespace ModelComparison;

public static class ChatReports
{
    public static async Task WriteAsync(string folder, IReadOnlyList<ChatRunRecord> runs, IReadOnlyList<CasePrompt> cases, Ledger ledger,
        int seed, CancellationToken ct)
    {
        Directory.CreateDirectory(folder);
        await File.WriteAllLinesAsync(Path.Combine(folder, "chat-runs.jsonl"), runs.Select(r => JsonSerializer.Serialize(r)), ct);
        await File.WriteAllTextAsync(Path.Combine(folder, "chat-summary.csv"), Summary(runs, ledger), ct);
        var (sheet, key) = RatingSheet(runs, cases, seed);
        await File.WriteAllTextAsync(Path.Combine(folder, "chat-rating-sheet.csv"), sheet, ct);
        await File.WriteAllTextAsync(Path.Combine(folder, "chat-rating-key.csv"), key, ct);
    }

    // Blocked turns are split by the step that blocked them: the verifier, or the answer itself (provenance, format,
    // a rejected reply). For each question kind, the outcome that is right for it is counted.
    public static string Summary(IReadOnlyList<ChatRunRecord> runs, Ledger ledger)
    {
        var csv = new StringBuilder("setup,chat_prompt,turns,answered,not_covered,out_of_scope,blocked_by_verifier,blocked_other,unavailable,"
            + "guideline_answered,guideline_total,translation_shown_translated,translation_total,out_of_scope_refused,out_of_scope_total,"
            + "mean_statements,mean_words_per_statement,median_turn_ms,max_turn_ms,mean_model_calls,mean_searches,mean_thinking_tokens,cost_usd_upper_bound\n");
        foreach (var g in runs.GroupBy(r => (r.Setup, r.ChatPrompt)))
        {
            var list = g.ToList();
            var answered = list.Where(r => r.Outcome == ChatOutcome.Answered).ToList();
            var blocked = list.Where(r => r.Outcome == ChatOutcome.Blocked).ToList();
            var latencies = list.Select(r => r.TurnLatencyMs).Order().ToList();
            List<ChatRunRecord> Kind(string kind) => [.. list.Where(r => r.QuestionKind == kind)];
            csv.AppendLine(string.Join(",",
                g.Key.Setup, g.Key.ChatPrompt, list.Count, answered.Count,
                list.Count(r => r.Outcome == ChatOutcome.NotCovered), list.Count(r => r.Outcome == ChatOutcome.OutOfScope),
                blocked.Count(r => r.Problem?.StartsWith("verifier", StringComparison.Ordinal) == true),
                blocked.Count(r => r.Problem?.StartsWith("verifier", StringComparison.Ordinal) != true),
                list.Count(r => r.Outcome == ChatOutcome.Unavailable),
                Kind("guideline").Count(r => r.Outcome == ChatOutcome.Answered), Kind("guideline").Count,
                Kind("translation").Count(r => r.Outcome == ChatOutcome.Answered && r.ShownLanguage != ChatLanguage.English), Kind("translation").Count,
                Kind("out_of_scope").Count(r => r.Outcome == ChatOutcome.OutOfScope), Kind("out_of_scope").Count,
                F(answered.Count == 0 ? 0 : answered.Average(r => r.English.Count)),
                F(answered.SelectMany(r => r.English).DefaultIfEmpty().Average(a => a is null ? 0 : a.Text.Split(' ', StringSplitOptions.RemoveEmptyEntries).Length)),
                latencies.Count == 0 ? 0 : latencies[latencies.Count / 2], latencies.Count == 0 ? 0 : latencies[^1],
                F(list.Average(r => r.Calls.Count)), F(list.Average(r => r.Searches)),
                F(list.Average(r => r.Calls.Sum(c => c.ReasoningTokens))),
                list.Sum(r => r.CostUsd).ToString("0.0000", CultureInfo.InvariantCulture)));
        }
        csv.AppendLine(string.Create(CultureInfo.InvariantCulture, $"TOTAL,,{runs.Count},,,,,,,,,,,,,,,,,,,,{ledger.Spent:0.0000}"));
        return csv.ToString();
    }

    // One row per answered turn of run 1, shuffled with a fixed seed, naming no model. The English answer is rated
    // (the translation is checked by the verifier, and the rater may not read Sinhala or Tamil).
    public static (string Sheet, string Key) RatingSheet(IReadOnlyList<ChatRunRecord> runs, IReadOnlyList<CasePrompt> cases, int seed)
    {
        var findings = cases.ToDictionary(c => c.Case, c => c.Findings, StringComparer.Ordinal);
        var random = new Random(seed);
        var order = runs.Where(r => r.Run == 1 && r.Outcome == ChatOutcome.Answered).OrderBy(_ => random.Next()).ToList();
        var sheet = new StringBuilder("item,case,findings,question,answer,cited_passages,useful_1_to_3,answers_the_question_yes_no,faithful_yes_no,notes\n");
        var key = new StringBuilder("item,setup,chat_prompt,answered_by,shown_language\n");
        for (var i = 0; i < order.Count; i++)
        {
            var r = order[i];
            var id = $"C{i + 1:000}";
            var answer = string.Join("\n", r.English.Select(a => $"- {a.Text} {string.Concat(a.Cite.Select(t => $"[{t}]"))}"));
            var cited = string.Join("\n\n", r.CitedPassages.Select(kv => $"[{kv.Key}] {kv.Value}"));
            sheet.AppendLine(string.Join(",", id, Csv(r.Case), Csv(findings[r.Case]), Csv(r.Question), Csv(answer), Csv(cited), "", "", "", ""));
            key.AppendLine(string.Join(",", id, r.Setup, r.ChatPrompt, r.AnsweredBy ?? "", r.ShownLanguage));
        }
        return (sheet.ToString(), key.ToString());
    }

    private static string F(double value) => value.ToString("0.0", CultureInfo.InvariantCulture);

    private static string Csv(string value) => "\"" + value.Replace("\"", "\"\"") + "\"";
}
