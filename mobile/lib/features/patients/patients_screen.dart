import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../core/ui/ui.dart' hide SyncStatus;
import '../../core/widgets.dart' show InitialsAvatar, formatDate;
import '../sync/data/app_database.dart';
import 'add_patient_screen.dart';
import 'patient_detail_screen.dart';

/// The patients on this phone, shown by the label the clinician gave them. No personal details are kept.
class PatientsScreen extends StatefulWidget {
  const PatientsScreen({super.key, required this.services});

  final AppServices services;

  @override
  State<PatientsScreen> createState() => _PatientsScreenState();
}

class _PatientsScreenState extends State<PatientsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final glass = OutlineInputBorder(
      borderRadius: BorderRadius.circular(27),
      borderSide: BorderSide(color: t.cardRim),
    );
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
            child: BandHeader(
              title: 'Patients',
              trailing: IconButton.filled(
                key: const Key('addPatient'),
                tooltip: 'Add patient',
                style: IconButton.styleFrom(
                  backgroundColor: t.primary,
                  foregroundColor: t.onPrimary,
                  minimumSize: const Size(48, 48),
                ),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<PatientLocalData>(builder: (_) => AddPatientScreen(services: widget.services)),
                ),
                icon: const Icon(Icons.add_rounded, size: 26),
              ),
            ),
          ),
          // Search stays under the title so it's always within reach. The notice and the list scroll.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              key: const Key('patientSearch'),
              style: WoundText.callout.copyWith(color: t.label),
              decoration: InputDecoration(
                hintText: 'Search label or ID',
                fillColor: t.cell.withValues(alpha: t.card.a == 1 ? 1 : 0.7),
                constraints: const BoxConstraints(minHeight: 54),
                prefixIcon: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Icon(WoundIcons.search, color: t.secondaryLabel),
                ),
                border: glass,
                enabledBorder: glass,
                focusedBorder: glass.copyWith(borderSide: BorderSide(color: t.tint, width: 1.5)),
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              children: [
                const InlineNotice(
                  icon: WoundIcons.lock,
                  text:
                      'Patients are shown by a label you choose, such as initials or a bed number. '
                      'No names or contact details are stored.',
                ),
                const SizedBox(height: 14),
                StreamBuilder<List<PatientLocalData>>(
                  stream: widget.services.patients.watchAll(),
                  builder: (context, snap) {
                    final all = snap.data ?? const <PatientLocalData>[];
                    final list = all
                        .where((p) => p.displayAlias.toLowerCase().contains(_query) || p.patientRef.contains(_query))
                        .toList();
                    if (list.isEmpty) {
                      return StateCard.empty(
                        icon: WoundIcons.patients,
                        title: all.isEmpty ? 'No patients yet' : 'No patients found',
                        body: all.isEmpty
                            ? 'Add a patient to link their assessments together.'
                            : 'Try a different search, or add a new patient.',
                      );
                    }
                    return Column(
                      children: [
                        for (final p in list)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: SurfaceCard(
                              key: Key('patient-${p.patientRef}'),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              semanticLabel: '${p.displayAlias}, ${p.patientRef}, added ${formatDate(p.createdAt)}',
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => PatientDetailScreen(services: widget.services, patient: p),
                                ),
                              ),
                              child: Row(
                                children: [
                                  PatientInitials(p.displayAlias),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p.displayAlias,
                                          style: WoundText.subhead.copyWith(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            color: t.label,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${p.patientRef} · added ${formatDate(p.createdAt)}',
                                          style: WoundText.footnote.copyWith(color: t.secondaryLabel),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(WoundIcons.chevronRight, color: t.secondaryLabel),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A patient's initials on the blue tint (never a name, rule 10).
class PatientInitials extends StatelessWidget {
  const PatientInitials(this.label, {super.key, this.size = 46});

  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: t.tintFill, shape: BoxShape.circle),
        child: Text(
          InitialsAvatar.initialsOf(label),
          style: WoundText.chip.copyWith(fontSize: size * 0.33, fontWeight: FontWeight.w700, color: t.onTintFill),
        ),
      ),
    );
  }
}
