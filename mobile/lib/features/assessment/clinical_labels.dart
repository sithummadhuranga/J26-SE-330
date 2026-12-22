/// The nurse form's words in English, Sinhala and Tamil. The codes are the contract's words and are what is saved and
/// sent; only the names shown change with the language, so a translation can never change the guidance.
///
/// REVIEW NEEDED: the Sinhala and Tamil names are drafts (Member 3, 26 Oct 2026). A native-speaking nurse or doctor
/// must check them before clinical use. Terms with no common local word keep the English term in brackets.
library;

/// The language the form is shown in, chosen in Settings. English shows English only; Sinhala and Tamil show that
/// language with the English term under it, because the translations are drafts (see REVIEW NEEDED above).
enum FormLanguage { english, sinhala, tamil }

/// One name in three languages.
class Trilingual {
  const Trilingual(this.en, this.si, this.ta);

  final String en;
  final String si;
  final String ta;

  /// The name to show first in [language].
  String main(FormLanguage language) => switch (language) {
    FormLanguage.english => en,
    FormLanguage.sinhala => si,
    FormLanguage.tamil => ta,
  };

  /// The line under it: the English term in Sinhala or Tamil, nothing in English.
  String? sub(FormLanguage language) => language == FormLanguage.english ? null : en;
}

abstract final class ClinicalLabels {
  static const notRecorded = 'not_recorded';

  /// New wound or a follow-up of an earlier one (not a contract field: it decides the woundId).
  static const newWound = Trilingual('New wound', 'නව වණයක්', 'புதிய புண்');
  static const followUp = Trilingual('Follow-up', 'පසු විපරම', 'தொடர் கண்காணிப்பு');

  /// The form's questions.
  static const fields = <String, Trilingual>{
    'ulcerLocation': Trilingual('Ulcer site', 'වණය ඇති ස්ථානය', 'புண் உள்ள இடம்'),
    'pedalPulses': Trilingual('Pedal pulses', 'පාදයේ නාඩි වැටීම (pedal pulses)', 'பாத நாடித் துடிப்பு (pedal pulses)'),
    'protectiveSensation': Trilingual('Protective sensation', 'ආරක්ෂිත සංවේදනය', 'பாதுகாப்பு உணர்வு'),
    'probeToBone': Trilingual('Probe-to-bone test', 'අස්ථියට ළඟාවීමේ පරීක්ෂණය (probe-to-bone)', 'எலும்பு தொடு சோதனை (probe-to-bone)'),
    'infectionGrade': Trilingual('Infection grade (IWGDF/IDSA)', 'ආසාදන මට්ටම (IWGDF/IDSA)', 'தொற்று நிலை (IWGDF/IDSA)'),
    'toeDeformity': Trilingual('Toe deformity', 'ඇඟිලි විකෘතිය', 'கால்விரல் குறைபாடு'),
    'previousPlantarUlcer': Trilingual('Earlier ulcer on the sole (healed)', 'යටිපතුලේ පෙර වණයක් (සුව වූ)', 'உள்ளங்காலில் முன்பு புண் (ஆறியது)'),
  };

  /// Each question's answers, in the order shown; not recorded is always last and never means "no".
  static const choices = <String, List<String>>{
    'pedalPulses': ['present', 'absent', notRecorded],
    'protectiveSensation': ['present', 'absent', notRecorded],
    'probeToBone': ['present', 'absent', notRecorded],
    'infectionGrade': ['uninfected', 'mild', 'moderate', 'severe', notRecorded],
    'toeDeformity': ['flexible', 'rigid', 'none', notRecorded],
    'previousPlantarUlcer': ['yes', 'no', notRecorded],
  };

