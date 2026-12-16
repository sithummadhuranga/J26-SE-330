// Which models write the prose, in order, and how long each attempt may take (decisions 98, 99: DeepSeek, then
// Gemini). The keys come only from the environment; without them every answer is extractive (decision 39). Both keys
// or neither: one model alone would leave the chat without its independent verifier. ToString never prints a key.

using System.Globalization;
using System.Text;
using Microsoft.Extensions.Configuration;
using WoundRag.Core.Generation;
using WoundRag.Infrastructure.Generation;

namespace RecommendationService.Configuration;

public sealed record GenerationSettings(IReadOnlyList<string> Order, TimeSpan AttemptTimeout, string? DeepSeekApiKey, string? GeminiApiKey)
{
    public const string OrderKey = "Generation:Order";
    public const string AttemptTimeoutKey = "Generation:AttemptTimeoutSeconds";
    public const string DeepSeekKeyName = "DEEPSEEK_API_KEY";
    public const string GeminiKeyName = "GEMINI_API_KEY";

    // Member 4's orchestrator gives each call 60 s (Rag:AttemptTimeoutSeconds); every model attempt must fit inside it.
    public const int OrchestratorCallSeconds = 60;

    public bool HasKeys => DeepSeekApiKey is not null && GeminiApiKey is not null;

    public static GenerationSettings From(IConfiguration config)
    {
        var order = (config[OrderKey] ?? "").Split(',', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries);
        if (order.Length is 0 or > GenerationChain.MaxAttempts || order.Distinct().Count() != order.Length
            || order.Any(name => !GenerationModels.Names.Contains(name)))
            throw new InvalidOperationException(
                $"{OrderKey} must name one or two of {string.Join(", ", GenerationModels.Names)}, each once.");

        if (!double.TryParse(config[AttemptTimeoutKey], NumberStyles.Float, CultureInfo.InvariantCulture, out var seconds)
            || seconds <= 0 || order.Length * seconds >= OrchestratorCallSeconds)
            throw new InvalidOperationException(
                $"{AttemptTimeoutKey} must be a positive number of seconds, and {order.Length} attempts of it must stay under the orchestrator's {OrchestratorCallSeconds} s per call.");

        var deepSeek = Optional(config, DeepSeekKeyName);
        var gemini = Optional(config, GeminiKeyName);
        if ((deepSeek is null) != (gemini is null))
            throw new InvalidOperationException($"{(deepSeek is null ? DeepSeekKeyName : GeminiKeyName)} is not set; set both model keys or neither.");

        return new GenerationSettings(order, TimeSpan.FromSeconds(seconds), deepSeek, gemini);
    }

    private static string? Optional(IConfiguration config, string key) => string.IsNullOrWhiteSpace(config[key]) ? null : config[key]!.Trim();

    private bool PrintMembers(StringBuilder builder)
    {
        builder.Append($"Order = {string.Join(",", Order)}, AttemptTimeout = {AttemptTimeout}, HasKeys = {HasKeys}");
        return true;
    }
}
