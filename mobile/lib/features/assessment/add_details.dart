import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../app/app_services.dart';
import '../../core/ui/ui.dart';
import '../sync/data/app_database.dart';
import '../sync/data/tables.dart';
import 'assessment_view.dart';
import 'clinical_labels.dart';
import 'foot_site_screen.dart';
import 'new_assessment_screen.dart';

/// How long after the visit (the assessment's capturedAt) missing details may still be added to it. After that the
/// findings describe a later state of the wound, so they belong in a follow-up assessment instead.
///
/// PROJECT POLICY, not a guideline threshold: agreed by Member 3 on 22 Dec 2026 for the prototype. IWGDF gives no such
/// window. Change it only with the team's agreement.
const addDetailsWindow = Duration(hours: 24);

/// Why missing details can't be added to an assessment, when they can't.
enum AddDetailsBlock {
  /// The assessment was not captured on this phone (its guidance arrived through the facility's shared changes).
  notOnThisPhone,

  /// This guidance is for an older revision; a newer one exists.
  notLatest,

  /// A newer revision is still waiting for its guidance.
  waiting,

  /// Every question was answered at the visit.
  nothingMissing,

  /// More than [addDetailsWindow] has passed since the visit.
  tooLate,
}

/// Whether missing details can be added to an assessment, and which questions they are.
@immutable
class AddDetailsCheck {
  const AddDetailsCheck._(this.block, this.latest, this.missing, this.deadline);

  /// Null when details can be added.
  final AddDetailsBlock? block;

  /// The assessment's latest revision on this phone, when there is one.
  final QueuedEvent? latest;

  /// The questions still not recorded, in the order of [NewAssessmentScreen.questions].
  final List<String> missing;

  /// When the window closes (capturedAt + [addDetailsWindow]); null when there is no revision on this phone.
  final DateTime? deadline;

  bool get allowed => block == null;

  /// Decides from this phone's queue rows for the assessment, for guidance of revision [guidanceRevision].
  /// Only the latest revision, captured on this phone, with its guidance back, within the window, can be completed.
  static AddDetailsCheck of(List<QueuedEvent> rows, int guidanceRevision, DateTime now) {
    if (rows.isEmpty) return const AddDetailsCheck._(AddDetailsBlock.notOnThisPhone, null, [], null);
    final latest = rows.reduce((a, b) => a.revision >= b.revision ? a : b);
    final view = AssessmentView(latest);
    final deadline = view.capturedAt.add(addDetailsWindow);
    final missing = [
      for (final q in NewAssessmentScreen.questions)
        if (view.clinical(q) == ClinicalLabels.notRecorded) q,
    ];
    AddDetailsBlock? block;
    if (latest.revision > guidanceRevision) {
      block = latest.status == QueueStatus.complete ? AddDetailsBlock.notLatest : AddDetailsBlock.waiting;
    } else if (latest.status != QueueStatus.complete) {
      block = AddDetailsBlock.waiting;
    } else if (missing.isEmpty) {
      block = AddDetailsBlock.nothingMissing;
    } else if (now.isAfter(deadline)) {
      block = AddDetailsBlock.tooLate;
    }
    return AddDetailsCheck._(block, latest, missing, deadline);
  }
}

/// The next revision of [event]: a new event id, revision + 1, and [answers] written into clinicalAssessment. Only
/// questions still not recorded may be answered (filling missing details never changes a recorded answer); everything
/// else — wound, patient, photo analytics, capture time — stays exactly as it was.
Map<String, dynamic> nextRevision(Map<String, dynamic> event, Map<String, String> answers, {String? eventId}) {
  final next = jsonDecode(jsonEncode(event)) as Map<String, dynamic>;
  final clinical = next['clinicalAssessment'] as Map<String, dynamic>;
  for (final MapEntry(:key, :value) in answers.entries) {
    if (value == ClinicalLabels.notRecorded) continue; // adds nothing
    final before = clinical[key] as String? ?? ClinicalLabels.notRecorded;
    if (before != ClinicalLabels.notRecorded) {
      throw ArgumentError.value(key, 'answers', 'was recorded at the visit and is not changed here');
    }
    clinical[key] = value;
  }
  next['eventId'] = eventId ?? const Uuid().v7();
  next['revision'] = (event['revision'] as int) + 1;
  return next;
}

/// Adds the questions not recorded at the visit to an assessment, as its next revision, so the guidance they held back
/// can be shown. Recorded answers are not shown for change here. Each question says how much guidance it unlocks;
/// any left untouched stay not recorded.
class AddDetailsScreen extends StatefulWidget {
  const AddDetailsScreen({
    super.key,
    required this.services,
    required this.latest,
    required this.missing,
    required this.deadline,
    this.unlocks = const {},
    this.order = const [],
    this.clock = DateTime.now,
  });

  final AppServices services;