  static const _answers = <String, Trilingual>{
    'present': Trilingual('Present', 'ඇත', 'உள்ளது'),
    'absent': Trilingual('Absent', 'නැත', 'இல்லை'),
    'uninfected': Trilingual('Uninfected', 'ආසාදනය නැත', 'தொற்று இல்லை'),
    'mild': Trilingual('Mild', 'මෘදු', 'லேசானது'),
    'moderate': Trilingual('Moderate', 'මධ්‍යස්ථ', 'மிதமானது'),
    'severe': Trilingual('Severe', 'දරුණු', 'கடுமையானது'),
    'flexible': Trilingual('Flexible', 'නම්‍යශීලී', 'நெகிழ்வானது'),
    'rigid': Trilingual('Rigid', 'දෘඩ', 'விறைப்பானது'),
    'none': Trilingual('None', 'නැත', 'இல்லை'),
    'yes': Trilingual('Yes', 'ඔව්', 'ஆம்'),
    'no': Trilingual('No', 'නැත', 'இல்லை'),
    notRecorded: Trilingual('Not recorded', 'සටහන් කර නැත', 'பதிவு செய்யப்படவில்லை'),
  };

  /// The foot map's sites: the short name drawn on the foot, and the full name shown when chosen.
  static const sites = <String, (String short, Trilingual full)>{
    'plantar_hallux': ('Big toe', Trilingual('Big toe, sole side (hallux)', 'මහපට ඇඟිල්ල, යටිපැත්ත', 'பெருவிரல், அடிப்பக்கம்')),
    'plantar_lesser_toes': ('Toes 2–5', Trilingual('Toes 2–5, sole side', 'පා ඇඟිලි 2–5, යටිපැත්ත', 'கால்விரல்கள் 2–5, அடிப்பக்கம்')),
    'plantar_first_metatarsal_head': ('1st MTH', Trilingual('Ball under the big toe (1st metatarsal head)', 'මහපට ඇඟිල්ල යට බෝලය (1st metatarsal head)', 'பெருவிரலின் கீழ் பந்து (1st metatarsal head)')),
    'plantar_lesser_metatarsal_heads': ('MTH 2–5', Trilingual('Ball under toes 2–5 (metatarsal heads 2–5)', 'ඇඟිලි 2–5 යට බෝලය (metatarsal heads 2–5)', 'கால்விரல்கள் 2–5 கீழ் பந்து (metatarsal heads 2–5)')),
    'plantar_forefoot_other': ('Forefoot', Trilingual('Other part of the front sole', 'ඉදිරි යටිපතුලේ වෙනත් කොටසක්', 'முன் உள்ளங்காலின் பிற பகுதி')),
    'plantar_midfoot': ('Midfoot', Trilingual('Middle of the sole (midfoot)', 'යටිපතුලේ මැද කොටස', 'உள்ளங்காலின் நடுப்பகுதி')),
    'plantar_hindfoot': ('Heel', Trilingual('Heel', 'විලුඹ', 'குதிகால்')),
    'apex_hallux': ('Big toe tip', Trilingual('Tip of the big toe', 'මහපට ඇඟිල්ලේ තුඩ', 'பெருவிரல் நுனி')),
    'apex_lesser_toes': ('Toe tips', Trilingual('Tips of toes 2–5', 'ඇඟිලි 2–5 තුඩු', 'கால்விரல்கள் 2–5 நுனிகள்')),
    'dorsal': ('Top', Trilingual('Top of the foot (dorsal)', 'පාදයේ උඩ පැත්ත', 'பாதத்தின் மேல் பகுதி')),
    'medial': ('Inner side', Trilingual('Inner side of the foot (medial)', 'පාදයේ ඇතුළු පැත්ත', 'பாதத்தின் உட்பக்கம்')),
    'lateral': ('Outer side', Trilingual('Outer side of the foot (lateral)', 'පාදයේ පිටත පැත්ත', 'பாதத்தின் வெளிப்பக்கம்')),
    'interdigital': ('Between toes', Trilingual('Between the toes', 'ඇඟිලි අතර', 'கால்விரல்களுக்கு இடையில்')),
  };

  static Trilingual field(String field) => fields[field] ?? (throw ArgumentError.value(field, 'field'));

  static Trilingual answer(String code) => _answers[code] ?? (throw ArgumentError.value(code, 'code'));

  /// A site's full name; not recorded has its own words.
  static Trilingual site(String code) =>
      code == notRecorded ? _answers[notRecorded]! : (sites[code]?.$2 ?? (throw ArgumentError.value(code, 'code')));
}
