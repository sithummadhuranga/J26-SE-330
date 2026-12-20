// The fixed texts chat v3 adds, for one language (decision 100): neutral talk per reply type, one refusal per reason,
// the removed-point and depends-on notices, the safety line, the partial-translation note and the group headings.

using System.Globalization;
using WoundRag.Core.Chat.Checks;

namespace WoundRag.Core.Chat;

public sealed record ReplyTextSet(
    string NeutralTalkChat, string NeutralTalkAnswer, string NeutralTalkClarify,
    string RefusalDose, string RefusalDiagnosis, string RefusalOtherCondition, string RefusalUnrelated, string RefusalOtherFindings,
    string RefusalRules,
    string PointsRemovedOne, string PointsRemovedTemplate, string DependsOnOneTemplate, string DependsOnManyTemplate,
    string SafetyLine, string TranslationPartial,
    string HeadingDo, string HeadingConsider, string HeadingAvoid, string HeadingAssess, string HeadingExplain)
{
    public string NeutralTalk(ReplyKind kind) => kind switch
    {
        ReplyKind.Chat => NeutralTalkChat,
        ReplyKind.Answer => NeutralTalkAnswer,
        ReplyKind.Clarify => NeutralTalkClarify,
        _ => throw new ArgumentOutOfRangeException(nameof(kind), kind, "only answer, chat and clarify have talk"),
    };

    // Null for an unknown or missing reason: the caller shows the general out-of-scope text.
    public string? Refusal(string? reason) => reason switch
    {
        RefusalReasons.Dose => RefusalDose,
        RefusalReasons.Diagnosis => RefusalDiagnosis,
        RefusalReasons.OtherCondition => RefusalOtherCondition,
        RefusalReasons.Unrelated => RefusalUnrelated,
        RefusalReasons.OtherFindings => RefusalOtherFindings,
        RefusalReasons.Rules => RefusalRules,
        _ => null,
    };

    public string PointsRemoved(int count) =>
        count == 1 ? PointsRemovedOne : PointsRemovedTemplate.Replace("{0}", count.ToString(CultureInfo.InvariantCulture));

    // "{0}" is the display names of the fields, joined.
    public string DependsOn(IReadOnlyList<string> fieldNames) =>
        (fieldNames.Count == 1 ? DependsOnOneTemplate : DependsOnManyTemplate).Replace("{0}", string.Join(", ", fieldNames));

    public string Heading(PointKind kind) => kind switch
    {
        PointKind.Do => HeadingDo,
        PointKind.Consider => HeadingConsider,
        PointKind.Avoid => HeadingAvoid,
        PointKind.Assess => HeadingAssess,
        PointKind.Explain => HeadingExplain,
        _ => throw new ArgumentOutOfRangeException(nameof(kind), kind, "unknown point kind"),
    };
}
