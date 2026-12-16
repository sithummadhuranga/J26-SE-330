// The models the service may use, by their Generation:Order name (decisions 98, 99): DeepSeek writes and answers,
// Gemini checks and falls back. The chain and the chat engine take them in the configured order; the chat's verifier
// is the other one.

using WoundRag.Core.Generation;

namespace WoundRag.Infrastructure.Generation;

public static class GenerationModels
{
    public const string DeepSeek = "deepseek";
    public const string Gemini = "gemini";

    public const string DeepSeekModel = "deepseek-flash";
    public const string GeminiModel = "gemini-3.8-flash";
    public const string GeminiThinking = "low";

    public static readonly IReadOnlyList<string> Names = [DeepSeek, Gemini];

    // Both adapters are also chat models (IChatModel); the chat engine takes them from the chain in the same order.
    public static IReadOnlyList<ITextGenerator> InOrder(HttpClient http, IReadOnlyList<string> order, string deepSeekKey, string geminiKey, TimeSpan timeout) =>
        [.. order.Select(name => name switch
        {
            DeepSeek => (ITextGenerator)new DeepSeekGenerator(http, DeepSeekModel, deepSeekKey, timeout),
            Gemini => new GeminiGenerator(http, GeminiModel, GeminiThinking, geminiKey, timeout),
            _ => throw new ArgumentException($"unknown model name '{name}'", nameof(order)),
        })];
}
