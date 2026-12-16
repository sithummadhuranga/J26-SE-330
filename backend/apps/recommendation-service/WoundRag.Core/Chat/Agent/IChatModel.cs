// A chat model behind an HTTP adapter (Infrastructure's DeepSeekGenerator, GeminiGenerator). Failures come back as a
// status, never as an exception, so the engine can decide between the next model and a block.

namespace WoundRag.Core.Chat.Agent;

// A chat model, e.g. DeepSeek Flash or Gemini 3.8 Flash.
public interface IChatModel
{
    string Provider { get; }

    string Model { get; }

    Task<ChatReply> CompleteAsync(IReadOnlyList<ChatMessage> messages, IReadOnlyList<ToolDefinition> tools, CancellationToken ct);
}
