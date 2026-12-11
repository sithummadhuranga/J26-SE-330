import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../patients/add_patient_screen.dart';
import '../sync/data/app_database.dart';
import 'assessment_draft.dart';
import 'assessment_view.dart';
import 'capture_screen.dart';
import 'clinical_labels.dart';
import 'foot_site_screen.dart';

/// Starts an assessment. The clinician can pick a patient, answers the clinical questions (English, with Sinhala or
/// Tamil under each), marks the ulcer site on the foot map, then captures the wound.
class NewAssessmentScreen extends StatefulWidget {
  const NewAssessmentScreen({super.key, required this.services, this.patient});

  final AppServices services;

  /// Already filled in when the assessment was started from a patient's record.
  final PatientLocalData? patient;

  @override
  State<NewAssessmentScreen> createState() => _NewAssessmentScreenState();
}

class _NewAssessmentScreenState extends State<NewAssessmentScreen> {
  late final AssessmentDraft _draft = AssessmentDraft(patient: widget.patient);
  SecondLanguage _language = SecondLanguage.sinhala;
  AssessmentView? _followUpOf;

  Future<void> _pickSite() async {
    final code = await FootSiteScreen.pick(
      context,
      initial: _draft.ulcerLocation,
      language: _language,
    );
    if (code != null && mounted) setState(() => _draft.ulcerLocation = code);
  }

  // Earlier assessments (of the linked patient, when there is one), one per wound, newest first.
  Future<void> _pickEarlierWound() async {
    final views =
        AssessmentView.latestPerAssessment(await widget.services.queue.all())
            .where(
              (v) =>
                  _draft.patient == null ||
                  v.patientRef == _draft.patient!.patientRef,
            )
            .toList();
    final seen = <String>{};
    final perWound = [
      for (final v in views)
        if (seen.add(v.woundId)) v,
    ];
    if (!mounted) return;
    final picked = await showModalBottomSheet<AssessmentView>(
      context: context,
      backgroundColor: WoundColors.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(WoundRadii.l)),
      ),
      builder: (_) => _EarlierWoundPicker(views: perWound, language: _language),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _followUpOf = picked;
      _draft.followUpWoundId = picked.woundId;
      // The same wound is at the same site; the nurse can still change it.
      if (_draft.ulcerLocation == ClinicalLabels.notRecorded) {
        _draft.ulcerLocation = picked.clinical('ulcerLocation');
      }
    });
  }

  Future<void> _pickPatient() async {
    final picked = await showModalBottomSheet<_PatientChoice>(
      context: context,
      isScrollControlled: true,
      backgroundColor: WoundColors.bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(WoundRadii.l)),
      ),
      builder: (_) => _PatientPicker(services: widget.services),
    );
    if (picked == null || !mounted) return;
    if (picked.addNew) {
      final created = await Navigator.of(context).push<PatientLocalData>(
        MaterialPageRoute(
          builder: (_) => AddPatientScreen(services: widget.services),
        ),
      );
      if (created != null) setState(() => _draft.patient = created);
    } else {
      setState(() => _draft.patient = picked.patient);
    }
  }

  void _capture() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => CaptureScreen(services: widget.services, draft: _draft),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = _draft.patient;
    return Scaffold(
      appBar: AppBar(
        title: const Text('New Assessment'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: SegmentedButton<SecondLanguage>(
              key: const Key('secondLanguage'),
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: const [
                ButtonSegment(
                  value: SecondLanguage.sinhala,
                  label: Text('සිං'),
                ),
                ButtonSegment(value: SecondLanguage.tamil, label: Text('த')),
              ],
              selected: {_language},
              onSelectionChanged: (v) => setState(() => _language = v.first),
            ),
          ),
        ],
      ),
      // Every field is built at once (the form is short): screen readers and tests reach each one.
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const FieldLabel('Assessment ID'),
            TextField(
              enabled: false,
              controller: TextEditingController(
                text: AssessmentView.displayIdOf(_draft.assessmentId),
              ),
              decoration: const InputDecoration(
                filled: true,
                fillColor: WoundColors.surfaceAlt,
              ),
            ),
            const SizedBox(height: 18),
            const FieldLabel('Patient (optional)'),
            if (p == null)
              OutlinedButton.icon(
                key: const Key('linkPatient'),
                onPressed: _pickPatient,
                icon: const Icon(Icons.link_rounded, size: 18),
                label: const Text('Link patient'),
              )
            else
              WoundCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    InitialsAvatar(p.displayAlias, size: 34),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.displayAlias,
                            key: const Key('linkedPatient'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            p.patientRef,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const Key('unlinkPatient'),
                      tooltip: 'Unlink',
                      onPressed: () => setState(() => _draft.patient = null),
                      icon: const Icon(
                        Icons.link_off_rounded,
                        size: 18,
                        color: WoundColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 22),
            const SectionTitle('Wound'),
            _WoundChoice(
              followUpOf: _followUpOf,
              onNew: () => setState(() {
                _followUpOf = null;
                _draft.followUpWoundId = null;
              }),
              onFollowUp: _pickEarlierWound,
            ),
            const SizedBox(height: 14),
            _SiteField(
              code: _draft.ulcerLocation,
              language: _language,
              onTap: _pickSite,
            ),
            const SizedBox(height: 22),
            const SectionTitle('Clinical assessment'),
            for (final (field, value, set)
                in <(String, String, void Function(String))>[
                  (
                    'pedalPulses',
                    _draft.pedalPulses,
                    (v) => _draft.pedalPulses = v,
                  ),
                  (
                    'protectiveSensation',
                    _draft.protectiveSensation,
                    (v) => _draft.protectiveSensation = v,
                  ),
                  (
                    'probeToBone',
                    _draft.probeToBone,
                    (v) => _draft.probeToBone = v,
                  ),
                  (
                    'infectionGrade',
                    _draft.infectionGrade,
                    (v) => _draft.infectionGrade = v,
                  ),
                  (
                    'toeDeformity',
                    _draft.toeDeformity,
                    (v) => _draft.toeDeformity = v,
                  ),
                  (
                    'previousPlantarUlcer',
                    _draft.previousPlantarUlcer,
                    (v) => _draft.previousPlantarUlcer = v,
                  ),
                ]) ...[
              ChoiceQuestion(
                key: Key(field),
                field: field,
                value: value,
                language: _language,
                onChanged: (v) => setState(() => set(v)),
              ),
              const SizedBox(height: 14),
            ],
            const SizedBox(height: 18),
            const NoticeStrip(
              'Only the information needed for wound assessment is collected. Linking a patient is '
              'optional; patients are shown by the label you choose, never by name.',
            ),
            const SizedBox(height: 22),
            const SectionTitle('Image source'),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(WoundRadii.m),
                boxShadow: WoundShadows.accent,
              ),
              child: FilledButton.icon(
                key: const Key('takePhoto'),
                onPressed: _capture,
                icon: const Icon(Icons.photo_camera_outlined, size: 20),
                label: const Text('Take Photo'),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _capture,
              icon: const Icon(Icons.image_outlined, size: 20),
              label: const Text('Choose from Device'),
            ),
          ],
        ),
      ),
    );
  }
}

