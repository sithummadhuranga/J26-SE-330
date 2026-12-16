// One tool call the model asked for; the result must quote its id. Signature is opaque data some models need back
// with the call in the next request (Gemini 3: without it HTTP 400, measured 16 Dec 2026); it is never shown or stored.

namespace WoundRag.Core.Chat.Agent;

public sealed record ToolCall(string Id, string Name, string Arguments, string? Signature = null);
