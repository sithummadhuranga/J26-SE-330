import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../core/ui/ui.dart';
import '../../core/widgets.dart' show InitialsAvatar;
import '../patients/add_patient_screen.dart';
import '../sync/data/app_database.dart';
import 'assessment_draft.dart';
import 'assessment_view.dart';
import 'capture_screen.dart';
import 'clinical_labels.dart';
import 'foot_site_screen.dart';

/// Starts an assessment. The clinician can pick a patient, answers the clinical questions (in the form language chosen
/// in Settings), marks the ulcer site on the foot map, then captures the wound. The round camera button stays in reach
/// so the photo is never a long scroll away; if questions are still unanswered it says which before going on.
///
/// A question nobody has answered shows no choice and a "Not answered" tag, so a skipped question doesn't look like a
/// chosen "Not recorded". Both are still saved as `not_recorded` (§3): which questions were touched is kept on this
/// screen only and never saved or sent.
class NewAssessmentScreen extends StatefulWidget {
  const NewAssessmentScreen({super.key, required this.services, this.patient, this.followUpOf});

  final AppServices services;

  /// Already filled in when the assessment was started from a patient's record.
  final PatientLocalData? patient;

  /// Set when started as the follow-up of an earlier assessment's wound (from its guidance), so the healing trend can be
  /// worked out; the nurse can still switch to a new wound.
  final AssessmentView? followUpOf;

  /// The questions in the order they appear: the ulcer site, then the clinical assessment.
  static const questions = [
    'ulcerLocation',
    'pedalPulses',
    'protectiveSensation',
    'probeToBone',
    'infectionGrade',
    'toeDeformity',
    'previousPlantarUlcer',
  ];

  @override
  State<NewAssessmentScreen> createState() => _NewAssessmentScreenState();
}

class _NewAssessmentScreenState extends State<NewAssessmentScreen> {
  late final AssessmentDraft _draft = AssessmentDraft(patient: widget.patient);
  late final _assessmentId = TextEditingController(text: AssessmentView.displayIdOf(_draft.assessmentId));
  AssessmentView? _followUpOf;

  /// The questions the clinician has answered on this screen ("Not recorded" chosen counts). Not saved anywhere.
  final _answered = <String>{};

  /// Where each question is, to scroll to the first unanswered one.
  final _anchors = {for (final q in NewAssessmentScreen.questions) q: GlobalKey()};

  List<String> get _unanswered => [
    for (final q in NewAssessmentScreen.questions)
      if (!_answered.contains(q)) q,
  ];

  @override
  void initState() {
    super.initState();
    if (widget.followUpOf case final earlier?) _followUp(earlier);
  }

  @override
  void dispose() {
    _assessmentId.dispose();
    super.dispose();
  }

  /// Makes this assessment a follow-up of [earlier]'s wound. The same wound is at the same site, so the site is copied
  /// when none is chosen yet (a copied site counts as answered); the nurse can still change it.
  void _followUp(AssessmentView earlier) {
    _followUpOf = earlier;
    _draft.followUpWoundId = earlier.woundId;
    if (_draft.ulcerLocation == ClinicalLabels.notRecorded) {
      _draft.ulcerLocation = earlier.clinical('ulcerLocation');
      if (_draft.ulcerLocation != ClinicalLabels.notRecorded) _answered.add('ulcerLocation');
    }
  }

  Future<void> _pickSite() async {
    final code = await FootSiteScreen.pick(
      context,
      initial: _draft.ulcerLocation,
      language: widget.services.formLanguage.value,
    );
    if (code != null && mounted) {
      setState(() {
        _draft.ulcerLocation = code;
        _answered.add('ulcerLocation');
      });
    }
  }

  // Earlier assessments (of the linked patient, when there is one), one per wound, newest first.
  Future<void> _pickEarlierWound() async {
    final views = AssessmentView.latestPerAssessment(
      await widget.services.queue.all(),
    ).where((v) => _draft.patient == null || v.patientRef == _draft.patient!.patientRef).toList();
    final seen = <String>{};
    final perWound = [
      for (final v in views)
        if (seen.add(v.woundId)) v,
    ];
    if (!mounted) return;
    final picked = await showWoundSheet<AssessmentView>(
      context: context,
      large: false,
      builder: (_) => _EarlierWoundPicker(views: perWound),
    );
    if (picked == null || !mounted) return;
    setState(() => _followUp(picked));
  }

