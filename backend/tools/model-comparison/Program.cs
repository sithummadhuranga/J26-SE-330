// Model comparison (Member 3, decision 96). Runs fixture cases through the service's own pipeline up to the prompt,
// sends the same prompt to each setup, and records outcomes, checker verdicts, latency, tokens and upper-bound cost.
//
//   dotnet run --project backend/tools/model-comparison -- --dry-run
//   dotnet run --project backend/tools/model-comparison -- --cases case-01-complete --runs 1
//
// Options: --cases a,b (fixture names; default every valid fixture), --setups a,b (default all), --runs N (default 1),
// --prompt v1[,v2][,v2.1] (each only once approved), --ceiling USD (default WOUNDRAG_COST_CEILING_USD or 5), --deadline S
// (default 20, the service's), --corpus V (default iwgdf-2023.r3), --seed N, --dry-run (no model calls, no keys).
// --chat runs the chat comparison instead (ChatComparison.cs): default cases 01, 06, 09, setups gemini-answers and
// deepseek-answers, --questions q01,q02 (default all ten), --chat-prompt v1[,v2] (default v1).
// --conversation runs the chat v3 test set as scripted conversations instead (ConversationComparison.cs): setups v2, v3
// and v3-no-glossary (the last on the Sinhala and Tamil items only), --items G1,A1 (default all 64).
// Environment: ConnectionStrings__Postgres (rag_svc), GEMINI_API_KEY, DEEPSEEK_API_KEY, DASHSCOPE_API_KEY and
// MODELSTUDIO_WORKSPACE_ID (the baseline). Keys are never printed. Output: research/IT23294202/model-comparison/results/.

using System.Globalization;
using ModelComparison;
using Npgsql;
using WoundRag.Core.Generation;
using WoundRag.Infrastructure.Generation;

var options = Options.Parse(args);
var root = Options.RepoRoot();
var casesFolder = Path.Combine(root, "backend/tests/RecommendationService.Tests/Fixtures/Cases");
var casePaths = options.Cases.Select(c => Path.Combine(casesFolder, c + ".json")).ToList();
foreach (var path in casePaths.Where(p => !File.Exists(p))) throw new FileNotFoundException("no such fixture case", path);

var connection = Environment.GetEnvironmentVariable("ConnectionStrings__Postgres")
    ?? throw new InvalidOperationException("ConnectionStrings__Postgres is not set (connect as rag_svc).");
await using var db = NpgsqlDataSource.Create(connection);
using var http = new HttpClient { Timeout = Timeout.InfiniteTimeSpan };
if (options.Conversation)
{
    await ConversationProgram.RunAsync(options, root, db, casesFolder, http);
    return;
}
var builder = new CasePrompts(db, options.Corpus);
var cases = new List<CasePrompt>();
foreach (var path in casePaths) cases.Add(await builder.BuildAsync(path, CancellationToken.None));

if (options.Chat)
{
    await ChatProgram.RunAsync(options, root, db, cases, http);
    return;
}
var setups = Setups.Create(http, options.Deadline, options.Setups, needKeys: !options.DryRun);
var calls = cases.Count * setups.Count * options.Runs * options.Prompts.Count;
var estimate = (from c in cases from s in setups from p in options.Prompts
                let prompt = c.Prompt(p)
                select Ledger.Estimate(s.Writer.Model, prompt.System.Length + prompt.User.Length) + Ledger.Estimate(s.Checker.Model, prompt.User.Length))
               .Sum() * options.Runs;

Console.WriteLine($"Corpus {options.Corpus}; {cases.Count} cases x {setups.Count} setups x {options.Prompts.Count} prompts x {options.Runs} runs = {calls} writer calls.");
foreach (var c in cases)
    Console.WriteLine($"  {c.Case}: {c.Delivered.Count} passages delivered ({string.Join(", ", c.Sections.Select(s => $"{s.Heading} {s.Passages.Count}"))}); {c.Prompt("v1").User.Length} characters");
