// A loaded chat session: the answer it started from, what the chat may use from it (observed fields and their
// values, rag/0012), its evidence and its turns.

using WoundRag.Core.Chat;
using WoundRag.Core.Chat.Evidence;

namespace WoundRag.Infrastructure.Chat;

public sealed record ChatSession(Guid SessionId, Guid RequestId, Guid CaseId, int Revision, string CorpusVersion, string Findings,
    IReadOnlyList<string> Observed, IReadOnlyList<string> Withheld, IReadOnlyList<SessionPassage> Evidence, IReadOnlyList<StoredTurn> Turns,
    IReadOnlyDictionary<string, string>? Values = null)
{
    public EvidencePack Pack() => new(Evidence.Select(e => e.Passage));

    // Chat v3 shows the model its earlier talk, point kinds and refusal reasons; a turn stored before chat v3 has none.
    public IReadOnlyList<PastTurn> History() => [.. Turns.Select(t => new PastTurn(t.Question, t.Outcome, t.English, t.Talk, t.Kinds, t.Reason))];
}