  Future<void> _pickPatient() async {
    final picked = await showWoundSheet<_PatientChoice>(
      context: context,
      large: false,
      builder: (_) => _PatientPicker(services: widget.services),
    );
    if (picked == null || !mounted) return;
    if (picked.addNew) {
      final created = await Navigator.of(
        context,
      ).push<PatientLocalData>(MaterialPageRoute(builder: (_) => AddPatientScreen(services: widget.services)));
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

  /// On to the photo. With questions unanswered it first says which, and what that means; the clinician can go on
  /// (they are saved as not recorded) or go back to the first one. Answering is never forced.
  Future<void> _continue() async {
    final unanswered = _unanswered;
    if (unanswered.isEmpty) return _capture();
    final names = [for (final q in unanswered) ClinicalLabels.field(q).en].join(', ');
    final n = unanswered.length;
    var goOn = false;
    await showWoundActionSheet(
      context: context,
      title: '$n ${n == 1 ? 'question' : 'questions'} not answered',
      messageKey: const Key('unansweredMessage'),
      message:
          '$names. ${n == 1 ? 'It will' : 'They will'} be saved as Not recorded, and guidance that depends on '
          '${n == 1 ? 'it' : 'them'} will be withheld.',
      actions: [
        SheetAction(key: const Key('continueToPhoto'), label: 'Continue to photo', onPressed: () => goOn = true),
      ],
      cancelLabel: 'Answer ${n == 1 ? 'it' : 'them'}',
    );
    if (!mounted) return;
    if (goOn) return _capture();
    final target = _anchors[unanswered.first]!.currentContext;
    if (target != null && target.mounted) {
      await Scrollable.ensureVisible(
        target,
        alignment: 0.1,
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : WoundMotion.medium,
      );
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<FormLanguage>(
    valueListenable: widget.services.formLanguage,
    builder: (context, language, _) => _form(context, language),
  );

  Widget _form(BuildContext context, FormLanguage language) {
    final t = context.tokens;
    final p = _draft.patient;
    final left = _unanswered.length;
    final total = NewAssessmentScreen.questions.length;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const GlassAppBar(title: 'New Assessment'),
      // The way on to the photo, always in reach; the badge counts the questions not answered yet.
      floatingActionButton: FloatingActionButton(
        key: const Key('toPhoto'),
        onPressed: _continue,
        tooltip: left == 0 ? 'Continue to photo' : 'Continue to photo, $left not answered',
        backgroundColor: t.primary,
        foregroundColor: t.onPrimary,
        shape: const CircleBorder(),
        child: Badge(
          isLabelVisible: left > 0,
          label: Text('$left', key: const Key('unansweredCount')),
          backgroundColor: t.warning,
          offset: const Offset(10, -10),
          child: const Icon(Icons.photo_camera_outlined, size: 26),
        ),
      ),
      body: WoundBackdrop(
        // Every field is built at once (the form is short): screen readers and tests reach each one.
        child: BelowGlassAppBar(
          child: SingleChildScrollView(
            // Room at the bottom so the round button never covers the last buttons.
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _FieldLabel('Assessment ID'),
                      TextField(
                        enabled: false,
                        controller: _assessmentId,
                        style: WoundText.mono.copyWith(fontSize: 15, color: t.mutedLabel),
                        decoration: InputDecoration(fillColor: t.cellSecondary),
                      ),
                      const SizedBox(height: 16),
                      const _FieldLabel('Patient (optional)'),
                      if (p == null)
                        FilledButton.icon(
                          key: const Key('linkPatient'),
                          style: FilledButton.styleFrom(backgroundColor: t.tintFill, foregroundColor: t.onTintFill),
                          onPressed: _pickPatient,
                          icon: const Icon(Icons.link_rounded, size: 20),
                          label: const Text('Link patient'),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEAF0F7),
                            borderRadius: BorderRadius.circular(WoundRadii.notice),
                          ),
                          child: Row(
                            children: [
                              _Avatar(p.displayAlias, onWhite: true),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.displayAlias,
                                      key: const Key('linkedPatient'),
                                      style: WoundText.subhead.copyWith(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: t.label,
                                      ),
                                    ),
                                    Text(
                                      p.patientRef,
                                      style: WoundText.mono.copyWith(fontSize: 12.5, color: t.secondaryLabel),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                key: const Key('unlinkPatient'),
                                tooltip: 'Unlink',
                                onPressed: () => setState(() => _draft.patient = null),
                                icon: Icon(Icons.link_off_rounded, size: 20, color: t.mutedLabel),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _Progress(answered: total - left, total: total),
                const SizedBox(height: 16),
                const SectionLabel('Wound'),
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _WoundChoice(
                        language: language,
                        followUpOf: _followUpOf,
                        onNew: () => setState(() {
                          _followUpOf = null;
                          _draft.followUpWoundId = null;
                        }),
                        onFollowUp: _pickEarlierWound,
                      ),
                      const SizedBox(height: 14),
                      KeyedSubtree(
                        key: _anchors['ulcerLocation'],
                        child: UlcerSiteField(
                          code: _draft.ulcerLocation,
                          answered: _answered.contains('ulcerLocation'),
                          language: language,
                          onTap: _pickSite,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const SectionLabel('Clinical assessment'),
                SurfaceCard(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (field, value, set) in <(String, String, void Function(String))>[
                        ('pedalPulses', _draft.pedalPulses, (v) => _draft.pedalPulses = v),
                        ('protectiveSensation', _draft.protectiveSensation, (v) => _draft.protectiveSensation = v),
                        ('probeToBone', _draft.probeToBone, (v) => _draft.probeToBone = v),
                        ('infectionGrade', _draft.infectionGrade, (v) => _draft.infectionGrade = v),
                        ('toeDeformity', _draft.toeDeformity, (v) => _draft.toeDeformity = v),
                        ('previousPlantarUlcer', _draft.previousPlantarUlcer, (v) => _draft.previousPlantarUlcer = v),
                      ]) ...[
                        KeyedSubtree(
                          key: _anchors[field],
                          child: ChoiceQuestion(
                            key: Key(field),
                            field: field,
                            value: value,
                            answered: _answered.contains(field),
                            language: language,
                            onChanged: (v) => setState(() {
                              set(v);
                              _answered.add(field);
                            }),
                          ),
                        ),
                        const SizedBox(height: 18),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const InlineNotice(
                  icon: WoundIcons.lock,
                  text:
                      'Only the information needed for wound assessment is collected. Linking a patient is '
                      'optional; patients are shown by the label you choose, never by name.',
                ),
                const SizedBox(height: 16),
                const SectionLabel('Image source'),
                FilledButton.icon(
                  key: const Key('takePhoto'),
                  onPressed: _continue,
                  icon: const Icon(Icons.photo_camera_outlined, size: 20),
                  label: const Text('Take Photo'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _continue,
                  icon: const Icon(Icons.image_outlined, size: 20),
                  label: const Text('Choose from Device'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A field's label (`.lbl`): 13.5 SemiBold, muted.
class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: WoundText.fieldLabel.copyWith(color: context.tokens.mutedLabel)),
  );
}

/// A question's name in the form language (`.lbl`), the English term under it in Sinhala or Tamil (13, secondary),
/// and a "Not answered" tag until the clinician answers it.
class _QuestionLabel extends StatelessWidget {
  const _QuestionLabel(this.field, this.language, {required this.answered});

  final String field;
  final FormLanguage language;
  final bool answered;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final name = ClinicalLabels.field(field);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name.main(language), style: WoundText.fieldLabel.copyWith(color: t.mutedLabel)),
                if (name.sub(language) case final sub?) ...[
                  const SizedBox(height: 2),
                  Text(sub, style: WoundText.footnote.copyWith(color: t.secondaryLabel)),
                ],
              ],
            ),
          ),
          if (!answered) ...[const SizedBox(width: 8), _NotAnsweredTag(key: Key('notAnswered-$field'))],
        ],
      ),
    );
  }
}

/// The small grey tag on a question nobody has answered yet. Grey, not orange: leaving a question is allowed.
class _NotAnsweredTag extends StatelessWidget {
  const _NotAnsweredTag({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: t.neutralFill, borderRadius: BorderRadius.circular(8)),
      child: Text('Not answered', style: WoundText.chip.copyWith(fontSize: 11.5, color: t.neutral)),
    );
  }
}

/// How many questions are answered, with a thin bar; what is left is saved as not recorded.
class _Progress extends StatelessWidget {
  const _Progress({required this.answered, required this.total});

  final int answered;
  final int total;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final left = total - answered;
    return Semantics(
      container: true,
      child: Column(
        key: const Key('answeredProgress'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '$answered of $total questions answered',
            style: WoundText.subhead.copyWith(fontSize: 14, fontWeight: FontWeight.w600, color: t.label),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : answered / total,
              minHeight: 6,
              color: t.tint,
              backgroundColor: t.fill,
            ),
          ),
          if (left > 0) ...[
            const SizedBox(height: 6),
            Text(
              'Questions left unanswered are saved as Not recorded.',
              style: WoundText.footnote.copyWith(color: t.secondaryLabel),
            ),
          ],
        ],
      ),
    );
  }
}

/// A 40 px initials circle: deep blue on the blue tint, or on white inside the linked-patient strip.
class _Avatar extends StatelessWidget {
  const _Avatar(this.label, {this.onWhite = false});

