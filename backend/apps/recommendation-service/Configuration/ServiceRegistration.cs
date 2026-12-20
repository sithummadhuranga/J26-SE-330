// The service's object graph: one data source over the configured database, the clock (tests replace it), the
// repositories over that data source, the generation chain over one pooled HTTP client, and the confirmed placement.

using Microsoft.Extensions.DependencyInjection.Extensions;
using Npgsql;
using RecommendationService.Chat;
using RecommendationService.Contract;
using RecommendationService.Recommendations;
using WoundRag.Core.Chat;
using WoundRag.Core.Chat.Agent;
using WoundRag.Core.Generation;
using WoundRag.Infrastructure.Chat;
using WoundRag.Infrastructure.Composition;
using WoundRag.Infrastructure.Corpus;
using WoundRag.Infrastructure.Figures;
using WoundRag.Infrastructure.Generation;
using WoundRag.Infrastructure.Requests;
using WoundRag.Infrastructure.Retrieval;

namespace RecommendationService.Configuration;

public static class ServiceRegistration
{
    public const string GenerationClient = "generation";

    public static IServiceCollection AddRecommendationService(this IServiceCollection services, RecommendationSettings settings)
    {
        services.AddSingleton(settings);
        services.AddSingleton(_ => NpgsqlDataSource.Create(settings.ConnectionString));
        services.TryAddSingleton(TimeProvider.System);
        services.AddSingleton<ICorpusRepository, PostgresCorpusRepository>();
        services.AddSingleton<IGuidelineRetrieval, PostgresGuidelineRetrieval>();
        services.AddSingleton<IRerankScoreRepository, PostgresRerankScoreRepository>();
        services.AddSingleton<CaseRetrievalService>();

        // The chain lives for the whole process, so its client is long-lived; the pooled lifetime still picks up DNS changes.
        services.AddHttpClient(GenerationClient)
            .ConfigurePrimaryHttpMessageHandler(() => new SocketsHttpHandler { PooledConnectionLifetime = TimeSpan.FromMinutes(5) })
            .SetHandlerLifetime(Timeout.InfiniteTimeSpan);
        services.AddSingleton(sp => new GenerationChain(Generators(sp, settings.Generation)));
        // The protocol's support check uses the same models: the one that did not write checks (decision 94).
        services.AddSingleton(sp => new ProtocolCheck(sp.GetRequiredService<GenerationChain>().Generators, settings.Generation.ProtocolCheck));

        // Only a confirmed placement for the served version is used; anything else stops start-up (decision 37).
        var placement = SectionPlacementFile.Load();
        if (placement.WhyNotUsable(settings.CorpusVersion) is { } reason)
            throw new InvalidOperationException($"Cannot answer from {settings.CorpusVersion}: {reason}.");
        services.AddSingleton(placement);
        services.AddSingleton<IPassageRepository, PostgresPassageRepository>();
        services.AddSingleton<IFigureRepository, PostgresFigureRepository>();
        services.AddSingleton<ProtocolService>();

        // One reader and one check for the process: each holds its schema, loaded once at start-up.
        services.AddSingleton(_ => RequestReader.FromOutputDirectory());
        services.AddSingleton(_ => ResponseCheck.FromOutputDirectory());
        services.AddSingleton<IRequestRepository, PostgresRequestRepository>();
        services.AddSingleton<RecommendationUseCase>();

        // The follow-up chat (chat v3 since R4): the same models, in the same order; a model of the other family checks
        // (decision 99), and no model answers when none is left to check it (decision 103).
        services.AddSingleton<IChatRepository, PostgresChatRepository>();
        services.AddSingleton(sp => new ConversationEngine([.. sp.GetRequiredService<GenerationChain>().Generators.OfType<IChatModel>()]));
        services.AddSingleton(_ => new ChatRequestReader(ChatContract.FromOutputDirectory()));
        services.AddSingleton<ChatUseCase>();
        return services;
    }

    private static IReadOnlyList<ITextGenerator> Generators(IServiceProvider services, GenerationSettings generation) =>
        !generation.HasKeys
            ? []
            : GenerationModels.InOrder(services.GetRequiredService<IHttpClientFactory>().CreateClient(GenerationClient),
                generation.Order, generation.DeepSeekApiKey!, generation.GeminiApiKey!, generation.AttemptTimeout);
}