Console.WriteLine(string.Create(CultureInfo.InvariantCulture, $"Generous upper-bound estimate US${estimate:0.00}; ceiling US${options.Ceiling:0.00}."));
if (options.DryRun) return;

var ledger = new Ledger(options.Ceiling);
var comparison = new Comparison(ledger);
var runs = new List<RunRecord>();
// Case by case, run by run, both prompts and all setups together: if the ceiling stops the run, what finished is a
// like-for-like comparison of prompts and setups, not all of v1 and none of v2.
var order = from c in cases from run in Enumerable.Range(1, options.Runs) from p in options.Prompts from s in setups select (c, run, p, s);
foreach (var (c, run, p, s) in order)
{
    var record = await comparison.RunAsync(s, c, run, p, CancellationToken.None);
    if (record is null)
    {
        Console.WriteLine(string.Create(CultureInfo.InvariantCulture, $"Stopped: the next call could pass the ceiling (spent US${ledger.Spent:0.0000})."));
        break;
    }
    runs.Add(record);
    Console.WriteLine(string.Create(CultureInfo.InvariantCulture,
        $"  {p} {c.Case} {s.Name} #{run}: {record.Outcome}{(record.Problem is null ? "" : $" ({record.Problem})")}{(record.Detail is null ? "" : $" [{record.Detail}]")}, "
        + $"{record.StatementsPerSection.Values.Sum()} statements, {record.LatencyMs} ms, thinking {record.ReasoningTokens}; checker {record.CheckerOutcome}"
        + $"{(record.CheckerProblem is null ? "" : $" ({record.CheckerProblem})")}; shown {record.FinalMode}; spent US${ledger.Spent:0.0000}"));
}

var folder = Path.Combine(root, "research/IT23294202/model-comparison/results", DateTime.UtcNow.ToString("yyyyMMdd-HHmmss", CultureInfo.InvariantCulture));
await Reports.WriteAsync(folder, runs, cases, ledger, options.Seed, CancellationToken.None);
Console.WriteLine($"Results: {folder}");

namespace ModelComparison
{
    internal sealed record Options(IReadOnlyList<string> Cases, IReadOnlyList<string> Setups, int Runs, IReadOnlyList<string> Prompts,
        decimal Ceiling, TimeSpan Deadline, string Corpus, int Seed, bool DryRun, bool Chat = false, IReadOnlyList<string>? Questions = null,
        IReadOnlyList<string>? ChatPrompts = null, bool Conversation = false, IReadOnlyList<string>? Items = null)
    {
        // The chat comparison's cases: complete with mild infection and pulses present, severe infection, PAD with pulses absent.
        public static readonly string[] DefaultChatCases = ["case-01-complete", "case-06-severe-infection", "case-09-pad-pulses-absent"];

        // Every fixture that passes the request contract; case-05 and case-08 are invalid on purpose.
        public static readonly string[] DefaultCases =
            ["case-01-complete", "case-02-pulses-missing", "case-03-stalled", "case-04-pipeline-changed", "case-06-severe-infection",
             "case-07-probe-to-bone", "case-09-pad-pulses-absent"];

        public static Options Parse(string[] args)
        {
            var values = new Dictionary<string, string>(StringComparer.Ordinal);
            var dryRun = false;
            var chat = false;
            var conversation = false;
            for (var i = 0; i < args.Length; i++)
            {
                if (args[i] == "--dry-run") { dryRun = true; continue; }
                if (args[i] == "--chat") { chat = true; continue; }
                if (args[i] == "--conversation") { conversation = true; continue; }
                if (!args[i].StartsWith("--", StringComparison.Ordinal) || i + 1 >= args.Length)
                    throw new ArgumentException($"unexpected argument '{args[i]}'");
                values[args[i][2..]] = args[++i];
            }
            string[] List(string key, string[] fallback) =>
                values.TryGetValue(key, out var v) ? v.Split(',', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries) : fallback;
            var ceiling = values.TryGetValue("ceiling", out var c) ? c : Environment.GetEnvironmentVariable("WOUNDRAG_COST_CEILING_USD") ?? "5";
            return new Options(List("cases", chat ? DefaultChatCases : DefaultCases),
                List("setups", conversation ? [.. ConversationSetups.Names] : chat ? [.. ChatProgram.SetupNames] : [.. ModelComparison.Setups.Names]),
                int.Parse(values.GetValueOrDefault("runs", "1"), CultureInfo.InvariantCulture), List("prompt", ["v1"]),
                decimal.Parse(ceiling, CultureInfo.InvariantCulture),
                TimeSpan.FromSeconds(double.Parse(values.GetValueOrDefault("deadline", "20"), CultureInfo.InvariantCulture)),
                values.GetValueOrDefault("corpus", "iwgdf-2023.r3"),
                int.Parse(values.GetValueOrDefault("seed", "20261213"), CultureInfo.InvariantCulture), dryRun, chat,
                List("questions", [.. ChatQuestions.All.Select(q => q.Id)]), List("chat-prompt", [ChatPromptVersions.V1]), conversation,
                values.ContainsKey("items") ? List("items", []) : null);
        }

        public static string RepoRoot()
        {
            for (var dir = new DirectoryInfo(AppContext.BaseDirectory); dir is not null; dir = dir.Parent)
                if (File.Exists(Path.Combine(dir.FullName, "MelaninWoundCdss.slnx"))) return dir.FullName;
            throw new InvalidOperationException("repository root (MelaninWoundCdss.slnx) not found above the tool");
        }
    }

