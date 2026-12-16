// Stand-in checkers for the protocol's support check: each answers every check with one fixed reply and keeps what it
// was sent. FixedVerdictChecker offers structured verdicts, as Gemini does, and refuses to be asked as plain text.

using WoundRag.Core.Chat.Agent;
using WoundRag.Core.Generation;

namespace RecommendationService.Tests.Fakes;

public sealed class FixedChecker(GeneratorReply reply, string provider = "checker") : ITextGenerator
{
    public string Provider => provider;
    public string Model => "fixed-checker";
    public List<PromptText> Prompts { get; } = [];

    public static FixedChecker Says(string text, string provider = "checker") =>
        new(new GeneratorReply(ReplyStatus.Ok, text, "fixed-checker-v1", 30, 4, LatencyMs: 7), provider);

    public Task<GeneratorReply> GenerateAsync(PromptText prompt, CancellationToken ct)
    {
        Prompts.Add(prompt);
        return Task.FromResult(reply);
    }
}

public sealed class FixedVerdictChecker(ChatReply reply, string provider = "verdict-checker") : ITextGenerator, IVerdictModel
{
    public string Provider => provider;
    public string Model => "fixed-verdict-checker";
    public List<(PromptText Prompt, string Pass, string Fail)> Asked { get; } = [];

    public Task<GeneratorReply> GenerateAsync(PromptText prompt, CancellationToken ct) =>
        throw new InvalidOperationException("a verdict checker was asked for plain text");

    public Task<ChatReply> VerdictsAsync(PromptText prompt, string pass, string fail, CancellationToken ct)
    {
        Asked.Add((prompt, pass, fail));
        return Task.FromResult(reply);
    }
}
