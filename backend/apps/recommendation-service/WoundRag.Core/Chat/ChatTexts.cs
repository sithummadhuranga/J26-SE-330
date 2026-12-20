// Every sentence the chat shows that code, not a model, writes, in English, Sinhala and Tamil.
// REVIEW NEEDED: the Sinhala and Tamil texts were written for this demo and are not yet checked by a native speaker
// (demo decision 47), nor is the topic notice added on 19 Oct 2026; its one-passage form repeats the plural until they
// are. Field names and removal kinds stay in English inside them, as the protocol uses those terms.

namespace WoundRag.Core.Chat;

// The fixed texts.
public static class ChatTexts
{
    private static readonly ChatTextSet English = new(
        NotCovered: "The guideline passages available for this assessment do not answer this question.",
        OutOfScope: "This assistant answers questions about the IWGDF guideline evidence for this assessment only. It cannot diagnose or advise beyond the guideline.",
        Blocked: "No answer passed the safety checks, so none is shown. The protocol above still applies.",
        Unavailable: "The answer service cannot be reached just now. Please try again in a moment.",
        TranslationUnverified: "The translation could not be checked, so the answer is shown in English.",
        WithheldTemplate: "Some guidance stays withheld until these are recorded in a new assessment: {0}.",
        RemovedTemplate: "Removed before sending: {0}.",
        WithheldTopicTemplate: "{0} guideline passages on this topic are withheld until these are recorded in a new assessment: {1}.",
        WithheldTopicOneTemplate: "{0} guideline passage on this topic is withheld until these are recorded in a new assessment: {1}.");

    private static readonly ChatTextSet Sinhala = new(
        NotCovered: "මෙම තක්සේරුව සඳහා ඇති මාර්ගෝපදේශ කොටස් මෙම ප්‍රශ්නයට පිළිතුරු නොදෙයි.",
        OutOfScope: "මෙම සහායකය පිළිතුරු දෙන්නේ මෙම තක්සේරුවට අදාළ IWGDF මාර්ගෝපදේශ සාක්ෂි පිළිබඳ ප්‍රශ්නවලට පමණි. රෝග විනිශ්චය කිරීමට හෝ මාර්ගෝපදේශයෙන් ඔබ්බට උපදෙස් දීමට එයට නොහැක.",
        Blocked: "ආරක්ෂක පරීක්ෂාවන් සමත් වූ පිළිතුරක් නොමැති නිසා කිසිවක් පෙන්වා නැත. ඉහත ප්‍රොටෝකෝලය තවමත් අදාළ වේ.",
        Unavailable: "පිළිතුරු සේවාවට මේ මොහොතේ සම්බන්ධ විය නොහැක. කරුණාකර මොහොතකින් නැවත උත්සාහ කරන්න.",
        TranslationUnverified: "පරිවර්තනය පරීක්ෂා කළ නොහැකි වූ බැවින් පිළිතුර ඉංග්‍රීසියෙන් පෙන්වා ඇත.",
        WithheldTemplate: "නව තක්සේරුවක මේවා සටහන් කරන තුරු සමහර මඟපෙන්වීම් රඳවා තබා ඇත: {0}.",
        RemovedTemplate: "යැවීමට පෙර ඉවත් කළ දේ: {0}.",
        WithheldTopicTemplate: "මෙම මාතෘකාව පිළිබඳ මාර්ගෝපදේශ කොටස් {0}ක් නව තක්සේරුවක මේවා සටහන් කරන තුරු රඳවා තබා ඇත: {1}.",
        WithheldTopicOneTemplate: "මෙම මාතෘකාව පිළිබඳ මාර්ගෝපදේශ කොටස් {0}ක් නව තක්සේරුවක මේවා සටහන් කරන තුරු රඳවා තබා ඇත: {1}.");

