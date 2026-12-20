// A passage the search returned, with the fields it mentions outside its population clause (null when not loaded).

namespace WoundRag.Core.Chat.Agent;

public sealed record FoundPassage(string ChunkId, string ChunkHash, string Text, IReadOnlyList<string>? MentionedFields = null);
