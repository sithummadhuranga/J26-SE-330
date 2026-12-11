import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../core/ui/ui.dart';
import '../../core/widgets.dart' show MediaFrame;
import '../sync/data/queue_repository.dart';
import 'analysis/wound_analyzer.dart';
import 'assessment_detail_screen.dart';
import 'assessment_draft.dart';
import 'assessment_view.dart';
import 'media_store.dart';

enum StepState { pending, active, done, attention }

class _Step {
  _Step(this.label);

  final String label;
  StepState state = StepState.pending;
  String? note;
}

/// Runs the assessment on this phone and saves it to the encrypted queue, then opens the summary. The guidance is not waited
/// for here: the summary fetches it in the background and says whether it is preparing, offline or ready.
class ProcessingScreen extends StatefulWidget {
  const ProcessingScreen({
    super.key,
    required this.services,
    required this.draft,
    this.openSummaryAfter = const Duration(milliseconds: 700),
  });

  final AppServices services;
  final AssessmentDraft draft;

  /// How long the finished steps stay on screen before the summary opens.
  final Duration openSummaryAfter;

  @override
  State<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends State<ProcessingScreen> {
  // The first four steps are the analyzer's own stages, then saving.
  final _steps = [for (final stage in AnalysisStage.values) _Step(stage.label), _Step('Saved on this phone')];
  bool _finished = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  /// Keeps the photo and the wound outline on this phone under the assessment's id, so the results and the history show the real
  /// photo. The photo is never uploaded. A problem here must never stop the assessment, which is already saved.
  Future<void> _keepPhoto() async {
    final bytes = widget.draft.capture.imageBytes;
    if (bytes == null) return;
    try {
      final source = widget.services.analyzer;
      await widget.services.media.save(
        widget.draft.assessmentId,
        bytes,
        source is WoundOutlineSource ? (source as WoundOutlineSource).takeOutline() : null,
      );
    } catch (_) {}
  }

  void _set(int i, StepState state, [String? note]) {
    if (!mounted) return;
    setState(() {
      _steps[i].state = state;
      _steps[i].note = note;
    });
  }

  Future<void> _run() async {
    if (widget.draft.analytics == null) {
      if (!await _analyse()) {
        if (mounted) setState(() => _finished = true);
        return;
      }
    } else {
      // Analysed already (for example on an earlier try that couldn't save), so don't run it again.
      for (final stage in AnalysisStage.values) {
        _set(stage.index, StepState.done);
      }
    }
    if (!mounted) return;

    _set(4, StepState.active);
    final saveError = await _save();
    if (saveError != null) {
      _set(4, StepState.attention, saveError);
      setState(() => _finished = true);
      return;
    }
    _saved = true;
    await _keepPhoto();
    _set(4, StepState.done);
    if (!mounted) return;
    setState(() => _finished = true);
    await Future<void>.delayed(widget.openSummaryAfter);
    if (mounted) _openSummary();
  }

  void _openSummary() => Navigator.of(context).pushReplacement(
    MaterialPageRoute<void>(
      builder: (_) => AssessmentDetailScreen(
        services: widget.services,
        assessmentId: widget.draft.assessmentId,
        fromNewAssessment: true,
      ),
    ),
  );

  /// Runs the on-device analysis, ticking off each stage as the analyzer reaches it. Returns false if it failed.
  /// Then the failed stage says why, and nothing is saved.
  Future<bool> _analyse() async {
    var active = -1;
    void reached(AnalysisStage stage) {
      for (var i = max(active, 0); i < stage.index; i++) {
        _set(i, StepState.done);
      }
      active = stage.index;
      _set(active, StepState.active);
    }

    try {
      widget.draft.analytics = await runWoundAnalysis(widget.services.analyzer, widget.draft.capture, onStage: reached);
    } on AnalysisFailed catch (e) {
      _set(e.stage?.index ?? max(active, 0), StepState.attention, e.message);
      return false;
    }
    for (var i = max(active, 0); i < AnalysisStage.values.length; i++) {
      _set(i, StepState.done);
    }
    return true;
  }

  /// Null once the event is saved in the queue. Otherwise, a plain explanation of why it wasn't.
  Future<String?> _save() async {
    final s = widget.services;
    final who = await s.cachedClinician();
    if (who == null || who.facilityId.isEmpty) return 'Sign in once on this phone before saving assessments.';
    final draft = widget.draft;
    try {
      await s.queue.enqueue(
        draft.toEvent(
          deviceId: await s.queue.deviceId(),
          facilityId: who.facilityId,
          patientRef: draft.patient?.patientRef ?? s.patients.newPatientRef(),
        ),
      );
      return null;
    } on EnqueueRejected catch (e) {
      return 'Not saved: ${e.errors.first}';
    } catch (_) {
      return 'Could not save on this phone. Go back and try again.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final done = _steps.where((s) => s.state == StepState.done).length;
    final pct = (done / _steps.length * 100).round();
    final reduce = MediaQuery.disableAnimationsOf(context);
    return PopScope(
      canPop: _finished,
      child: Scaffold(
        extendBodyBehindAppBar: true,
        // No way back while it runs: leaving half way would lose the analysis before it is saved.
        appBar: GlassAppBar(title: 'Analyzing Assessment', showBack: _finished),
        body: WoundBackdrop(
          child: BelowGlassAppBar(
            // Short page: every part is built at once, so screen readers reach all of it without scrolling first.
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // The photo on the neutral grey, never on glass (rule 13).
                  MediaFrame(
                    aspectRatio: 16 / 9,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: ColoredBox(
                        color: WoundTokens.imageSurface,
                        child: AssessmentPhoto(
                          store: widget.services.media,
                          assessmentId: widget.draft.assessmentId,
                          bytes: widget.draft.capture.imageBytes,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SurfaceCard(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                    child: Column(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(end: done / _steps.length),
                            duration: reduce ? Duration.zero : const Duration(milliseconds: 400),
                            builder: (context, v, _) => LinearProgressIndicator(
                              value: v,
                              minHeight: 8,
                              color: t.tint,
                              backgroundColor: const Color(0xFFE6EAF0),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _finished ? (_saved ? 'Analysis complete' : 'Not saved') : '$pct% complete',
                          key: const Key('progressLabel'),
                          textAlign: TextAlign.center,
                          style: WoundText.subhead.copyWith(fontWeight: FontWeight.w700, color: t.mutedLabel),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SurfaceCard(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 2),
                    child: Column(
                      children: [
                        for (var i = 0; i < _steps.length; i++)
                          ProgressStep(
                            label: _steps[i].label,
                            status: switch (_steps[i].state) {
                              StepState.pending => StepStatus.pending,
                              StepState.active => StepStatus.active,
                              StepState.done => StepStatus.done,
                              StepState.attention => StepStatus.attention,
                            },
                            statusText: switch (_steps[i].state) {
                              StepState.pending => 'Pending',
                              StepState.active => 'Processing…',
                              StepState.done => 'Completed',
                              StepState.attention => 'Needs attention — ${_steps[i].note}',
                            },
                            statusKey: Key('step-${_steps[i].label}'),
                            last: i == _steps.length - 1,
                          ),
                      ],
                    ),
                  ),
                  if (_finished) ...[
                    const SizedBox(height: 14),
                    if (_saved) ...[
                      // The summary opens by itself; this is for a nurse quicker than the pause.
                      FilledButton(
                        key: const Key('viewResults'),
                        onPressed: _openSummary,
                        child: const Text('View results'),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'The summary opens by itself in a moment.',
                        textAlign: TextAlign.center,
                        style: WoundText.footnote.copyWith(fontSize: 12.5, color: t.secondaryLabel),
                      ),
                    ] else
                      OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
                  ],
                  const SizedBox(height: 14),
                  InlineNotice(
                    text: widget.services.analyzer is SampleWoundAnalyzer
                        ? 'Prototype: calibration, segmentation, measurement and color analysis use demonstration values until '
                              'the on-device pipeline is added. Saving is real, and the guidance is prepared in the background.'
                        : 'The photo was analysed on this phone and was not uploaded. The guidance is prepared in the background.',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