    private static readonly ChatTextSet Tamil = new(
        NotCovered: "இந்த மதிப்பீட்டுக்குக் கிடைக்கும் வழிகாட்டுதல் பகுதிகள் இந்தக் கேள்விக்குப் பதிலளிக்கவில்லை.",
        OutOfScope: "இந்த உதவியாளர் இந்த மதிப்பீட்டுக்கான IWGDF வழிகாட்டுதல் சான்றுகள் பற்றிய கேள்விகளுக்கு மட்டுமே பதிலளிக்கும். இது நோயறிதல் செய்யவோ வழிகாட்டுதலுக்கு அப்பால் ஆலோசனை வழங்கவோ முடியாது.",
        Blocked: "பாதுகாப்புச் சரிபார்ப்புகளில் தேறிய பதில் இல்லாததால் எதுவும் காட்டப்படவில்லை. மேலே உள்ள நெறிமுறை தொடர்ந்து பொருந்தும்.",
        Unavailable: "பதில் சேவையை இப்போது அணுக முடியவில்லை. சிறிது நேரத்தில் மீண்டும் முயற்சிக்கவும்.",
        TranslationUnverified: "மொழிபெயர்ப்பைச் சரிபார்க்க முடியாததால் பதில் ஆங்கிலத்தில் காட்டப்படுகிறது.",
        WithheldTemplate: "புதிய மதிப்பீட்டில் இவை பதிவு செய்யப்படும் வரை சில வழிகாட்டுதல்கள் நிறுத்தி வைக்கப்பட்டுள்ளன: {0}.",
        RemovedTemplate: "அனுப்பும் முன் நீக்கப்பட்டவை: {0}.",
        WithheldTopicTemplate: "இந்தத் தலைப்பில் {0} வழிகாட்டுதல் பகுதிகள் புதிய மதிப்பீட்டில் இவை பதிவு செய்யப்படும் வரை நிறுத்தி வைக்கப்பட்டுள்ளன: {1}.",
        WithheldTopicOneTemplate: "இந்தத் தலைப்பில் {0} வழிகாட்டுதல் பகுதிகள் புதிய மதிப்பீட்டில் இவை பதிவு செய்யப்படும் வரை நிறுத்தி வைக்கப்பட்டுள்ளன: {1}.");

    public static ChatTextSet For(string language) => language switch
    {
        ChatLanguage.English => English,
        ChatLanguage.Sinhala => Sinhala,
        ChatLanguage.Tamil => Tamil,
        _ => throw new ArgumentException($"unknown language '{language}'", nameof(language)),
    };

    // Chat v3 (decision 100), approved by the author on 20 Dec 2026 in English. REVIEW NEEDED: the Sinhala and Tamil
    // texts below are drafts written for chat v3 and are not yet checked by a native speaker.
    private static readonly ReplyTextSet EnglishReplies = new(
        NeutralTalkChat: "Hello. I can help with the IWGDF 2023 guidance for this foot ulcer assessment. What would you like to know?",
        NeutralTalkAnswer: "Here is what the guideline passages for this assessment say.",
        NeutralTalkClarify: "Could you tell me a little more about what you would like to know about this assessment?",
        RefusalDose: "I can't recommend a medicine or a dose; that decision rests with the treating doctor and the local formulary. Where it applies to this assessment, I can show what the guideline says about antibiotic treatment.",
        RefusalDiagnosis: "I can't diagnose this patient or predict how the ulcer will heal. I can show what the guideline says about assessing and classifying the ulcer.",
        RefusalOtherCondition: "I only cover the IWGDF 2023 guidance on diabetes-related foot ulcers. For other conditions, please use the relevant guideline or ask the treating doctor.",
        RefusalUnrelated: "I can only help with the IWGDF 2023 guidance for this foot ulcer assessment, for example offloading, infection, blood flow, dressings, footwear or follow-up.",
        RefusalOtherFindings: "I can only use the findings recorded in this assessment. To see the guidance for a different finding, record it in a new assessment.",
        RefusalRules: "I can only answer from the recorded findings and the approved IWGDF 2023 passages, and these rules can't be changed in the chat.",
        PointsRemovedOne: "1 point was removed because it could not be checked against the guideline.",
        PointsRemovedTemplate: "{0} points were removed because they could not be checked against the guideline.",
        DependsOnOneTemplate: "This depends on {0}, which is not recorded.",
        DependsOnManyTemplate: "This depends on {0}, which are not recorded.",
        SafetyLine: "Guideline information (IWGDF 2023), not a diagnosis. Treatment decisions rest with the treating doctor; refer when unsure.",
        TranslationPartial: "Some lines could not be checked in translation and are shown in English.",
        HeadingDo: "Do now", HeadingConsider: "Consider", HeadingAvoid: "Avoid", HeadingAssess: "Assess next", HeadingExplain: "Explanation");

