// One model's reply with what the audit records about it. Detail is a code such as "HTTP 429", never the key or
// the prompt. DeepSeek runs with thinking off; Gemini 3.8 Flash cannot turn it off and runs at its lowest level
// (decision 93): reasoning tokens are recorded, reasoning text is never kept. CachedTokens is what the provider
// reported as served from its prompt cache (0 if it reports none).

namespace WoundRag.Core.Generation;

public sealed record GeneratorReply(
    ReplyStatus Status,
    string? Text = null,
    string? ReportedModel = null,
    int InputTokens = 0,
    int OutputTokens = 0,
    int ReasoningTokens = 0,
    int LatencyMs = 0,
    string? Detail = null,
    bool ReasoningReturned = false,
    int CachedTokens = 0);
