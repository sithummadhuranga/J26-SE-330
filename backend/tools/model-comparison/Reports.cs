// What a comparison leaves behind (decision 96): every run with its text (runs.jsonl), one line per setup and prompt
// (summary.csv), and a blind rating sheet with its key kept in a separate file. The files hold model text adapted
// from the guideline (CC BY-NC-ND), so the results folder is git-ignored.

using System.Globalization;
using System.Text;
using System.Text.Json;
using WoundRag.Core.Generation;

namespace ModelComparison;

public static class Reports
{
    private static readonly JsonSerializerOptions Json = new() { WriteIndented = false };

    public static async Task WriteAsync(string folder, IReadOnlyList<RunRecord> runs, IReadOnlyList<CasePrompt> cases, Ledger ledger,
        int seed, CancellationToken ct)
    {
        Directory.CreateDirectory(folder);
        await File.WriteAllLinesAsync(Path.Combine(folder, "runs.jsonl"), runs.Select(r => JsonSerializer.Serialize(r, Json)), ct);
        await File.WriteAllTextAsync(Path.Combine(folder, "summary.csv"), Summary(runs, ledger), ct);
        var (sheet, key) = RatingSheet(runs, cases, seed);
        await File.WriteAllTextAsync(Path.Combine(folder, "rating-sheet.csv"), sheet, ct);
        await File.WriteAllTextAsync(Path.Combine(folder, "rating-key.csv"), key, ct);
    }

    public static string Summary(IReadOnlyList<RunRecord> runs, Ledger ledger)
    {
        var csv = new StringBuilder("setup,prompt,runs,writer_ok,unavailable,rejected,provenance_failed,checker_blocked,checker_failed,"
            + "shown_generated,mean_statements,median_latency_ms,max_latency_ms,mean_thinking_tokens,cost_usd_upper_bound\n");
        foreach (var g in runs.GroupBy(r => (r.Setup, r.PromptVersion)))
        {
            var list = g.ToList();
            var ok = list.Where(r => r.Outcome == AttemptOutcomes.Ok).ToList();
            var latencies = list.Select(r => r.LatencyMs).Order().ToList();
            csv.AppendLine(string.Join(",",
                g.Key.Setup, g.Key.PromptVersion, list.Count, ok.Count,
                list.Count(r => r.Outcome == AttemptOutcomes.Unavailable), list.Count(r => r.Outcome == AttemptOutcomes.Rejected),
                list.Count(r => r.Outcome == AttemptOutcomes.ProvenanceFailed),
                list.Count(r => r.CheckerOutcome == CheckerOutcomes.Blocked),
                list.Count(r => r.CheckerOutcome is CheckerOutcomes.Unavailable or CheckerOutcomes.Rejected),
                list.Count(r => r.FinalMode == GenerationModes.Generated),
                F(ok.Count == 0 ? 0 : ok.Average(r => r.StatementsPerSection.Values.Sum())),
                latencies[latencies.Count / 2], latencies[^1],
                F(list.Average(r => r.ReasoningTokens)),
                list.Sum(r => r.WriterCostUsd + r.CheckerCostUsd).ToString("0.0000", CultureInfo.InvariantCulture)));
        }
        csv.AppendLine(string.Create(CultureInfo.InvariantCulture, $"TOTAL,,{runs.Count},,,,,,,,,,,,{ledger.Spent:0.0000}"));
        return csv.ToString();
    }

    // Run 1 of each setup and prompt, every statement that passed provenance, shuffled with a fixed seed. The sheet
    // names no model; the key maps each item back. The cited passages are beside each statement so it can be judged.
    public static (string Sheet, string Key) RatingSheet(IReadOnlyList<RunRecord> runs, IReadOnlyList<CasePrompt> cases, int seed)
    {
        var passages = cases.ToDictionary(c => c.Case, c => c.TextByTag, StringComparer.Ordinal);
        var items = runs.Where(r => r.Run == 1)
            .SelectMany(r => ResponseSections.All.SelectMany(s => r.Answer[s].Select(a => (Run: r, Section: s, Item: a))))
            .ToList();
        var random = new Random(seed);
        var order = items.OrderBy(_ => random.Next()).ToList();

        var sheet = new StringBuilder("item,case,findings,section,statement,cited_passages,useful_1_to_3,fits_findings_yes_no_unsure,faithful_yes_no,notes\n");
        var key = new StringBuilder("item,setup,prompt,writer,checker_outcome\n");
        for (var i = 0; i < order.Count; i++)
        {
            var (run, section, item) = order[i];
            var id = $"R{i + 1:000}";
            var cited = string.Join("\n\n", item.Cite.Select(t => $"[{t}] {passages[run.Case][t]}"));
            sheet.AppendLine(string.Join(",", id, Csv(run.Case), Csv(run.Findings), section, Csv(item.Text), Csv(cited), "", "", "", ""));
            key.AppendLine(string.Join(",", id, run.Setup, run.PromptVersion, run.Writer, run.CheckerOutcome));
        }
        return (sheet.ToString(), key.ToString());
    }

    private static string F(double value) => value.ToString("0.0", CultureInfo.InvariantCulture);

    private static string Csv(string value) => "\"" + value.Replace("\"", "\"\"") + "\"";
}