    // The setups of decision 96. Each writer is checked by the other family (decision 92).
    internal static class Setups
    {
        public const string Baseline = "baseline-deepseek-v4.1";
        public const string Gemini38 = "gemini-3.8-flash-low";
        public const string Gemini35Lite = "gemini-3.5-flash-lite-minimal";
        public const string DeepSeekFlash = "deepseek-flash";

        public static readonly string[] Names = [Baseline, Gemini38, Gemini35Lite, DeepSeekFlash];

        public static IReadOnlyList<Setup> Create(HttpClient http, TimeSpan deadline, IReadOnlyList<string> names, bool needKeys)
        {
            string Key(string name) => Environment.GetEnvironmentVariable(name) is { Length: > 0 } v ? v
                : needKeys ? throw new InvalidOperationException($"{name} is not set (load ~/.config/woundrag/secrets.env).") : "dry-run";

            ITextGenerator Gemini(string model, string level) => new GeminiGenerator(http, model, level, Key("GEMINI_API_KEY"), deadline);
            // As a checker Gemini answers in schema-enforced JSON through IVerdictModel (option A, 14 Dec 2026).
            ITextGenerator GeminiChecker() => Gemini("gemini-3.8-flash", "low");
            ITextGenerator DeepSeek() => new DeepSeekGenerator(http, "deepseek-flash", Key("DEEPSEEK_API_KEY"), deadline);

            return [.. names.Select(name => name switch
            {
                Baseline => new Setup(name, ModelStudioGenerator.InOrder(http, [ModelStudioGenerator.DeepSeekName], Key("DASHSCOPE_API_KEY"),
                    Environment.GetEnvironmentVariable("MODELSTUDIO_WORKSPACE_ID") ?? "dry-run", deadline)[0], GeminiChecker(), "off"),
                Gemini38 => new Setup(name, Gemini("gemini-3.8-flash", "low"), DeepSeek(), "low"),
                Gemini35Lite => new Setup(name, Gemini("gemini-3.5-flash-lite", "minimal"), DeepSeek(), "minimal"),
                DeepSeekFlash => new Setup(name, DeepSeek(), GeminiChecker(), "off"),
                _ => throw new ArgumentException($"unknown setup '{name}'; known: {string.Join(", ", Names)}"),
            })];
        }
    }
}
