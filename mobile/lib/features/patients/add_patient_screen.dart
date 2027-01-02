import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../core/ui/ui.dart' hide SyncStatus;
import '../sync/data/patient_repository.dart';

/// Adds a patient using just a label, and the phone makes up a pseudonymous id. Closes with the new patient.
class AddPatientScreen extends StatefulWidget {
  const AddPatientScreen({super.key, required this.services});

  final AppServices services;

  @override
  State<AddPatientScreen> createState() => _AddPatientScreenState();
}

class _AddPatientScreenState extends State<AddPatientScreen> {
  final _label = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final created = await widget.services.patients.create(_label.text);
      widget.services.scheduler.onSaved(); // the label reaches the server with the next sync
      if (mounted) Navigator.pop(context, created);
    } on ArgumentError catch (e) {
      setState(() => _error = e.message as String);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const GlassAppBar(title: 'Add Patient'),
      body: WoundBackdrop(
        child: BelowGlassAppBar(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
            children: [
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text('Patient label', style: WoundText.fieldLabel.copyWith(color: t.mutedLabel)),
                    ),
                    TextField(
                      key: const Key('patientLabel'),
                      controller: _label,
                      autofocus: true,
                      maxLength: PatientRepository.maxAliasLength,
                      textCapitalization: TextCapitalization.characters,
                      style: WoundText.callout.copyWith(color: t.label),
                      decoration: InputDecoration(hintText: 'e.g. A.F. — bed 12', errorText: _error, counterText: ''),
                      onSubmitted: (_) => _busy ? null : _save(),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Use initials or a bed number, not the full name.',
                      style: WoundText.footnote.copyWith(color: t.secondaryLabel),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const InlineNotice(
                icon: WoundIcons.lock,
                text:
                    'The phone creates a pseudonymous patient ID. Only this label is shared with clinicians at your facility; '
                    'it never leaves with the assessment data or reaches the guidance service.',
              ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('savePatient'),
                onPressed: _busy ? null : _save,
                child: const Text('Save patient'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