  final String label;
  final bool onWhite;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ExcludeSemantics(
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: onWhite ? Colors.white : t.tintFill, shape: BoxShape.circle),
        child: Text(
          InitialsAvatar.initialsOf(label),
          style: WoundText.chip.copyWith(fontSize: 13.5, fontWeight: FontWeight.w700, color: t.onTintFill),
        ),
      ),
    );
  }
}

/// One question with its answers as equal choices, each in the form language (with the English term under it in
/// Sinhala or Tamil). "Not recorded" is always offered and never treated as "no" (§3). Until [answered], no choice is
/// highlighted, even though the value is still `not_recorded`.
class ChoiceQuestion extends StatelessWidget {
  const ChoiceQuestion({
    super.key,
    required this.field,
    required this.value,
    required this.language,
    required this.onChanged,
    this.answered = true,
    this.offerNotRecorded = true,
  });

  final String field;
  final String value;
  final FormLanguage language;
  final ValueChanged<String> onChanged;

  /// False while the clinician hasn't touched this question on this screen.
  final bool answered;

  /// False when adding missing details later: choosing "Not recorded" again would add nothing.
  final bool offerNotRecorded;

  @override
  Widget build(BuildContext context) {
    final name = ClinicalLabels.field(field);
    // Five answers do not fit one row on a phone: they wrap, three to a row.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _QuestionLabel(field, language, answered: answered),
        ChoiceGrid<String>(
          semanticLabel: answered ? name.en : '${name.en}, not answered',
          choices: [
            for (final v in ClinicalLabels.choices[field]!)
              if (offerNotRecorded || v != ClinicalLabels.notRecorded)
                Choice(v, ClinicalLabels.answer(v).main(language), ClinicalLabels.answer(v).sub(language)),
          ],
          selected: answered ? value : null,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

/// New wound, or a follow-up of an earlier one (so the healing trend compares the same wound).
class _WoundChoice extends StatelessWidget {
  const _WoundChoice({required this.language, required this.followUpOf, required this.onNew, required this.onFollowUp});

  final FormLanguage language;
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
            child: ChoiceButton(
              key: const Key('newWound'),
              en: ClinicalLabels.newWound.main(language),
              second: ClinicalLabels.newWound.sub(language),
              selected: followUpOf == null,
              onPressed: onNew,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ChoiceButton(
              key: const Key('followUpWound'),
              en: ClinicalLabels.followUp.main(language),
              second: ClinicalLabels.followUp.sub(language),
              selected: followUpOf != null,
              onPressed: onFollowUp,
            ),
          ),
        ],
      ),
      if (followUpOf != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 10, 2, 0),
          child: Text(
            'Same wound as ${followUpOf!.displayId} (${_date(followUpOf!.capturedAt)})',
            key: const Key('followUpOf'),
            style: WoundText.footnote.copyWith(color: context.tokens.mutedLabel),
          ),
        ),
    ],
  );
}

