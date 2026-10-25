// Retrieval through Phase A's Retriever, unchanged: the rerank and verify steps run it offline, so the service sees
// exactly the candidates that were scored. Each hit carries its value rules for the gate.

using System.Text.Json;
using Npgsql;
using WoundRag.Core.Retrieval;

namespace WoundRag.Infrastructure.Retrieval;

public sealed class PostgresGuidelineRetrieval(NpgsqlDataSource db) : IGuidelineRetrieval
{
    public async Task<QuerySearch> SearchAsync(CorpusInfo corpus, StoredQuery query, CancellationToken ct)
    {
        await using var conn = await db.OpenConnectionAsync(ct);
        var result = await Retriever.SearchAsync(conn, corpus, query.Text, query.Filter, ct);
        return new QuerySearch(query, result.QueryKey, result.VectorFound,
            [.. result.Candidates.Select(c => new RetrievalHit(c.ChunkId, c.ChunkHash, c.ChunkType, c.ReqPrerequisites, c.RrfRank, Rules(c.ReqValues)))]);
    }

    // A recommendation's value rules (decision 88); null when it has none, as every chunk before r3.
    internal static IReadOnlyDictionary<string, IReadOnlyCollection<string>>? Rules(string json)
    {
        var rules = JsonSerializer.Deserialize<Dictionary<string, string[]>>(json)!;
        return rules.Count == 0 ? null : rules.ToDictionary(r => r.Key, r => (IReadOnlyCollection<string>)r.Value, StringComparer.Ordinal);
    }
}
