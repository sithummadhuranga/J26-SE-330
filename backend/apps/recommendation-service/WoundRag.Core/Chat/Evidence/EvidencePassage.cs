// A citable passage with its stored chunk_hash. MentionedFields are the fields its text names outside the population
// clause (they never gate); chat v3 uses them for the depends-on notice. Null when not loaded.

namespace WoundRag.Core.Chat.Evidence;

public sealed record EvidencePassage(string Tag, string ChunkId, string ChunkHash, string Text, IReadOnlyList<string>? MentionedFields = null);
