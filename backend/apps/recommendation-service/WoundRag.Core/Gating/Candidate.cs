// A retrieved passage as the gate sees it: its ID, the fields its population clause requires, and, where the author
// confirmed them, the values of those fields it applies to (an ulcer site, neuropathic, stalled).

namespace WoundRag.Core.Gating;

public sealed record Candidate(string ChunkId, IReadOnlyCollection<string> Required,
    IReadOnlyDictionary<string, IReadOnlyCollection<string>>? Allowed = null);
