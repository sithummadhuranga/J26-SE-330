// Chat v3's fixed texts (decision 100): every text exists in all three languages, an unknown reason has no refusal of
// its own, and the templates fill in counts and field names.

using WoundRag.Core.Chat;
using WoundRag.Core.Chat.Checks;

namespace RecommendationService.Tests.Core.Chat;

public class ReplyTextSetTests
{
    public static TheoryData<string> Languages => [ChatLanguage.English, ChatLanguage.Sinhala, ChatLanguage.Tamil];

    [Theory]
    [MemberData(nameof(Languages))]
    public void Every_text_exists_and_every_reason_kind_and_type_has_one(string language)
    {
        var t = ChatTexts.Replies(language);
        var strings = typeof(ReplyTextSet).GetProperties().Where(p => p.PropertyType == typeof(string)).Select(p => (string)p.GetValue(t)!).ToList();
        Assert.Equal(20, strings.Count);
        Assert.All(strings, s => Assert.False(string.IsNullOrWhiteSpace(s)));
        Assert.All(RefusalReasons.All, r => Assert.NotNull(t.Refusal(r)));
        Assert.Equal(RefusalReasons.All.Count, RefusalReasons.All.Select(t.Refusal).Distinct().Count());
        Assert.All(PointKinds.All, k => Assert.NotEmpty(t.Heading(k)));
        Assert.All(new[] { ReplyKind.Answer, ReplyKind.Chat, ReplyKind.Clarify }, k => Assert.NotEmpty(t.NeutralTalk(k)));
        Assert.Contains("{0}", t.PointsRemovedTemplate);
        Assert.Contains("{0}", t.DependsOnOneTemplate);
        Assert.Contains("{0}", t.DependsOnManyTemplate);
    }

    [Fact]
    public void An_unknown_or_missing_reason_has_no_refusal_of_its_own()
    {
        var t = ChatTexts.Replies(ChatLanguage.English);
        Assert.Null(t.Refusal("astrology"));
        Assert.Null(t.Refusal(null));
        Assert.Throws<ArgumentOutOfRangeException>(() => t.NeutralTalk(ReplyKind.OutOfScope));
    }

    [Fact]
    public void The_templates_fill_in_counts_and_field_names()
    {
        var t = ChatTexts.Replies(ChatLanguage.English);
        Assert.Equal("1 point was removed because it could not be checked against the guideline.", t.PointsRemoved(1));
        Assert.Equal("2 points were removed because they could not be checked against the guideline.", t.PointsRemoved(2));
        Assert.Equal("This depends on infection grade, which is not recorded.", t.DependsOn(["infection grade"]));
        Assert.Equal("This depends on infection grade, pedal pulses, which are not recorded.", t.DependsOn(["infection grade", "pedal pulses"]));
        Assert.Equal("මෙය infection grade මත රඳා පවතී; එය සටහන් කර නැත.", ChatTexts.Replies(ChatLanguage.Sinhala).DependsOn(["infection grade"]));
    }
}
