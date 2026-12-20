// Test doubles for chat v3: a checker that offers chat v3's structured verdicts (IReplyVerdictModel), as Gemini
// does, and records each call's talk flag and prompt. No network.

using WoundRag.Core.Chat.Agent;
using WoundRag.Core.Generation;

namespace RecommendationService.Tests.Core.Chat;

internal sealed class ScriptedReplyVerdictModel(params ChatReply[] replies) : IChatModel, IReplyVerdictModel
{
    private readonly Queue<ChatReply> _replies = new(replies);

    public string Provider { get; init; } = "reply-verdict-provider";
    public string Model { get; init; } = "reply-verdict-model";
    public List<(bool WithTalk, PromptText Prompt)> Asked { get; } = [];

    public Task<ChatReply> CompleteAsync(IReadOnlyList<ChatMessage> messages, IReadOnlyList<ToolDefinition> tools, CancellationToken ct) =>
        throw new InvalidOperationException("a reply-verdict model was asked as a plain chat model");

    public Task<ChatReply> ReplyVerdictsAsync(PromptText prompt, bool withTalk, CancellationToken ct)
    {
        Asked.Add((withTalk, prompt));
        return Task.FromResult(_replies.Dequeue());
    }
}