  /// The latest revision, whose answers are kept.
  final QueuedEvent latest;

  /// The questions still not recorded.
  final List<String> missing;

  /// When the window closes; checked again at save.
  final DateTime deadline;

  /// How many withheld recommendations each field holds back, from the guidance's `withheld`.
  final Map<String, int> unlocks;

  /// The service's nextBestAssessment order; these questions come first.
  final List<String> order;

  final DateTime Function() clock;

  /// Opens the screen; true when a revision was saved.
  static Future<bool> open(BuildContext context, AddDetailsScreen screen) async =>
      await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => screen)) ?? false;

  @override
  State<AddDetailsScreen> createState() => _AddDetailsScreenState();
}

class _AddDetailsScreenState extends State<AddDetailsScreen> {
  final _answers = <String, String>{};
  bool _saving = false;
  String? _problem;

  late final List<String> _questions = [
    for (final q in widget.order)
      if (widget.missing.contains(q)) q,
    for (final q in widget.missing)
      if (!widget.order.contains(q)) q,
  ];

  late final Map<String, dynamic> _event = jsonDecode(widget.latest.payloadJson) as Map<String, dynamic>;

  Future<void> _pickSite(FormLanguage language) async {
    final code = await FootSiteScreen.pick(context, language: language);
    // "Not recorded" from the map adds nothing here, so it leaves the question unanswered.
    if (code != null && code != ClinicalLabels.notRecorded && mounted) {
      setState(() => _answers['ulcerLocation'] = code);
    }
  }

  Future<void> _save() async {
    if (widget.clock().isAfter(widget.deadline)) {
      setState(
        () => _problem =
            'More than 24 hours have passed since this visit, so details can no longer be added. '
            'Record new findings in a follow-up assessment.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _problem = null;
    });
    try {
      await widget.services.queue.enqueue(nextRevision(_event, _answers));
      widget.services.scheduler.onSaved();
      if (mounted) Navigator.of(context).pop(true);
    } on Exception catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _problem = 'Not saved: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<FormLanguage>(
    valueListenable: widget.services.formLanguage,
    builder: (context, language, _) => _page(context, language),
  );

  Widget _page(BuildContext context, FormLanguage language) {
    final t = context.tokens;
    final n = _answers.length;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const GlassAppBar(title: 'Add missing details'),
      bottomNavigationBar: StickyActionBar(
        status: Text(
          _problem ??
              (n == 0
                  ? 'Answer at least one question to update the guidance.'
                  : '$n ${n == 1 ? 'answer' : 'answers'} to add. Saved as revision ${widget.latest.revision + 1}.'),
          key: const Key('addDetailsStatus'),
          textAlign: TextAlign.center,
          style: WoundText.footnote.copyWith(
            fontWeight: FontWeight.w600,
            color: _problem == null ? t.secondaryLabel : t.warning,
          ),
        ),
        child: FilledButton.icon(
          key: const Key('saveDetails'),
          onPressed: n == 0 || _saving ? null : _save,
          icon: const Icon(Icons.check_rounded, size: 20),
          label: const Text('Save and update guidance'),
        ),
      ),
      body: WoundBackdrop(
        child: BelowGlassAppBar(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InlineNotice(
                  icon: Icons.history_edu_outlined,
                  text:
                      'Only questions not recorded at the visit can be added, until ${formatDeadline(widget.deadline)} '
                      '(24 hours after the visit). The answers already given, the photo and the measurements stay as '
                      'they are. The first guidance is kept in the record.',
                ),
                const SizedBox(height: 16),
                const SectionLabel('Not recorded at the visit'),
                SurfaceCard(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final q in _questions) ...[
                        if (widget.unlocks[q] case final count?)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(
                              'Unlocks $count withheld ${count == 1 ? 'recommendation' : 'recommendations'}',
                              key: Key('unlocks-$q'),
                              style: WoundText.footnote.copyWith(fontWeight: FontWeight.w700, color: t.tint),
                            ),
                          ),
                        if (q == 'ulcerLocation')
                          UlcerSiteField(
                            key: const Key('addSite'),
                            code: _answers[q] ?? ClinicalLabels.notRecorded,
                            answered: _answers.containsKey(q),
                            language: language,
                            onTap: () => _pickSite(language),
                          )
                        else
                          ChoiceQuestion(
                            key: Key('add-$q'),
                            field: q,
                            value: _answers[q] ?? ClinicalLabels.notRecorded,
                            answered: _answers.containsKey(q),
                            language: language,
                            offerNotRecorded: false,
                            onChanged: (v) => setState(() => _answers[q] = v),
                          ),
                        const SizedBox(height: 18),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A deadline as the nurse reads it: local day/month/year hour:minute.
String formatDeadline(DateTime d) {
  final l = d.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(l.day)}/${two(l.month)}/${l.year} ${two(l.hour)}:${two(l.minute)}';
}
