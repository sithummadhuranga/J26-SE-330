// The verdict on one candidate: the required fields not observed (or not precise enough), in gate order, and the
// fields whose recorded value it does not apply to.

namespace WoundRag.Core.Gating;

public sealed record GateDecision(string ChunkId, bool Admissible, IReadOnlyList<string> MissingFields, IReadOnlyList<string> NotApplicableFields)
{
    public GateDecision(string chunkId, bool admissible, IReadOnlyList<string> missingFields) : this(chunkId, admissible, missingFields, []) { }
}
