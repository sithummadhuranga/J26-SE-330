// A model that can return a checker's verdicts in a fixed structure. Gemini answers the line format "1 SUPPORTED" as
// "1. SUPPORTED" (measured 13 Dec 2026), so it is asked for schema-enforced JSON instead and its adapter rewrites the
// items into the exact verdict lines (the author's decision of 14 Dec 2026, option A). The readers that judge the
// lines (AnswerVerification.ReadSupport, ReadEquivalence) are unchanged: anything malformed still blocks.

using WoundRag.Core.Generation;

namespace WoundRag.Core.Chat.Agent;

public interface IVerdictModel
{
    // prompt is the check's own prompt; pass and fail are its two verdict words, e.g. SUPPORTED and UNSUPPORTED.
    Task<ChatReply> VerdictsAsync(PromptText prompt, string pass, string fail, CancellationToken ct);
}
