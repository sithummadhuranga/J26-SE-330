// The service's object graph, built without a web host and without opening a database connection.

using Microsoft.Extensions.DependencyInjection;
using Npgsql;
using RecommendationService.Configuration;
using RecommendationService.Contract;
using RecommendationService.Recommendations;
using WoundRag.Core.Composition;
using WoundRag.Core.Generation;
using WoundRag.Infrastructure.Corpus;
using WoundRag.Infrastructure.Generation;
using WoundRag.Infrastructure.Requests;
using WoundRag.Infrastructure.Retrieval;

namespace RecommendationService.Tests.Service;

public class ServiceRegistrationTests
{
    private static readonly GenerationSettings NoKeys = new(["deepseek", "gemini"], TimeSpan.FromSeconds(18), true, null, null);

    private static readonly RecommendationSettings Settings = new("Host=db;Database=cdss;Username=rag_svc", "iwgdf-2023.r3", NoKeys);

    [Fact]
    public void One_data_source_serves_the_configured_database()
    {
        using var services = new ServiceCollection().AddRecommendationService(Settings).BuildServiceProvider();
        var dataSource = services.GetRequiredService<NpgsqlDataSource>();
        Assert.Same(dataSource, services.GetRequiredService<NpgsqlDataSource>());
        var connection = new NpgsqlConnectionStringBuilder(dataSource.ConnectionString);
        Assert.Equal(("db", "cdss", "rag_svc"), (connection.Host, connection.Database, connection.Username));
        Assert.Same(Settings, services.GetRequiredService<RecommendationSettings>());
    }

    [Fact]
    public void The_corpus_is_read_through_one_repository_over_the_shared_data_source()
    {
        using var services = new ServiceCollection().AddRecommendationService(Settings).BuildServiceProvider();
        Assert.IsType<PostgresCorpusRepository>(services.GetRequiredService<ICorpusRepository>());
        Assert.Same(services.GetRequiredService<ICorpusRepository>(), services.GetRequiredService<ICorpusRepository>());
    }

    [Fact]
    public void Retrieval_scores_and_the_case_retrieval_service_resolve()
    {
        using var services = new ServiceCollection().AddRecommendationService(Settings).BuildServiceProvider();
        Assert.IsType<PostgresGuidelineRetrieval>(services.GetRequiredService<IGuidelineRetrieval>());
        Assert.IsType<PostgresRerankScoreRepository>(services.GetRequiredService<IRerankScoreRepository>());
        Assert.NotNull(services.GetRequiredService<CaseRetrievalService>());
    }

    [Fact]
    public void Without_keys_the_chain_has_no_model_to_call()
    {
        using var services = new ServiceCollection().AddRecommendationService(Settings).BuildServiceProvider();
        Assert.Empty(services.GetRequiredService<GenerationChain>().Generators);
    }

    [Fact]
    public void With_keys_the_chain_asks_deepseek_then_gemini_and_the_chat_uses_the_same_models()
    {
        var withKeys = Settings with { Generation = NoKeys with { DeepSeekApiKey = "k1", GeminiApiKey = "k2" } };
        using var services = new ServiceCollection().AddRecommendationService(withKeys).BuildServiceProvider();
        var chain = services.GetRequiredService<GenerationChain>();
        Assert.IsType<DeepSeekGenerator>(chain.Generators[0]);
        var gemini = Assert.IsType<GeminiGenerator>(chain.Generators[1]);
        Assert.Equal(["deepseek-flash", "gemini-3.8-flash"], chain.Generators.Select(g => g.Model));
        Assert.Equal("low", gemini.ThinkingLevel);
        Assert.Same(chain, services.GetRequiredService<GenerationChain>());
        Assert.NotNull(services.GetRequiredService<WoundRag.Core.Chat.ConversationEngine>());
    }

    [Fact]
    public void The_support_check_uses_the_chains_models_and_follows_the_setting()
    {
        var withKeys = Settings with { Generation = NoKeys with { DeepSeekApiKey = "k1", GeminiApiKey = "k2" } };
        using var services = new ServiceCollection().AddRecommendationService(withKeys).BuildServiceProvider();
        var check = services.GetRequiredService<WoundRag.Core.Generation.ProtocolCheck>();
        Assert.True(check.Enabled);
        Assert.Same(services.GetRequiredService<GenerationChain>().Generators, check.Models);
        Assert.IsType<GeminiGenerator>(check.CheckerFor("deepseek"));
        Assert.IsType<DeepSeekGenerator>(check.CheckerFor("google-gemini"));

        var off = withKeys with { Generation = withKeys.Generation with { ProtocolCheck = false } };
        using var offServices = new ServiceCollection().AddRecommendationService(off).BuildServiceProvider();
        Assert.False(offServices.GetRequiredService<WoundRag.Core.Generation.ProtocolCheck>().Enabled);
    }

    [Fact]
    public void The_protocol_service_resolves_with_the_confirmed_r2_placement()
    {
        using var services = new ServiceCollection().AddRecommendationService(Settings).BuildServiceProvider();
        Assert.NotNull(services.GetRequiredService<ProtocolService>());
        Assert.Equal(166, services.GetRequiredService<SectionPlacement>().Sections.Count);
    }

    [Fact]
    public void The_use_case_resolves_with_one_reader_one_response_check_and_the_request_repository()
    {
        using var services = new ServiceCollection().AddRecommendationService(Settings).BuildServiceProvider();
        Assert.NotNull(services.GetRequiredService<RecommendationUseCase>());
        Assert.IsType<PostgresRequestRepository>(services.GetRequiredService<IRequestRepository>());
        Assert.Same(services.GetRequiredService<RequestReader>(), services.GetRequiredService<RequestReader>());
        Assert.Same(services.GetRequiredService<ResponseCheck>(), services.GetRequiredService<ResponseCheck>());
    }

    [Fact]
    public void A_placement_for_another_corpus_version_stops_start_up()
    {
        var e = Assert.Throws<InvalidOperationException>(() => new ServiceCollection().AddRecommendationService(Settings with { CorpusVersion = "iwgdf-2023.r9" }));
        Assert.Contains("iwgdf-2023.r3", e.Message);
    }

    [Fact]
    public void The_clock_is_the_system_clock_unless_a_test_supplies_one()
    {
        using (var services = new ServiceCollection().AddRecommendationService(Settings).BuildServiceProvider())
            Assert.Same(TimeProvider.System, services.GetRequiredService<TimeProvider>());

        var fixedClock = new FixedClock();
        using var withClock = new ServiceCollection().AddSingleton<TimeProvider>(fixedClock).AddRecommendationService(Settings).BuildServiceProvider();
        Assert.Same(fixedClock, withClock.GetRequiredService<TimeProvider>());
    }

    private sealed class FixedClock : TimeProvider
    {
        public override DateTimeOffset GetUtcNow() => new(2026, 10, 18, 12, 0, 0, TimeSpan.Zero);
    }
}
