// One fixture case through the service's own steps, up to the prompt: contract check, trajectory, Obs(x), stored
// queries, retrieval, the gate, stored rerank order, confirmed section placement, tags, findings line (ProtocolService
// up to the model call). Every model in a comparison therefore gets exactly the passages the service would deliver.

using Npgsql;
using RecommendationService.Contract;
using RecommendationService.Recommendations;
using WoundRag.Core.Composition;
using WoundRag.Core.Gating;
using WoundRag.Core.Generation;
using WoundRag.Infrastructure;
using WoundRag.Core.Retrieval;
using WoundRag.Infrastructure.Composition;
using WoundRag.Infrastructure.Corpus;
using WoundRag.Infrastructure.Retrieval;

namespace ModelComparison;

// Session is what a follow-up chat on this case's answer would hold (AnswerRecord's ChatContext and citations); null
// in tests that only need the protocol prompt.
public sealed record CasePrompt(string Case, string Findings, IReadOnlyList<DeliveredPassage> Delivered, IReadOnlyList<PromptSection> Sections,
    ChatSessionContext? Session = null)
{
    public IReadOnlySet<string> Tags => Delivered.Select(d => d.Tag).ToHashSet(StringComparer.Ordinal);

    public IReadOnlyDictionary<string, string> TextByTag => Delivered.ToDictionary(d => d.Tag, d => d.Passage.Text, StringComparer.Ordinal);

    public PromptText Prompt(string version) => version switch
    {
        "v1" => PromptV1Baseline.Build(Findings, Sections),
        "v2" => PromptV2Draft.Build(Findings, Sections),
        "v2.1" => PromptV2Draft.BuildV21(Findings, Sections),
        _ => throw new ArgumentException($"unknown prompt version '{version}'", nameof(version)),
    };
}

public sealed record ChatSessionContext(CorpusInfo Corpus, IReadOnlyList<string> Observed, IReadOnlyList<string> Withheld,
    IReadOnlyDictionary<string, string>? Values);

public sealed class CasePrompts(NpgsqlDataSource db, string corpusVersion)
{
    public async Task<CasePrompt> BuildAsync(string casePath, CancellationToken ct)
    {
        var read = RequestReader.FromOutputDirectory().Read(await File.ReadAllTextAsync(casePath, ct));
        if (read.Problems.Count > 0)
            throw new InvalidDataException($"{Path.GetFileName(casePath)} fails the request contract: {string.Join("; ", read.Problems.Select(p => $"{p.Path} {p.Problem}"))}");
        var input = read.Case!;

        var corpus = new PostgresCorpusRepository(db);
        var frozen = await corpus.LoadFrozenAsync(corpusVersion, ct) ?? throw new InvalidOperationException($"{corpusVersion} is not stored or not frozen");
        var placement = SectionPlacementFile.Load();
        if (placement.WhyNotUsable(corpusVersion) is { } reason) throw new InvalidOperationException(reason);

        var retrieval = new CaseRetrievalService(corpus, new PostgresGuidelineRetrieval(db), new PostgresRerankScoreRepository(db));
        var outcome = await retrieval.RunAsync(frozen, input, ct);
        var ids = outcome.Queries.SelectMany(q => q.Rerank.ChunkIds).Distinct(StringComparer.Ordinal).ToList();
        var stored = await new PostgresPassageRepository(db).PassagesAsync(corpusVersion, ids, ct);
        var delivered = Delivery.Deliver(outcome, stored, placement);
        var findings = FindingsSummary.Build(QuerySlots.For(input.Clinical, outcome.Trajectory), frozen.StalledRule);
        // As AnswerRecord stores it for the chat: gateable observed fields, the refused fields, the values.
        var session = new ChatSessionContext(frozen.Info, [.. GateFields.Gateable.Where(outcome.Observed.Contains)],
            [.. outcome.Gate.Refusals.Select(r => r.MissingField)], outcome.Values);
        return new CasePrompt(Path.GetFileNameWithoutExtension(casePath), findings, delivered, Delivery.PromptSections(delivered), session);
    }
}
