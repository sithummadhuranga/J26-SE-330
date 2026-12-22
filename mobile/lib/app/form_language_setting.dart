import 'package:flutter/foundation.dart';

import '../features/assessment/clinical_labels.dart';
import '../features/sync/auth/auth_session.dart';

/// The form language chosen in Settings, remembered on this phone. It only changes the words shown on the form and the
/// foot map; the answers saved and synced are the contract's codes in every language, so it can't change the guidance.
///
/// Kept in the phone's [SecretStore] (the Keystore), which the app already uses, rather than adding a package for one
/// value. It is not a secret and is not cleared at sign-out.
class FormLanguageSetting extends ValueNotifier<FormLanguage> {
  /// With no [store] (tests) the choice lasts only while the app runs.
  FormLanguageSetting([this._store]) : super(FormLanguage.english);

  final SecretStore? _store;

  static const _key = 'form_language_v1';

  /// Reads the saved choice. A missing or unreadable value leaves English.
  Future<void> load() async {
    try {
      final saved = await _store?.read(_key);
      value = FormLanguage.values.firstWhere((l) => l.name == saved, orElse: () => FormLanguage.english);
    } on Exception {
      value = FormLanguage.english;
    }
  }

  /// Shows [language] at once and saves it. A failed save keeps it for this run.
  Future<void> choose(FormLanguage language) async {
    value = language;
    try {
      await _store?.write(_key, language.name);
    } on Exception {
      // Kept for this run; the next start shows the last saved choice.
    }
  }

  /// The name in Settings, in its own script.
  static String nameOf(FormLanguage language) => switch (language) {
    FormLanguage.english => 'English',
    FormLanguage.sinhala => 'සිංහල (Sinhala)',
    FormLanguage.tamil => 'தமிழ் (Tamil)',
  };
}