String _date(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// The ulcer site as chosen on the foot map, or "not recorded", or "no site chosen" before it is answered; a tap opens
/// the map.
class UlcerSiteField extends StatelessWidget {
  const UlcerSiteField({
    super.key,
    required this.code,
    required this.answered,
    required this.language,
    required this.onTap,
  });

  final String code;
  final bool answered;
  final FormLanguage language;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final field = ClinicalLabels.field('ulcerLocation');
    final site = ClinicalLabels.site(code);
    final title = answered ? site.main(language) : 'No site chosen';
    final sub = answered ? site.sub(language) : 'Tap to mark it on the foot map';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _QuestionLabel('ulcerLocation', language, answered: answered),
        Pressable(
          key: const Key('ulcerSite'),
          onPressed: onTap,
          semanticLabel: '${field.en}: ${answered ? site.en : 'not answered'}. Open the foot map.',
          excludeChildSemantics: true,
          borderRadius: BorderRadius.circular(WoundRadii.notice),
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: t.cell.withValues(alpha: t.card.a == 1 ? 1 : 0.7),
              borderRadius: BorderRadius.circular(WoundRadii.notice),
              border: Border.all(color: t.card.a == 1 ? t.cardRim : Colors.white.withValues(alpha: 0.9)),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: t.tintFill, shape: BoxShape.circle),
                  child: Icon(
                    !answered || code == ClinicalLabels.notRecorded
                        ? Icons.add_location_alt_outlined
                        : Icons.location_on_rounded,
                    size: 21,
                    color: t.tint,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: WoundText.subhead.copyWith(fontSize: 15, fontWeight: FontWeight.w700, color: t.label),
                      ),
                      if (sub != null) Text(sub, style: WoundText.footnote.copyWith(color: t.secondaryLabel)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Foot map',
                  style: WoundText.subhead.copyWith(fontSize: 14, fontWeight: FontWeight.w700, color: t.tint),
                ),
                Icon(WoundIcons.chevronRight, color: t.tint),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Earlier assessments, one per wound, to follow up.
class _EarlierWoundPicker extends StatelessWidget {
  const _EarlierWoundPicker({required this.views});

  final List<AssessmentView> views;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetHeader(
            title: 'Follow up which wound?',
            trailing: SheetCloseButton(label: 'Close'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
            child: views.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(
                      'No earlier assessment on this phone. Choose New wound.',
                      textAlign: TextAlign.center,
                      style: WoundText.subhead.copyWith(color: t.secondaryLabel),
                    ),
                  )
                : ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.5),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: views.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final v = views[i];
                        final site = ClinicalLabels.site(v.clinical('ulcerLocation'));
                        return SurfaceCard(
                          key: Key('earlier-${v.displayId}'),
                          onPressed: () => Navigator.pop(context, v),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      v.displayId,
                                      style: WoundText.subhead.copyWith(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: t.label,
                                      ),
                                    ),
                                    Text(
                                      '${_date(v.capturedAt)} · ${site.en}',
                                      style: WoundText.footnote.copyWith(color: t.secondaryLabel),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                '${(v.areaMm2 / 100).toStringAsFixed(2)} cm²',
                                style: WoundText.areaChip.copyWith(fontSize: 14, color: t.label),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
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
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pill = OutlineInputBorder(borderRadius: BorderRadius.circular(25), borderSide: BorderSide.none);
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SheetHeader(
              title: 'Link patient',
              trailing: SheetCloseButton(label: 'Close'),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    style: WoundText.callout.copyWith(color: t.label),
                    decoration: InputDecoration(
                      hintText: 'Search label or ID',
                      fillColor: t.separator,
                      prefixIcon: Icon(WoundIcons.search, color: t.secondaryLabel),
                      border: pill,
                      enabledBorder: pill,
                      focusedBorder: pill.copyWith(borderSide: BorderSide(color: t.tint, width: 1.5)),
                    ),
                    onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.4),
                    child: StreamBuilder<List<PatientLocalData>>(
                      stream: widget.services.patients.watchAll(),
                      builder: (context, snap) {
                        final list = (snap.data ?? const <PatientLocalData>[])
                            .where(
                              (p) => p.displayAlias.toLowerCase().contains(_query) || p.patientRef.contains(_query),
                            )
                            .toList();
                        if (list.isEmpty) {
                          return Padding(
                            padding: const EdgeInsets.all(10),
                            child: Text(
                              'No patients found. Add one below.',
                              textAlign: TextAlign.center,
                              style: WoundText.subhead.copyWith(color: t.secondaryLabel),
                            ),
                          );
                        }
                        return ListView.separated(
                          shrinkWrap: true,
                          itemCount: list.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, i) => SurfaceCard(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            onPressed: () => Navigator.pop(context, _PatientChoice.patient(list[i])),
                            child: Row(
                              children: [
                                _Avatar(list[i].displayAlias),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    list[i].displayAlias,
                                    style: WoundText.subhead.copyWith(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: t.label,
                                    ),
                                  ),
                                ),
                                Text(
                                  list[i].patientRef,
                                  style: WoundText.mono.copyWith(fontSize: 12, color: t.secondaryLabel),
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
                    onPressed: () => Navigator.pop(context, const _PatientChoice.addNew()),
                    icon: const Icon(Icons.person_add_alt_rounded, size: 20),
                    label: const Text('Add new patient'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
