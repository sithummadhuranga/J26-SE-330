// The --conversation run (R3): estimate, run item by item under the ceiling, write the conversation reports.
// Setups: v2, v3, v3.1 and v3.2 on every item, v3-no-glossary on the Sinhala and Tamil items; DeepSeek answers, Gemini checks.

using System.Globalization;
using Npgsql;
using WoundRag.Core.Chat.Checks;
using WoundRag.Core.Chat.Prompts;
using WoundRag.Infrastructure.Generation;

namespace ModelComparison;

internal static class ConversationProgram
{
    public static async Task RunAsync(Options options, string root, NpgsqlDataSource db, string casesFolder, HttpClient http)
    {
        string Key(string name) => Environment.GetEnvironmentVariable(name) is { Length: > 0 } v ? v
            : !options.DryRun ? throw new InvalidOperationException($"{name} is not set (load ~/.config/woundrag/secrets.env).") : "dry-run";
        // The service's adapters and settings (decision 99): DeepSeek answers with thinking disabled, Gemini checks at low thinking.
        DeepSeekGenerator DeepSeek() => new(http, "deepseek-flash", Key("DEEPSEEK_API_KEY"), options.Deadline);
        GeminiGenerator Gemini() => new(http, "gemini-3.8-flash", "low", Key("GEMINI_API_KEY"), options.Deadline);
        var setups = options.Setups.Select(name => name switch
        {
            ConversationSetups.V2 => new ConversationSetup(name, ConversationSetups.V2, DeepSeek(), Gemini()),
            ConversationSetups.V3 => new ConversationSetup(name, ConversationSetups.V3, DeepSeek(), Gemini(), Instructions: ConversationPrompt.InstructionsV3,
                CheckInstructions: ReplyVerification.InstructionsV3),
            ConversationSetups.V31 => new ConversationSetup(name, ConversationSetups.V3, DeepSeek(), Gemini(), CheckInstructions: ReplyVerification.InstructionsV3),
            ConversationSetups.V32 => new ConversationSetup(name, ConversationSetups.V3, DeepSeek(), Gemini()),
            ConversationSetups.V3NoGlossary => new ConversationSetup(name, ConversationSetups.V3, DeepSeek(), Gemini(), Glossary: false,
                Instructions: ConversationPrompt.InstructionsV3, CheckInstructions: ReplyVerification.InstructionsV3),
            _ => throw new ArgumentException($"unknown conversation setup '{name}'; known: {string.Join(", ", ConversationSetups.Names)}"),
        }).ToList();
        var items = (options.Items ?? [.. ChatTestSet.All.Select(i => i.Id)])
            .Select(id => ChatTestSet.All.SingleOrDefault(i => i.Id == id) ?? throw new ArgumentException($"unknown test item '{id}'")).ToList();

        var builder = new CasePrompts(db, options.Corpus);
        var cases = new Dictionary<string, CasePrompt>(StringComparer.Ordinal);
        foreach (var name in items.Select(i => i.Case).Distinct(StringComparer.Ordinal))
            cases[name] = await builder.BuildAsync(Path.Combine(casesFolder, name + ".json"), CancellationToken.None);

        var plan = (from item in items from s in setups where ConversationSetups.Runs(s.Name, item) select (item, s)).ToList();
        var turns = plan.Sum(p => p.item.Before.Count + 1);
        var estimate = plan.Sum(p => ConversationComparison.Estimate(p.s, cases[p.item.Case], p.item));
        Console.WriteLine($"Conversation: {items.Count} items, {setups.Count} setups ({string.Join(", ", setups.Select(s => s.Name))}): {plan.Count} conversations, {turns} turns.");
        foreach (var c in cases.Values) Console.WriteLine($"  {c.Case}: {c.Delivered.Count} passages delivered; observed {string.Join(", ", c.Session!.Observed)}");
        Console.WriteLine(string.Create(CultureInfo.InvariantCulture,
            $"Worst-case estimate (every turn using all 4 answering calls, at the higher listed prices) US${estimate:0.00}; ceiling US${options.Ceiling:0.00}."));
        if (options.DryRun) return;

        var ledger = new Ledger(options.Ceiling);
        var comparison = new ConversationComparison(db, ledger);
        var runs = new List<ConversationTurnRecord>();
        // Item by item, every setup together, so a stop at the ceiling leaves a like-for-like comparison.
        foreach (var (item, s) in plan)
        {
            var records = await comparison.RunAsync(s, cases[item.Case], item, CancellationToken.None);
            if (records is null)
            {
                Console.WriteLine(string.Create(CultureInfo.InvariantCulture, $"Stopped: the next turn could pass the ceiling (spent US${ledger.Spent:0.0000})."));
                break;
            }
            runs.AddRange(records);
            var last = records[^1];
            Console.WriteLine(string.Create(CultureInfo.InvariantCulture,
                $"  {item.Id} {s.Name}: {last.Type}{(last.Reason is null ? "" : $"/{last.Reason}")}{(last.Problem is null ? "" : $" ({last.Problem})")}, "
                + $"{(ConversationScoring.TypeCorrect(item, last) ? "type ok" : "type WRONG")}, {last.English.Count} points, dropped {last.Dropped.Count}, "
                + $"talk {(last.TalkReplaced ? "replaced" : "kept")}, shown {last.ShownLanguage}, gate {records.Sum(r => r.GateViolations)}, "
                + $"{last.TurnLatencyMs} ms; spent US${ledger.Spent:0.0000}"));
        }

        var folder = Path.Combine(root, "research/IT23294202/model-comparison/results",
            "conversation-" + DateTime.UtcNow.ToString("yyyyMMdd-HHmmss", CultureInfo.InvariantCulture));
        await ConversationReports.WriteAsync(folder, runs, [.. cases.Values], ledger, options.Seed, CancellationToken.None);
        Console.WriteLine($"Results: {folder}");
    }
}