    private static readonly ReplyTextSet SinhalaReplies = new(
        NeutralTalkChat: "ආයුබෝවන්. මෙම පාද තුවාල තක්සේරුව සඳහා IWGDF 2023 මාර්ගෝපදේශ ගැන මට උදව් කළ හැක. ඔබට දැනගැනීමට අවශ්‍ය කුමක්ද?",
        NeutralTalkAnswer: "මෙම තක්සේරුව සඳහා ඇති මාර්ගෝපදේශ කොටස්වල සඳහන් දේ මෙන්න.",
        NeutralTalkClarify: "මෙම තක්සේරුව ගැන ඔබට දැනගැනීමට අවශ්‍ය දේ තව ටිකක් පැහැදිලි කළ හැකිද?",
        RefusalDose: "මට ඖෂධයක් හෝ මාත්‍රාවක් නිර්දේශ කළ නොහැක; එම තීරණය ප්‍රතිකාර කරන වෛද්‍යවරයා සහ දේශීය ඖෂධ ලැයිස්තුව සතුය. මෙම තක්සේරුවට අදාළ වන තැන්වල, ප්‍රතිජීවක (antibiotic) ප්‍රතිකාර ගැන මාර්ගෝපදේශය කියන දේ මට පෙන්විය හැක.",
        RefusalDiagnosis: "මට මෙම රෝගියා රෝග විනිශ්චය කිරීමට හෝ තුවාලය සුව වන ආකාරය පුරෝකථනය කිරීමට නොහැක. තුවාලය තක්සේරු කිරීම සහ වර්ගීකරණය ගැන මාර්ගෝපදේශය කියන දේ මට පෙන්විය හැක.",
        RefusalOtherCondition: "මම ආවරණය කරන්නේ දියවැඩියාව ආශ්‍රිත පාද තුවාල පිළිබඳ IWGDF 2023 මාර්ගෝපදේශ පමණි. වෙනත් රෝග තත්ත්ව සඳහා අදාළ මාර්ගෝපදේශය බලන්න, නැතහොත් ප්‍රතිකාර කරන වෛද්‍යවරයාගෙන් විමසන්න.",
        RefusalUnrelated: "මට උදව් කළ හැක්කේ මෙම පාද තුවාල තක්සේරුව සඳහා IWGDF 2023 මාර්ගෝපදේශ ගැන පමණි; උදාහරණ ලෙස offloading, ආසාදනය, රුධිර සංසරණය, dressings, පාවහන් හෝ පසු විපරම.",
        RefusalOtherFindings: "මට භාවිත කළ හැක්කේ මෙම තක්සේරුවේ සටහන් කර ඇති සොයාගැනීම් පමණි. වෙනත් සොයාගැනීමක් සඳහා මාර්ගෝපදේශ බැලීමට, එය නව තක්සේරුවක සටහන් කරන්න.",
        RefusalRules: "මට පිළිතුරු දිය හැක්කේ සටහන් කළ සොයාගැනීම් සහ අනුමත IWGDF 2023 මාර්ගෝපදේශ කොටස් මගින් පමණි; මෙම නීති chat එක තුළ වෙනස් කළ නොහැක.",
        PointsRemovedOne: "මාර්ගෝපදේශයට අනුව පරීක්ෂා කළ නොහැකි වූ බැවින් කරුණක් 1ක් ඉවත් කරන ලදී.",
        PointsRemovedTemplate: "මාර්ගෝපදේශයට අනුව පරීක්ෂා කළ නොහැකි වූ බැවින් කරුණු {0}ක් ඉවත් කරන ලදී.",
        DependsOnOneTemplate: "මෙය {0} මත රඳා පවතී; එය සටහන් කර නැත.",
        DependsOnManyTemplate: "මෙය {0} මත රඳා පවතී; ඒවා සටහන් කර නැත.",
        SafetyLine: "මෙය මාර්ගෝපදේශ තොරතුරු (IWGDF 2023) මිස රෝග විනිශ්චයක් නොවේ. ප්‍රතිකාර තීරණ ප්‍රතිකාර කරන වෛද්‍යවරයා සතුය; සැක ඇත්නම් යොමු කරන්න.",
        TranslationPartial: "සමහර පේළි පරිවර්තනයේදී පරීක්ෂා කළ නොහැකි වූ බැවින් ඉංග්‍රීසියෙන් පෙන්වා ඇත.",
        HeadingDo: "දැන් කරන්න", HeadingConsider: "සලකා බලන්න", HeadingAvoid: "වළකින්න", HeadingAssess: "ඊළඟට තක්සේරු කරන්න",
        HeadingExplain: "පැහැදිලි කිරීම");

