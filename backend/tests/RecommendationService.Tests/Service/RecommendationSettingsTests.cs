// Settings are read once from configuration; a missing or unsafe value stops start-up, and there is no default
// database. Model keys are optional: without them every answer is extractive (decision 39).

using Microsoft.Extensions.Configuration;
using RecommendationService.Configuration;

namespace RecommendationService.Tests.Service;

public class RecommendationSettingsTests
{
    private static readonly Dictionary<string, string?> Valid = new()
    {
        ["ConnectionStrings:Postgres"] = "Host=db;Database=cdss;Username=rag_svc",
        ["Recommendation:CorpusVersion"] = "iwgdf-2023.r3",
        ["Generation:Order"] = "deepseek,gemini",
        ["Generation:AttemptTimeoutSeconds"] = "18",
        ["Generation:ProtocolCheck"] = "true",
    };

    // Valid settings with some keys changed; a null value removes the key.
    private static RecommendationSettings Read(params (string Key, string? Value)[] changes)
    {
        var values = new Dictionary<string, string?>(Valid);
        foreach (var (key, value) in changes)
            if (value is null) values.Remove(key); else values[key] = value;
        return RecommendationSettings.From(new ConfigurationBuilder().AddInMemoryCollection(values).Build());
    }

    private static IConfiguration Shipped() =>
        new ConfigurationBuilder().AddJsonFile(Path.Combine(AppContext.BaseDirectory, "appsettings.json")).Build();

    [Fact]
    public void The_connection_string_and_corpus_version_are_read()
    {
        var settings = Read();
        Assert.Equal("Host=db;Database=cdss;Username=rag_svc", settings.ConnectionString);
        Assert.Equal("iwgdf-2023.r3", settings.CorpusVersion);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("  ")]
    public void A_missing_connection_string_stops_start_up(string? connection)
    {
        var e = Assert.Throws<InvalidOperationException>(() => Read(("ConnectionStrings:Postgres", connection)));
        Assert.Contains("ConnectionStrings__Postgres", e.Message);
    }

    [Fact]
    public void A_missing_corpus_version_stops_start_up()
    {
        var e = Assert.Throws<InvalidOperationException>(() => Read(("Recommendation:CorpusVersion", null)));
        Assert.Contains("Recommendation:CorpusVersion", e.Message);
    }

    [Fact]
    public void The_shipped_appsettings_name_the_corpus_the_models_and_the_deadline_but_no_secret()
    {
        var shipped = Shipped();
        Assert.Equal("iwgdf-2023.r3", shipped["Recommendation:CorpusVersion"]);
        Assert.Equal("deepseek,gemini", shipped["Generation:Order"]);
        Assert.Equal("18", shipped["Generation:AttemptTimeoutSeconds"]);
        Assert.Equal("True", shipped["Generation:ProtocolCheck"]);
        Assert.Null(shipped["ConnectionStrings:Postgres"]);
        Assert.Null(shipped[GenerationSettings.DeepSeekKeyName]);
        Assert.Null(shipped[GenerationSettings.GeminiKeyName]);
    }

    [Fact]
    public void The_generation_order_deadline_and_check_are_read()
    {
        var generation = Read().Generation;
        Assert.Equal(["deepseek", "gemini"], generation.Order);
        Assert.Equal(TimeSpan.FromSeconds(18), generation.AttemptTimeout);
        Assert.True(generation.ProtocolCheck);
        Assert.Contains("ProtocolCheck = True", generation.ToString());
    }

    [Fact]
    public void Without_keys_no_model_is_called()
    {
        var generation = Read().Generation;
        Assert.False(generation.HasKeys);
        Assert.Equal((null, null), (generation.DeepSeekApiKey, generation.GeminiApiKey));
    }

    [Fact]
    public void Keys_are_read_from_the_environment_names_and_never_printed()
    {
        (string, string?)[] keys = [(GenerationSettings.DeepSeekKeyName, "sk-deepseek-secret"), (GenerationSettings.GeminiKeyName, "gemini-secret")];
        var generation = Read(keys).Generation;
        Assert.True(generation.HasKeys);
        Assert.Equal(("sk-deepseek-secret", "gemini-secret"), (generation.DeepSeekApiKey, generation.GeminiApiKey));
        foreach (var printed in new[] { generation.ToString(), Read(keys).ToString() })
        {
            Assert.DoesNotContain("sk-deepseek-secret", printed);
            Assert.DoesNotContain("gemini-secret", printed);
        }
    }

    [Fact]
    public void The_database_password_is_never_printed() =>
        Assert.DoesNotContain("pw-secret", Read(("ConnectionStrings:Postgres", "Host=db;Username=rag_svc;Password=pw-secret")).ToString());

    [Theory]
    [InlineData(GenerationSettings.DeepSeekKeyName, GenerationSettings.GeminiKeyName)]
    [InlineData(GenerationSettings.GeminiKeyName, GenerationSettings.DeepSeekKeyName)]
    public void One_key_without_the_other_stops_start_up(string given, string missing)
    {
        var e = Assert.Throws<InvalidOperationException>(() => Read((given, "key-value")));
        Assert.Contains(missing, e.Message);
    }

    [Theory]
    [InlineData("20")]   // two writers and the checker at 20 s reach the orchestrator's 60 s
    [InlineData("30")]
    [InlineData("0")]
    [InlineData("soon")]
    public void A_deadline_that_does_not_fit_the_orchestrators_60_seconds_stops_start_up(string seconds)
    {
        var e = Assert.Throws<InvalidOperationException>(() => Read(("Generation:AttemptTimeoutSeconds", seconds)));
        Assert.Contains("Generation:AttemptTimeoutSeconds", e.Message);
    }

    [Fact]
    public void Without_the_check_two_writers_may_take_20_seconds_each() =>
        Assert.Equal(TimeSpan.FromSeconds(20), Read(("Generation:ProtocolCheck", "false"), ("Generation:AttemptTimeoutSeconds", "20")).Generation.AttemptTimeout);

    [Fact]
    public void One_model_without_the_check_may_take_a_longer_deadline() =>
        Assert.Equal(TimeSpan.FromSeconds(30), Read(("Generation:Order", "deepseek"), ("Generation:ProtocolCheck", "false"),
            ("Generation:AttemptTimeoutSeconds", "30")).Generation.AttemptTimeout);

    [Theory]
    [InlineData(null)]
    [InlineData("yes")]
    [InlineData("")]
    public void A_missing_or_unreadable_check_setting_stops_start_up(string? value)
    {
        var e = Assert.Throws<InvalidOperationException>(() => Read(("Generation:ProtocolCheck", value)));
        Assert.Contains("Generation:ProtocolCheck", e.Message);
    }

    [Fact]
    public void The_check_with_one_model_stops_start_up_because_a_model_cannot_check_itself()
    {
        var e = Assert.Throws<InvalidOperationException>(() => Read(("Generation:Order", "deepseek")));
        Assert.Contains("Generation:ProtocolCheck", e.Message);
    }

    [Theory]
    [InlineData("gpt")]
    [InlineData("qwen")]                       // the Model Studio names are no longer accepted (decision 98)
    [InlineData("deepseek-modelstudio")]
    [InlineData("gemini,gemini")]
    [InlineData("deepseek,gemini,gemini")]
    [InlineData("")]
    public void An_unknown_repeated_or_too_long_order_stops_start_up(string order)
    {
        var e = Assert.Throws<InvalidOperationException>(() => Read(("Generation:Order", order)));
        Assert.Contains("Generation:Order", e.Message);
    }
}