/// One question with its answers as equal choices, each in English with the second language under it. "Not recorded"
/// is always offered and never treated as "no" (§3).
class ChoiceQuestion extends StatelessWidget {
  const ChoiceQuestion({
    super.key,
    required this.field,
    required this.value,
    required this.language,
    required this.onChanged,
  });

  final String field;
  final String value;
  final SecondLanguage language;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final options = ClinicalLabels.choices[field]!;
    final name = ClinicalLabels.field(field);
    // Five answers do not fit one row on a phone: they wrap, three to a row.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(name.en),
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            name.second(language),
            style: const TextStyle(
              fontSize: 12,
              color: WoundColors.textSecondary,
            ),
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final perRow = options.length <= 3 ? options.length : 3;
            final width = (constraints.maxWidth - 8 * (perRow - 1)) / perRow;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final v in options)
                  SizedBox(
                    width: width,
                    child: _Choice(
                      text: ClinicalLabels.answer(v).en,
                      second: ClinicalLabels.answer(v).second(language),
                      selected: value == v,
                      onTap: () => onChanged(v),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.text,
    required this.second,
    required this.selected,
    required this.onTap,
  });

  final String text;
  final String second;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? WoundColors.accentSoft : WoundColors.surface,
    borderRadius: BorderRadius.circular(WoundRadii.field),
    child: InkWell(
      borderRadius: BorderRadius.circular(WoundRadii.field),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(WoundRadii.field),
          border: Border.all(
            color: selected ? WoundColors.accent : WoundColors.borderStrong,
            width: selected ? 1.8 : 1.5,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: selected
                    ? WoundColors.accentDark
                    : WoundColors.textSecondary,
              ),
            ),
            WholeWordsText(
              second,
              style: TextStyle(
                fontSize: 10.5,
                color: selected
                    ? WoundColors.accentDark
                    : WoundColors.textTertiary,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Centred text that wraps only between words: when one word is wider than the box (long Tamil words in a third of the
/// row), the font shrinks until that word fits, instead of the word being split across lines.
@visibleForTesting
class WholeWordsText extends StatelessWidget {
  const WholeWordsText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scaler = MediaQuery.textScalerOf(context);
      var widest = 0.0;
      for (final word in text.split(RegExp(r'\s+'))) {
        final painter = TextPainter(
          text: TextSpan(text: word, style: style),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
        )..layout();
        if (painter.width > widest) widest = painter.width;
        painter.dispose();
      }
      final fits = !constraints.hasBoundedWidth || widest <= constraints.maxWidth;
      final size = fits ? style.fontSize! : style.fontSize! * constraints.maxWidth / widest * 0.98;
      return Text(text, textAlign: TextAlign.center, style: style.copyWith(fontSize: size));
    },
  );
}

/// New wound, or a follow-up of an earlier one (so the healing trend compares the same wound).
class _WoundChoice extends StatelessWidget {
  const _WoundChoice({
    required this.followUpOf,
    required this.onNew,
    required this.onFollowUp,
  });

  final AssessmentView? followUpOf;
  final VoidCallback onNew;
  final VoidCallback onFollowUp;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: _Choice(
              key: const Key('newWound'),
              text: 'New wound',
              second: 'නව වණයක් · புதிய புண்',
              selected: followUpOf == null,
              onTap: onNew,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _Choice(
              key: const Key('followUpWound'),
              text: 'Follow-up',
              second: 'පසු විපරම · தொடர் கண்காணிப்பு',
              selected: followUpOf != null,
              onTap: onFollowUp,
            ),
          ),
        ],
      ),
      if (followUpOf != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'Same wound as ${followUpOf!.displayId} (${_date(followUpOf!.capturedAt)})',
            key: const Key('followUpOf'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
    ],
  );
}

