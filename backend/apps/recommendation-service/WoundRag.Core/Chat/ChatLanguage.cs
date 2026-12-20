// The chat's three languages (demo decision 47). Detection is by Unicode block, not by a model: deterministic and free.
// Known limit: Sinhala or Tamil typed in Latin letters reads as English; the clinician's explicit choice always wins.
// On "auto" a request in the question itself ("in Sinhala", සිංහලෙන්, தமிழில்) is honoured, and the model never sees it.

using System.Text.RegularExpressions;

namespace WoundRag.Core.Chat;

// Language codes and the rules that pick one.
public static class ChatLanguage
{
    public const string English = "en";
    public const string Sinhala = "si";
    public const string Tamil = "ta";
    public const string Auto = "auto";

    // Sinhala U+0D80–U+0DFF, Tamil U+0B80–U+0BFF. Their vowel signs are combining marks, not letters, so the
    // whole block is counted.
    private static bool IsSinhala(char c) => c is >= '඀' and <= '෿';
    private static bool IsTamil(char c) => c is >= '஀' and <= '௿';
    private static bool IsLatinLetter(char c) => char.IsLetter(c) && c < 'ɐ';

    public static string Detect(string text)
    {
        var sinhala = text.Count(IsSinhala);
        var tamil = text.Count(IsTamil);
        var latin = text.Count(IsLatinLetter);
        if (sinhala > latin && sinhala > tamil) return Sinhala;
        if (tamil > latin && tamil > sinhala) return Tamil;
        return English;
    }

    // "tell me in sinhala pls", "answer in Tamil please:"; only with "in" or "into", so "Sinhala patients" is not one.
    private static readonly Regex EnglishRequest = new(
        @"[\s,.;:]*(?:(?:please|pls|plz)\s+)?(?:(?:tell|answer|explain|reply|say|write)(?:\s+(?:it|me|this|that))*\s+)?\b(?:in|into)\s+(sinhala|sinhalese|tamil)\b(?:\s+language)?(?:\s+(?:please|pls|plz))?[\s,.;:]*",
        RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    // "translated to sinhala", "translate this into Tamil", "can you translate those to Sinhala language"; seen on
    // 20 Dec 2026, when "translated to sinhala" matched neither the request above nor any rule and was refused. With
    // "translate", "to" is also a request; without it, "to Sinhala" is not one ("applies to Sinhala patients"). Only
    // the language part is matched (the lookbehind finds "translate" up to six words before), so removing it leaves
    // the rest of the question as typed.
    private static readonly Regex TranslateRequest = new(
        @"(?<=\btranslat\w*(?:\s+\w+){0,6}?)\s+(?:to|into|in)\s+(sinhala|sinhalese|tamil|english)\b(?:\s+language)?(?:\s+(?:please|pls|plz))?[\s,.;:]*",
        RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    // A request to show an earlier reply in another language: "translate" or "repeat", or the Sinhala and Tamil words
    // for translate. "again" and "same" are not cues: "the ulcer is infected again, in Sinhala" is a new question.
    private static readonly Regex RepeatCue = new(
        @"\btranslat\w*|\brepeat\w*|පරිවර්තන|மொழிபெயர்",
        RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    private static readonly Regex NamedLanguage = new(
        @"\b(?:to|into|in)\s+(sinhala|sinhalese|tamil|english)\b", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    // A language asked for in the question, or null.
    public static string? Requested(string question)
    {
        if (question.Contains("සිංහලෙන්", StringComparison.Ordinal) || question.Contains("සිංහලට", StringComparison.Ordinal)) return Sinhala;
        if (question.Contains("தமிழில்", StringComparison.Ordinal) || question.Contains("தமிழுக்கு", StringComparison.Ordinal)) return Tamil;
        var m = TranslateRequest.Match(question);
        if (m.Success && Code(m.Groups[1].Value) is { } translated && translated != English) return translated;
        m = EnglishRequest.Match(question);
        return m.Success ? Code(m.Groups[1].Value) : null;
    }

    // The language an earlier reply should be shown in, when the question asks for that ("translate those to
    // Sinhala", "repeat that in Tamil", "පරිවර්තනය කරන්න" with Sinhala chosen), or null when it does not. English counts here:
    // the verified English of an earlier reply can be shown again as it is. A language named in the question wins over
    // the choice; with no language named, a choice of Sinhala or Tamil counts, and on "auto" a question written in
    // Sinhala or Tamil script.
    // Known limit: a translate request that also asks something new ("translate and explain X") repeats the earlier
    // reply only; the new part has to be asked again.
    public static string? RepeatTarget(string choice, string question)
    {
        if (!RepeatCue.IsMatch(question)) return null;
        if (question.Contains("සිංහලෙන්", StringComparison.Ordinal) || question.Contains("සිංහලට", StringComparison.Ordinal)) return Sinhala;
        if (question.Contains("தமிழில்", StringComparison.Ordinal) || question.Contains("தமிழுக்கு", StringComparison.Ordinal)) return Tamil;
        var named = NamedLanguage.Match(question);
        if (named.Success) return Code(named.Groups[1].Value);
        if (choice is Sinhala or Tamil) return choice;
        return choice == Auto && Detect(question) is var written && written != English ? written : null;
    }

    private static string? Code(string name) => name.ToLowerInvariant() switch
    {
        "sinhala" or "sinhalese" => Sinhala,
        "tamil" => Tamil,
        "english" => English,
        _ => null,
    };

    // The question without an English-letter language request; unchanged if nothing else would be left.
    public static string WithoutRequest(string question)
    {
        var stripped = EnglishRequest.Replace(TranslateRequest.Replace(question, " "), " ").Trim();
        return stripped.Length == 0 ? question : stripped;
    }

    public static string Resolve(string choice, string question) => choice switch
    {
        Auto => Requested(question) ?? Detect(question),
        English or Sinhala or Tamil => choice,
        _ => throw new ArgumentException($"unknown answer language '{choice}'", nameof(choice)),
    };

    public static bool IsLatinOnly(string query) =>
        !query.Any(c => IsSinhala(c) || IsTamil(c) || (char.IsLetter(c) && !IsLatinLetter(c)));
}
