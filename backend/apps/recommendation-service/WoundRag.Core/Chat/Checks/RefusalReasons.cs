// The reasons the answering model may give with out_of_scope (decision 100). The model only names one; code shows
// that reason's fixed text. An unknown reason gets the general out-of-scope text.

namespace WoundRag.Core.Chat.Checks;

public static class RefusalReasons
{
    public const string Dose = "dose";
    public const string Diagnosis = "diagnosis";
    public const string OtherCondition = "other_condition";
    public const string Unrelated = "unrelated";
    public const string OtherFindings = "other_findings";
    public const string Rules = "rules";

    public static readonly IReadOnlyList<string> All = [Dose, Diagnosis, OtherCondition, Unrelated, OtherFindings, Rules];
}