String _date(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// The ulcer site as chosen on the foot map, or "not recorded"; a tap opens the map.
class _SiteField extends StatelessWidget {
  const _SiteField({
    required this.code,
    required this.language,
    required this.onTap,
  });

  final String code;
  final SecondLanguage language;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final field = ClinicalLabels.field('ulcerLocation');
    final site = ClinicalLabels.site(code);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(field.en),
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            field.second(language),
            style: const TextStyle(
              fontSize: 12,
              color: WoundColors.textSecondary,
            ),
          ),
        ),
        WoundCard(
          key: const Key('ulcerSite'),
          onTap: onTap,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(
                code == ClinicalLabels.notRecorded ? Icons.add_location_alt_outlined : Icons.location_on_rounded,
                color: WoundColors.accent,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      site.en,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      site.second(language),
                      style: const TextStyle(
                        fontSize: 12,
                        color: WoundColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Text(
                'Foot map',
                style: TextStyle(
                  color: WoundColors.accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: WoundColors.accent,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Earlier assessments, one per wound, to follow up.
class _EarlierWoundPicker extends StatelessWidget {
  const _EarlierWoundPicker({required this.views, required this.language});

  final List<AssessmentView> views;
  final SecondLanguage language;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Follow up which wound?',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 10),
          if (views.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'No earlier assessment on this phone. Choose New wound.',
                textAlign: TextAlign.center,
              ),
            )
          else
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.5,
              ),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: views.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final v = views[i];
                  final site = ClinicalLabels.site(v.clinical('ulcerLocation'));
                  return WoundCard(
                    key: Key('earlier-${v.displayId}'),
                    onTap: () => Navigator.pop(context, v),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                v.displayId,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${_date(v.capturedAt)} · ${site.en}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        Text('${(v.areaMm2 / 100).toStringAsFixed(2)} cm²'),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    ),
  );
}

class _PatientChoice {
  const _PatientChoice.patient(this.patient) : addNew = false;
  const _PatientChoice.addNew() : patient = null, addNew = true;

  final PatientLocalData? patient;
  final bool addNew;
}

class _PatientPicker extends StatefulWidget {
  const _PatientPicker({required this.services});

  final AppServices services;

  @override
  State<_PatientPicker> createState() => _PatientPickerState();
}

class _PatientPickerState extends State<_PatientPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: WoundColors.borderStrong,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text('Link patient', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(
              hintText: 'Search label or ID',
              prefixIcon: Icon(
                Icons.search_rounded,
                color: WoundColors.textTertiary,
              ),
            ),
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
          ),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.4,
            ),
            child: StreamBuilder<List<PatientLocalData>>(
              stream: widget.services.patients.watchAll(),
              builder: (context, snap) {
                final list = (snap.data ?? const <PatientLocalData>[])
                    .where(
                      (p) =>
                          p.displayAlias.toLowerCase().contains(_query) ||
                          p.patientRef.contains(_query),
                    )
                    .toList();
                if (list.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'No patients found. Add one below.',
                      textAlign: TextAlign.center,
                    ),
                  );
                }
                return ListView.separated(
                  shrinkWrap: true,
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) => WoundCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    onTap: () =>
                        Navigator.pop(context, _PatientChoice.patient(list[i])),
                    child: Row(
                      children: [
                        InitialsAvatar(list[i].displayAlias, size: 34),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            list[i].displayAlias,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text(
                          list[i].patientRef,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('addPatientFromPicker'),
            onPressed: () =>
                Navigator.pop(context, const _PatientChoice.addNew()),
            icon: const Icon(Icons.person_add_alt_rounded, size: 18),
            label: const Text('Add new patient'),
          ),
        ],
      ),
    ),
  );
}
