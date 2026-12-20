// The clinical glossary given to the chat v3 translator and to the translation check (plan rule 10). Terms the
// guideline names in English (tests, devices, scores, procedures, organisms) are kept in English; a few everyday terms
// and the strength words have a fixed Sinhala and Tamil wording.
// REVIEW NEEDED: the Sinhala and Tamil wordings are drafts written for chat v3 (20 Dec 2026) and are not yet checked
// by a native speaker, like the texts in ChatTexts.

using System.Text;

namespace WoundRag.Core.Chat.Checks;

public static class TranslationGlossary
{
    public static readonly IReadOnlyList<string> Keep =
    [
        "offloading", "total contact cast (TCC)", "removable walker", "knee-high", "ankle-high", "felted foam", "debridement",
        "callus", "dressing", "probe-to-bone test", "osteomyelitis", "Charcot", "ischaemia", "peripheral artery disease (PAD)",
        "ankle-brachial index (ABI)", "toe-brachial index (TBI)", "TcPO2", "Doppler", "angiography", "revascularisation", "SINBAD",
        "WIfI", "IWGDF/IDSA", "10 g Semmes-Weinstein monofilament", "X-ray", "MRI", "negative pressure wound therapy",
        "hyperbaric oxygen", "sucrose-octasulfate", "flexor tenotomy", "MRSA", "Pseudomonas", "culture", "biopsy",
    ];

    // English, Sinhala, Tamil.
    public static readonly IReadOnlyList<(string En, string Si, string Ta)> Terms =
    [
        ("diabetes-related foot ulcer", "දියවැඩියාව ආශ්‍රිත පාද තුවාලය", "நீரிழிவு தொடர்பான பாதப் புண்"),
        ("wound", "තුවාලය", "காயம்"),
        ("infection", "ආසාදනය", "தொற்று"),
        ("mild / moderate / severe", "මෘදු / මධ්‍යස්ථ / දරුණු", "லேசான / மிதமான / கடுமையான"),
        ("blood flow", "රුධිර සංසරණය", "இரத்த ஓட்டம்"),
        ("pedal pulses", "පාදයේ නාඩි (pedal pulses)", "பாத நாடித்துடிப்பு (pedal pulses)"),
        ("loss of protective sensation", "ආරක්ෂිත සංවේදනය අහිමි වීම (loss of protective sensation)", "பாதுகாப்பு உணர்வு இழப்பு (loss of protective sensation)"),
        ("pressure", "පීඩනය", "அழுத்தம்"),
        ("footwear", "පාවහන්", "காலணி"),
        ("antibiotic treatment", "ප්‍රතිජීවක (antibiotic) ප්‍රතිකාර", "நுண்ணுயிர் எதிர்ப்பு (antibiotic) சிகிச்சை"),
        ("heel", "විලුඹ", "குதிகால்"),
        ("toe", "පාදයේ ඇඟිල්ල", "கால்விரல்"),
        ("plantar (sole)", "පතුල (plantar)", "உள்ளங்கால் (plantar)"),
        ("healing", "සුව වීම", "குணமடைதல்"),
        ("refer / referral", "යොමු කරන්න / යොමු කිරීම", "பரிந்துரைக்கவும் / பரிந்துரை"),
        ("specialist", "විශේෂඥ", "நிபுணர்"),
    ];

    // The words that carry the guideline's strength.
    public static readonly IReadOnlyList<(string En, string Si, string Ta)> Strength =
    [
        ("do not X", "X නොකරන්න", "X செய்ய வேண்டாம்"),
        ("consider X", "X සලකා බලන්න", "X ஐக் கருத்தில் கொள்ளவும்"),
        ("consider not using X", "X භාවිත නොකිරීම සලකා බලන්න", "X ஐப் பயன்படுத்தாமல் இருப்பதைக் கருத்தில் கொள்ளவும்"),
        ("should", "යුතුය", "வேண்டும்"),
        ("use / choose / perform (strong)", "භාවිත කරන්න / තෝරන්න / සිදු කරන්න", "பயன்படுத்தவும் / தேர்ந்தெடுக்கவும் / செய்யவும்"),
    ];

    // The block placed in the prompts for one target language.
    public static string Block(string language)
    {
        if (language != ChatLanguage.Sinhala && language != ChatLanguage.Tamil)
            throw new ArgumentException($"no glossary for '{language}'", nameof(language));
        string Pick((string En, string Si, string Ta) t) => language == ChatLanguage.Sinhala ? t.Si : t.Ta;

        var text = new StringBuilder();
        foreach (var term in Keep) text.Append(term).Append(": keep\n");
        foreach (var term in Terms) text.Append(term.En).Append(": ").Append(Pick(term)).Append('\n');
        foreach (var term in Strength) text.Append(term.En).Append(": ").Append(Pick(term)).Append('\n');
        return text.ToString();
    }
}
