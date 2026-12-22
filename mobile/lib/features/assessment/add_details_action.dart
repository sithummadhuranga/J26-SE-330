import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../core/ui/ui.dart';
import '../sync/data/app_database.dart';
import 'add_details.dart';
import 'assessment_view.dart';
import 'new_assessment_screen.dart';

/// Under the guidance's "not shown until more is recorded": the way to record what was missing (as the next revision,
/// within [addDetailsWindow] of the visit), or why it can't be done here; and, when the healing trajectory is withheld,
/// a follow-up assessment of the same wound. Pops the guidance with true once a revision is saved, so the summary
/// fetches the new guidance.
class AddDetailsAction extends StatelessWidget {
  const AddDetailsAction({
    super.key,
    required this.services,
    required this.payload,
    this.unlocks = const {},
    this.order = const [],
    this.offerFollowUp = false,
    this.clock = DateTime.now,
  });

  final AppServices services;

  /// The guidance shown (its caseId and revision say which assessment and revision it is for).
  final Map<String, dynamic> payload;

  /// How many withheld recommendations each field holds back.
  final Map<String, int> unlocks;

  /// The service's nextBestAssessment order.
  final List<String> order;

  /// True when the healing trajectory is withheld, which only a follow-up assessment can provide.
  final bool offerFollowUp;

  final DateTime Function() clock;

  Stream<List<QueuedEvent>> _rows(String assessmentId) {
    final db = services.db;
    return (db.select(db.woundEventQueue)..where((q) => q.assessmentId.equals(assessmentId))).watch();
  }

  @override
  Widget build(BuildContext context) {
    final assessmentId = payload['caseId'];
    final revision = payload['revision'];
    if (assessmentId is! String || revision is! int) return const SizedBox.shrink();
    return StreamBuilder<List<QueuedEvent>>(
      stream: _rows(assessmentId),
      builder: (context, snap) {
        final rows = snap.data;
        if (rows == null) return const SizedBox.shrink();
        final check = AddDetailsCheck.of(rows, revision, clock());
        final t = context.tokens;
        final why = switch (check.block) {
          null => null,
          AddDetailsBlock.notOnThisPhone =>
            'This assessment was captured on another phone; details can be added there.',
          AddDetailsBlock.notLatest => 'A newer revision of this assessment has its own guidance.',
          AddDetailsBlock.waiting => 'Updated guidance for the added details is on its way.',
          AddDetailsBlock.nothingMissing => null,
          AddDetailsBlock.tooLate =>
            'More than 24 hours have passed since this visit, so details can no longer be added to it. Record new '
                'findings in a follow-up assessment.',
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (check.allowed) ...[
              FilledButton.icon(
                key: const Key('addDetails'),
                onPressed: () async {
                  final saved = await AddDetailsScreen.open(
                    context,
                    AddDetailsScreen(
                      services: services,
                      latest: check.latest!,
                      missing: check.missing,
                      deadline: check.deadline!,
                      unlocks: unlocks,
                      order: order,
                      clock: clock,
                    ),
                  );
                  if (saved && context.mounted) Navigator.of(context).pop(true);
                },
                icon: const Icon(Icons.edit_note_rounded, size: 20),
                label: const Text('Add missing details'),
              ),
              const SizedBox(height: 6),
              Text(
                'Questions not recorded at the visit, until ${formatDeadline(check.deadline!)} (24 hours after the visit).',
                key: const Key('addDetailsUntil'),
                textAlign: TextAlign.center,
                style: WoundText.footnote.copyWith(color: t.secondaryLabel),
              ),
            ] else if (why != null)
              Text(
                why,
                key: const Key('addDetailsBlocked'),
                style: WoundText.footnote.copyWith(color: t.mutedLabel),
              ),
            if (offerFollowUp && check.latest != null) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const Key('startFollowUp'),
                onPressed: () async {
                  final earlier = AssessmentView(check.latest!);
                  final patient = await services.patients.byRef(earlier.patientRef);
                  if (!context.mounted) return;
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => NewAssessmentScreen(services: services, patient: patient, followUpOf: earlier),
                    ),
                  );
                },
                icon: const Icon(Icons.add_a_photo_outlined, size: 20),
                label: const Text('Start follow-up of this wound'),
              ),
            ],
          ],
        );
      },
    );
  }
}
