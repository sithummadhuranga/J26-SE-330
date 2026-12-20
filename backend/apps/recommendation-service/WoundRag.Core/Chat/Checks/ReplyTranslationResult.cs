// A chat v3 translation that passed the structure check: the translated talk (null when none was sent) and points in
// the English order. Problem says why the structure check refused it.

using WoundRag.Core.Generation;

namespace WoundRag.Core.Chat.Checks;

public sealed record ReplyTranslationResult(string? Talk, IReadOnlyList<AnswerItem> Points, string? Problem);
