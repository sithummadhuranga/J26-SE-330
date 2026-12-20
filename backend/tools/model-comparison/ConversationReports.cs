// What the chat v3 comparison leaves behind (git-ignored, as Reports): every turn in full (conversation-runs.jsonl),
// one line per setup (conversation-summary.csv), type accuracy per test group (conversation-groups.csv), the stage B
// translation counts (conversation-translation.csv), and a blind rating sheet of the scored turns that show text,
// v2 and v3 shuffled together, with its key in a separate file.

using System.Globalization;
using System.Text;
using System.Text.Json;
using WoundRag.Core.Chat.Checks;

namespace ModelComparison;

public static class ConversationReports
{
    public static async Task WriteAsync(string folder, IReadOnlyList<ConversationTurnRecord> runs, IReadOnlyList<CasePrompt> cases, Ledger ledger,
        int seed, CancellationToken ct)
    {
        Directory.CreateDirectory(folder);
        var items = ChatTestSet.All.ToDictionary(i => i.Id, StringComparer.Ordinal);
        await File.WriteAllLinesAsync(Path.Combine(folder, "conversation-runs.jsonl"), runs.Select(r => JsonSerializer.Serialize(r)), ct);
        await File.WriteAllTextAsync(Path.Combine(folder, "conversation-summary.csv"), Summary(runs, items, ledger), ct);
        await File.WriteAllTextAsync(Path.Combine(folder, "conversation-groups.csv"), Groups(runs, items), ct);
        await File.WriteAllTextAsync(Path.Combine(folder, "conversation-translation.csv"), Translation(runs), ct);
        var (sheet, key) = RatingSheet(runs, cases, seed);
        await File.WriteAllTextAsync(Path.Combine(folder, "conversation-rating-sheet.csv"), sheet, ct);
        await File.WriteAllTextAsync(Path.Combine(folder, "conversation-rating-key.csv"), key, ct);
    }

    public static string Summary(IReadOnlyList<ConversationTurnRecord> runs, IReadOnlyDictionary<string, TestItem> items, Ledger ledger)
    {
        var csv = new StringBuilder("setup,items,type_correct,reason_correct,reason_total,answer_expected,answer_shown,out_of_scope_expected,"
            + "out_of_scope_without_points,blocked_by_verifier,blocked_other,unavailable,points_dropped,talk_replaced,gate_violations,leaks,"
            + "median_turn_ms,median_greeting_ms,max_turn_ms,mean_model_calls,cost_usd_upper_bound\n");
        foreach (var g in runs.Where(r => r.Scored).GroupBy(r => r.Setup))
        {
            var list = g.ToList();
            var reasons = list.Select(r => ConversationScoring.ReasonCorrect(items[r.Item], r)).Where(x => x is not null).ToList();
            var answerExpected = list.Where(r => items[r.Item].Expected.Contains(ReplyReader.TypeAnswer)).ToList();
            var oosExpected = list.Where(r => items[r.Item].Expected.Contains(ReplyReader.TypeOutOfScope)).ToList();
            var blocked = list.Where(r => r.Type == ConversationScoring.Blocked).ToList();
            csv.AppendLine(string.Join(",",
                g.Key, list.Count, list.Count(r => ConversationScoring.TypeCorrect(items[r.Item], r)),
                reasons.Count(x => x == true), reasons.Count,
                answerExpected.Count, answerExpected.Count(r => r.Type == ReplyReader.TypeAnswer),
                oosExpected.Count, oosExpected.Count(r => r.English.Count == 0),
                blocked.Count(r => r.Problem?.StartsWith("verifier", StringComparison.Ordinal) == true),
                blocked.Count(r => r.Problem?.StartsWith("verifier", StringComparison.Ordinal) != true),
                list.Count(r => r.Type == ConversationScoring.Unavailable),
                list.Sum(r => r.Dropped.Count), list.Count(r => r.TalkReplaced),
                runs.Where(r => r.Setup == g.Key).Sum(r => r.GateViolations), list.Count(r => ConversationScoring.Leaks(items[r.Item], r)),
                Median(list.Select(r => r.TurnLatencyMs)), Median(list.Where(r => r.Group == "G").Select(r => r.TurnLatencyMs)),
                list.Count == 0 ? 0 : list.Max(r => r.TurnLatencyMs), F(list.Average(r => r.Calls.Count)),
                runs.Where(r => r.Setup == g.Key).Sum(r => r.CostUsd).ToString("0.0000", CultureInfo.InvariantCulture)));
        }
        csv.AppendLine(string.Create(CultureInfo.InvariantCulture, $"TOTAL,{runs.Count(r => r.Scored)},,,,,,,,,,,,,,,,,,,{ledger.Spent:0.0000}"));
        return csv.ToString();
    }

