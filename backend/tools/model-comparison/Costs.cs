// Prices and the cost ceiling (decision 97). Each price names its source and the day it was read; where sources
// disagree or no price was found, the higher figure is used, so the ceiling can only stop a run early, never late.
// Costs in the results are therefore upper-bound estimates, labelled as such.

namespace ModelComparison;

public sealed record Price(decimal InputPerMillion, decimal CacheHitPerMillion, decimal OutputPerMillion, string Basis);

public static class Prices
{
    // Read 13 Dec 2026. Output includes thinking tokens for every model here.
    private static readonly Dictionary<string, Price> ByModel = new(StringComparer.Ordinal)
    {
        // The model page gives US$0.75 / 3.75 (introductory, to 31 Dec 2026); the 1 Dec 2026 release note gives
        // US$4.00 / 20.00 for "standard paid-tier rates" without naming the model. The higher pair is used.
        ["gemini-3.8-flash"] = new(4.00m, 4.00m, 20.00m, "ai.google.dev pricing + release notes, 13 Dec 2026; higher of two published figures"),
        ["gemini-3.5-flash-lite"] = new(0.30m, 0.30m, 2.50m, "ai.google.dev model page, 13 Dec 2026"),
        // Peak-hour rates (off-peak is half).
        ["deepseek-flash"] = new(0.30m, 0.006m, 1.20m, "api-docs.deepseek.com pricing, 13 Dec 2026; peak rates"),
        // Not looked up: Model Studio's price for this model was not verified. The highest price above stands in.
        ["deepseek-v4.1-flash"] = new(4.00m, 4.00m, 20.00m, "UNVERIFIED: upper bound for the ceiling only"),
    };

    public static Price For(string model) =>
        ByModel.TryGetValue(model, out var price) ? price : throw new ArgumentException($"no price recorded for '{model}'; add one before running it", nameof(model));

    public static decimal Cost(string model, int input, int cacheHit, int output, int reasoning)
    {
        var p = For(model);
        return ((input - cacheHit) * p.InputPerMillion + cacheHit * p.CacheHitPerMillion + (output + reasoning) * p.OutputPerMillion) / 1_000_000m;
    }
}

// Stops the run before a call that could take the total past the ceiling.
public sealed class Ledger(decimal ceilingUsd)
{
    // A generous guess for one call: the prompt at 3 characters per token, plus room for thinking and the answer.
    public const int AssumedOutputTokens = 6000;

    public decimal Ceiling => ceilingUsd;

    public decimal Spent { get; private set; }

    public static decimal Estimate(string model, int promptCharacters, int assumedOutputTokens = AssumedOutputTokens) =>
        Prices.Cost(model, promptCharacters / 3 + 1, 0, assumedOutputTokens, 0);

    public bool Allows(decimal estimate) => Spent + estimate <= ceilingUsd;

    public void Add(decimal cost) => Spent += cost;
}
