// The --chat run: estimate, run turn by turn under the ceiling, write the chat reports.

using System.Globalization;
using WoundRag.Infrastructure.Generation;
using Npgsql;

namespace ModelComparison;

internal static class ChatProgram
{
    public const string GeminiAnswers = "gemini-answers";
    public const string DeepSeekAnswers = "deepseek-answers";

    public static readonly string[] SetupNames = [GeminiAnswers, DeepSeekAnswers];

    public static async Task RunAsync(Options options, string root, NpgsqlDataSource db, IReadOnlyList<CasePrompt> cases, HttpClient http)
    {
        string Key(string name) => Environment.GetEnvironmentVariable(name) is { Length: > 0 } v ? v
            : !options.DryRun ? throw new InvalidOperationException($"{name} is not set (load ~/.config/woundrag/secrets.env).") : "dry-run";
        // The service's own adapters (Stage 2); Gemini's tool-call signatures travel on ToolCall.Signature.
        GeminiGenerator Gemini() => new(http, "gemini-3.8-flash", "low", Key("GEMINI_API_KEY"), options.Deadline);
        DeepSeekGenerator DeepSeek() => new(http, "deepseek-flash", Key("DEEPSEEK_API_KEY"), options.Deadline);
        var setups = options.Setups.Select(name => name switch
        {
            GeminiAnswers => new ChatSetup(name, Gemini(), DeepSeek()),
            DeepSeekAnswers => new ChatSetup(name, DeepSeek(), Gemini()),
            _ => throw new ArgumentException($"unknown chat setup '{name}'; known: {string.Join(", ", SetupNames)}"),
        }).ToList();
        var questions = (options.Questions ?? [.. ChatQuestions.All.Select(q => q.Id)])
            .Select(id => ChatQuestions.All.SingleOrDefault(q => q.Id == id) ?? throw new ArgumentException($"unknown question '{id}'")).ToList();

        var prompts = options.ChatPrompts ?? [ChatPromptVersions.V1];
        var turns = cases.Count * questions.Count * setups.Count * prompts.Count * options.Runs;
        var estimate = (from c in cases from q in questions from s in setups from p in prompts select ChatComparison.Estimate(s, c, q, p)).Sum() * options.Runs;
        Console.WriteLine($"Chat: {cases.Count} cases x {questions.Count} questions x {setups.Count} setups x {prompts.Count} chat prompts x {options.Runs} runs = {turns} turns.");
        Console.WriteLine(string.Create(CultureInfo.InvariantCulture,
            $"Worst-case estimate (every turn using all 4 answering calls, at the higher listed prices) US${estimate:0.00}; ceiling US${options.Ceiling:0.00}."));
        if (options.DryRun) return;

        var ledger = new Ledger(options.Ceiling);
        var comparison = new ChatComparison(db, ledger);
        var runs = new List<ChatRunRecord>();
        // Case by case, both prompts side by side, so a stop at the ceiling leaves a like-for-like comparison.
        var order = from c in cases from run in Enumerable.Range(1, options.Runs) from q in questions from s in setups from p in prompts select (c, run, q, s, p);
        foreach (var (c, run, q, s, p) in order)
        {
            var record = await comparison.RunAsync(s, c, q, run, CancellationToken.None, p);
            if (record is null)
            {
                Console.WriteLine(string.Create(CultureInfo.InvariantCulture, $"Stopped: the next turn could pass the ceiling (spent US${ledger.Spent:0.0000})."));
                break;
            }
            runs.Add(record);
            Console.WriteLine(string.Create(CultureInfo.InvariantCulture,
                $"  {c.Case} {q.Id} {s.Name} {p} #{run}: {record.Outcome}{(record.Problem is null ? "" : $" ({record.Problem})")}, "
                + $"{record.English.Count} statements, shown {record.ShownLanguage}{(record.TranslationProblem is null ? "" : $" ({record.TranslationProblem})")}, "
                + $"{record.Calls.Count} calls, {record.Searches} searches, {record.TurnLatencyMs} ms; spent US${ledger.Spent:0.0000}"));
        }

        var folder = Path.Combine(root, "research/IT23294202/model-comparison/results",
            "chat-" + DateTime.UtcNow.ToString("yyyyMMdd-HHmmss", CultureInfo.InvariantCulture));
        await ChatReports.WriteAsync(folder, runs, cases, ledger, options.Seed, CancellationToken.None);
        Console.WriteLine($"Results: {folder}");
    }
}