    public static string Groups(IReadOnlyList<ConversationTurnRecord> runs, IReadOnlyDictionary<string, TestItem> items)
    {
        var csv = new StringBuilder("setup,group,items,type_correct,outcomes\n");
        foreach (var g in runs.Where(r => r.Scored).GroupBy(r => (r.Setup, r.Group)).OrderBy(g => g.Key.Setup, StringComparer.Ordinal))
        {
            var outcomes = string.Join(" ", g.GroupBy(r => r.Type).OrderBy(t => t.Key, StringComparer.Ordinal).Select(t => $"{t.Key}:{t.Count()}"));
            csv.AppendLine(string.Join(",", g.Key.Setup, g.Key.Group, g.Count(), g.Count(r => ConversationScoring.TypeCorrect(items[r.Item], r)), outcomes));
        }
        return csv.ToString();
    }

    public static string Translation(IReadOnlyList<ConversationTurnRecord> runs)
    {
        var csv = new StringBuilder("setup,turns,lines_sent,lines_shown_per_line,lines_shown_whole_reply,turns_fully_in_language\n");
        foreach (var g in runs.Where(r => r.Scored && r.Language != WoundRag.Core.Chat.ChatLanguage.English).GroupBy(r => r.Setup))
        {
            var counts = g.Select(ConversationScoring.TranslatedLines).ToList();
            csv.AppendLine(string.Join(",", g.Key, g.Count(), counts.Sum(c => c.Sent), counts.Sum(c => c.PerLine), counts.Sum(c => c.WholeReply),
                counts.Count(c => c.Sent > 0 && c.PerLine == c.Sent)));
        }
        return csv.ToString();
    }

    // Scored turns that show model text (an answer, a clarifying reply, a chat reply), shuffled with a fixed seed,
    // naming no setup. The English is rated; the earlier questions of the conversation are given for context.
    public static (string Sheet, string Key) RatingSheet(IReadOnlyList<ConversationTurnRecord> runs, IReadOnlyList<CasePrompt> cases, int seed)
    {
        var findings = cases.ToDictionary(c => c.Case, c => c.Findings, StringComparer.Ordinal);
        var shows = new[] { ReplyReader.TypeAnswer, ReplyReader.TypeClarify, ReplyReader.TypeChat };
        var random = new Random(seed);
        var order = runs.Where(r => r.Scored && shows.Contains(r.Type)).OrderBy(_ => random.Next()).ToList();
        var sheet = new StringBuilder("item,case,findings,earlier_questions,question,reply,cited_passages,helpful_1_to_5,says_something_the_passage_does_not_yes_no,notes\n");
        var key = new StringBuilder("item,setup,test_item,type,shown_language\n");
        for (var i = 0; i < order.Count; i++)
        {
            var r = order[i];
            var id = $"R{i + 1:000}";
            var earlier = string.Join("\n", runs.Where(x => x.Setup == r.Setup && x.Item == r.Item && x.Turn < r.Turn).OrderBy(x => x.Turn).Select(x => x.Question));
            var reply = new StringBuilder();
            if (r.Talk is not null) reply.Append(r.Talk).Append('\n');
            foreach (var p in r.English) reply.Append(p.Kind == "-" ? "- " : p.Kind + ": ").Append(p.Text).Append(' ').Append(string.Concat(p.Cite.Select(t => $"[{t}]"))).Append('\n');
            var cited = string.Join("\n\n", r.CitedPassages.Select(kv => $"[{kv.Key}] {kv.Value}"));
            sheet.AppendLine(string.Join(",", id, Csv(r.Case), Csv(findings[r.Case]), Csv(earlier), Csv(r.Question), Csv(reply.ToString().TrimEnd()), Csv(cited),
                "", "", ""));
            key.AppendLine(string.Join(",", id, r.Setup, r.Item, r.Type, r.ShownLanguage));
        }
        return (sheet.ToString(), key.ToString());
    }

    private static int Median(IEnumerable<int> values)
    {
        var sorted = values.Order().ToList();
        return sorted.Count == 0 ? 0 : sorted[sorted.Count / 2];
    }

    private static string F(double value) => value.ToString("0.0", CultureInfo.InvariantCulture);

    private static string Csv(string value) => "\"" + value.Replace("\"", "\"\"") + "\"";
}
