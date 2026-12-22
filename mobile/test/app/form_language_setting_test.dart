import 'package:flutter_test/flutter_test.dart';
import 'package:melanin_wound_cdss/app/form_language_setting.dart';
import 'package:melanin_wound_cdss/features/assessment/clinical_labels.dart';
import 'package:melanin_wound_cdss/features/sync/auth/auth_session.dart';

void main() {
  test('English until a language is chosen; the choice is saved and read back', () async {
    final store = MemorySecretStore();
    final setting = FormLanguageSetting(store);
    await setting.load();
    expect(setting.value, FormLanguage.english);

    await setting.choose(FormLanguage.sinhala);
    expect(setting.value, FormLanguage.sinhala);
    final next = FormLanguageSetting(store);
    await next.load();
    expect(next.value, FormLanguage.sinhala);
  });

  test('an unknown saved value falls back to English', () async {
    final store = MemorySecretStore()..values['form_language_v1'] = 'klingon';
    final setting = FormLanguageSetting(store);
    await setting.load();
    expect(setting.value, FormLanguage.english);
  });

  test('English shows one line; Sinhala and Tamil show that language with the English term under it', () {
    final pulses = ClinicalLabels.field('pedalPulses');
    expect(pulses.main(FormLanguage.english), 'Pedal pulses');
    expect(pulses.sub(FormLanguage.english), isNull);
    expect(pulses.main(FormLanguage.sinhala), pulses.si);
    expect(pulses.sub(FormLanguage.sinhala), 'Pedal pulses');
    expect(pulses.main(FormLanguage.tamil), pulses.ta);
    expect(pulses.sub(FormLanguage.tamil), 'Pedal pulses');
  });
}
