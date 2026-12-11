import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../core/ui/ui.dart' hide SyncStatus;
import '../../core/widgets.dart' show formatDate;
import 'patients_screen.dart' show PatientInitials;
import '../assessment/new_assessment_screen.dart';
import '../home/home_screen.dart';
import '../sync/data/app_database.dart';

class PatientDetailScreen extends StatelessWidget {
  const PatientDetailScreen({super.key, required this.services, required this.patient});

  final AppServices services;
  final PatientLocalData patient;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const GlassAppBar(title: 'Patient Record'),
      body: WoundBackdrop(
        child: BelowGlassAppBar(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              SurfaceCard(
                child: Row(
                  children: [
                    PatientInitials(patient.displayAlias, size: 58),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            patient.displayAlias,
                            style: WoundText.title3.copyWith(fontSize: 20, fontWeight: FontWeight.w700, color: t.label),
                          ),
                          const SizedBox(height: 2),
                          Text(patient.patientRef, style: WoundText.mono.copyWith(color: t.secondaryLabel)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              StreamBuilder<PatientLocalData?>(
                stream: (services.db.select(
                  services.db.patientLocal,
                )..where((p) => p.patientRef.equals(patient.patientRef))).watchSingleOrNull(),
                builder: (context, snap) {
                  final p = snap.data ?? patient;
                  return SurfaceCard(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                    child: Column(
                      children: [
                        KvRow(
                          label: 'Patient ID',
                          value: Text(p.patientRef, style: WoundText.mono.copyWith(color: t.label)),
                        ),
                        const KvDivider(),
                        KvRow(label: 'Added', value: Text(formatDate(p.createdAt))),
                        const KvDivider(),
                        KvRow(
                          label: 'Facility record',
                          value: p.aliasSyncedAt == null
                              ? const StatusBadge(
                                  'Waiting to sync',
                                  tone: StatusTone.warning,
                                  icon: Icons.schedule_rounded,
                                )
                              : const StatusBadge('Shared', tone: StatusTone.success, icon: Icons.check_rounded),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
              const SectionLabel('Linked assessments'),
              RecentAssessments(services: services, patientRef: patient.patientRef),
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const Key('newAssessmentForPatient'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => NewAssessmentScreen(services: services, patient: patient),
                  ),
                ),
                icon: const Icon(Icons.add_rounded),
                label: const Text('New assessment for this patient'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
