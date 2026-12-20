// A checker that can return chat v3's verdicts (a talk verdict and one verdict per point) in a fixed structure, as
// Gemini does with schema-enforced JSON (decision 100; the same reason as IVerdictModel). The adapter rewrites the
// structure into the exact lines ReplyVerification.Read reads, so anything malformed still blocks.

using WoundRag.Core.Generation;

namespace WoundRag.Core.Chat.Agent;

public interface IReplyVerdictModel
{
    // withTalk says whether the prompt carries a TALK line, so whether a talk verdict is expected.
    Task<ChatReply> ReplyVerdictsAsync(PromptText prompt, bool withTalk, CancellationToken ct);
}