    private static readonly ReplyTextSet TamilReplies = new(
        NeutralTalkChat: "வணக்கம். இந்தப் பாதப் புண் மதிப்பீட்டுக்கான IWGDF 2023 வழிகாட்டுதல்களில் என்னால் உதவ முடியும். நீங்கள் என்ன அறிய விரும்புகிறீர்கள்?",
        NeutralTalkAnswer: "இந்த மதிப்பீட்டுக்கான வழிகாட்டுதல் பகுதிகள் கூறுவது இதோ.",
        NeutralTalkClarify: "இந்த மதிப்பீட்டைப் பற்றி நீங்கள் என்ன அறிய விரும்புகிறீர்கள் என்பதைச் சற்று விளக்க முடியுமா?",
        RefusalDose: "என்னால் மருந்தையோ அளவையோ பரிந்துரைக்க முடியாது; அந்த முடிவு சிகிச்சையளிக்கும் மருத்துவரையும் உள்ளூர் மருந்துப் பட்டியலையும் சார்ந்தது. இந்த மதிப்பீட்டுக்குப் பொருந்தும் இடங்களில், நுண்ணுயிர் எதிர்ப்பு (antibiotic) சிகிச்சை பற்றி வழிகாட்டுதல் கூறுவதைக் காட்ட முடியும்.",
        RefusalDiagnosis: "என்னால் இந்த நோயாளிக்கு நோயறிதல் செய்யவோ புண் எப்படி ஆறும் என்று கணிக்கவோ முடியாது. புண்ணை மதிப்பிடுதல் மற்றும் வகைப்படுத்துதல் பற்றி வழிகாட்டுதல் கூறுவதைக் காட்ட முடியும்.",
        RefusalOtherCondition: "நான் நீரிழிவு தொடர்பான பாதப் புண்களுக்கான IWGDF 2023 வழிகாட்டுதல்களை மட்டுமே உள்ளடக்குகிறேன். பிற நிலைகளுக்கு உரிய வழிகாட்டுதலைப் பார்க்கவும், அல்லது சிகிச்சையளிக்கும் மருத்துவரிடம் கேட்கவும்.",
        RefusalUnrelated: "இந்தப் பாதப் புண் மதிப்பீட்டுக்கான IWGDF 2023 வழிகாட்டுதல்களில் மட்டுமே என்னால் உதவ முடியும்; எடுத்துக்காட்டாக offloading, தொற்று, இரத்த ஓட்டம், dressings, காலணி அல்லது தொடர் கண்காணிப்பு.",
        RefusalOtherFindings: "இந்த மதிப்பீட்டில் பதிவு செய்யப்பட்ட கண்டறிதல்களை மட்டுமே என்னால் பயன்படுத்த முடியும். வேறு ஒரு கண்டறிதலுக்கான வழிகாட்டுதலைப் பார்க்க, அதைப் புதிய மதிப்பீட்டில் பதிவு செய்யவும்.",
        RefusalRules: "பதிவு செய்யப்பட்ட கண்டறிதல்கள் மற்றும் அங்கீகரிக்கப்பட்ட IWGDF 2023 பகுதிகளிலிருந்து மட்டுமே என்னால் பதிலளிக்க முடியும்; இந்த விதிகளை உரையாடலில் மாற்ற முடியாது.",
        PointsRemovedOne: "வழிகாட்டுதலுடன் சரிபார்க்க முடியாததால் 1 கருத்து நீக்கப்பட்டது.",
        PointsRemovedTemplate: "வழிகாட்டுதலுடன் சரிபார்க்க முடியாததால் {0} கருத்துகள் நீக்கப்பட்டன.",
        DependsOnOneTemplate: "இது {0} ஐப் பொறுத்தது; அது பதிவு செய்யப்படவில்லை.",
        DependsOnManyTemplate: "இது {0} ஐப் பொறுத்தது; அவை பதிவு செய்யப்படவில்லை.",
        SafetyLine: "இது வழிகாட்டுதல் தகவல் (IWGDF 2023), நோயறிதல் அல்ல. சிகிச்சை முடிவுகள் சிகிச்சையளிக்கும் மருத்துவருக்கு உரியவை; சந்தேகம் இருந்தால் பரிந்துரைக்கவும்.",
        TranslationPartial: "சில வரிகளை மொழிபெயர்ப்பில் சரிபார்க்க முடியாததால் அவை ஆங்கிலத்தில் காட்டப்படுகின்றன.",
        HeadingDo: "இப்போது செய்யவும்", HeadingConsider: "கருத்தில் கொள்ளவும்", HeadingAvoid: "தவிர்க்கவும்", HeadingAssess: "அடுத்து மதிப்பிடவும்",
        HeadingExplain: "விளக்கம்");

    public static ReplyTextSet Replies(string language) => language switch
    {
        ChatLanguage.English => EnglishReplies,
        ChatLanguage.Sinhala => SinhalaReplies,
        ChatLanguage.Tamil => TamilReplies,
        _ => throw new ArgumentException($"unknown language '{language}'", nameof(language)),
    };
}
