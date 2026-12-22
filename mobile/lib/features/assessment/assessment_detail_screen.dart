import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show BooleanExpressionOperators, OrderingTerm;
import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../core/ui/ui.dart';
import '../../core/widgets.dart' show BadgeTone, InitialsAvatar, MediaFrame, formatArea, formatDate, formatTime;
import '../recommendations/guidance_screen.dart';
import '../sync/data/app_database.dart';
import '../sync/data/tables.dart';
import '../sync/engine/sync_engine.dart';
import 'analysis/wound_analyzer.dart';
import 'assessment_view.dart';
import 'clinical_labels.dart';
import 'guidance_status.dart';
import 'media_store.dart';

/// The assessment summary, with measurements, answers, sync status and a link to the guidance.
/// Everything updates live.
class AssessmentDetailScreen extends StatefulWidget {
  const AssessmentDetailScreen({
    super.key,
    required this.services,
    required this.assessmentId,
    this.fromNewAssessment = false,
    this.guidanceRetry = const Duration(seconds: 3),
    this.guidanceSlowRetry = const Duration(seconds: 15),
    this.guidanceSlowAfter = const Duration(minutes: 1),
  });

  final AppServices services;
  final String assessmentId;

  /// While the guidance has not arrived, the screen syncs every [guidanceRetry], and every [guidanceSlowRetry] once it has
  /// waited [guidanceSlowAfter], so a phone left on this screen does not keep the server busy.
  final Duration guidanceRetry;
  final Duration guidanceSlowRetry;
  final Duration guidanceSlowAfter;

  /// True when we got here from "View results" at the end of a new assessment. Then we offer a "Done" button
  /// that goes back to Home.
  final bool fromNewAssessment;

  @override
  State<AssessmentDetailScreen> createState() => _AssessmentDetailScreenState();
}

class _AssessmentDetailScreenState extends State<AssessmentDetailScreen> {
  bool _segmentation = false;

  // The background fetch of the guidance: the last sync's result, and when the waiting began.
  SyncReport? _lastSync;
  final _waitingSince = DateTime.now();
  Timer? _next;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _fetchGuidance();
  }

  @override
  void dispose() {
    _disposed = true;
    _next?.cancel();
    super.dispose();
  }

  bool get _slow => DateTime.now().difference(_waitingSince) >= widget.guidanceSlowAfter;

  /// Syncs until this assessment's guidance is on the phone, the server refused it, or the screen closes.
  Future<void> _fetchGuidance() async {
    if (_disposed || !await _stillWaiting()) return;
    final report = await widget.services.scheduler.syncNow();
    if (_disposed) return;
    setState(() => _lastSync = report);
    if (!await _stillWaiting() || _disposed) return;
    _next = Timer(_slow ? widget.guidanceSlowRetry : widget.guidanceRetry, _fetchGuidance);
  }

  Future<bool> _stillWaiting() async {
    final db = widget.services.db;
    final latest =
        await (db.select(db.woundEventQueue)
              ..where((q) => q.assessmentId.equals(widget.assessmentId))
              ..orderBy([(q) => OrderingTerm.desc(q.revision)])
              ..limit(1))
            .getSingleOrNull();
    if (latest == null || !guidanceExpected(latest.status)) return false;
    final advice = await (db.select(
      db.recommendationLocal,
    )..where((r) => r.assessmentId.equals(widget.assessmentId) & r.revision.equals(latest.revision))).getSingleOrNull();
    return advice == null;
  }

  Stream<List<QueuedEvent>> _rows() {
    final db = widget.services.db;
    return (db.select(db.woundEventQueue)
          ..where((q) => q.assessmentId.equals(widget.assessmentId))
          ..orderBy([(q) => OrderingTerm.desc(q.revision)]))
        .watch();
  }

  /// The newest guidance on the phone for this assessment. While a newer revision (added details) waits for its own,
  /// this is the earlier revision's, so the clinician never loses the guidance they had.
  Stream<RecommendationLocalData?> _newestAdvice() {
    final db = widget.services.db;
    return (db.select(db.recommendationLocal)
          ..where((r) => r.assessmentId.equals(widget.assessmentId))
          ..orderBy([(r) => OrderingTerm.desc(r.revision)])
          ..limit(1))
        .watchSingleOrNull();
  }

  /// After details were added from the guidance: fetch the new revision's guidance.
  void _restartFetch() {
    _next?.cancel();
    _fetchGuidance();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<QueuedEvent>>(
    stream: _rows(),
    builder: (context, snap) {
      final t = context.tokens;
      final rows = snap.data;
      if (rows == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
      if (rows.isEmpty) {
        return Scaffold(
          extendBodyBehindAppBar: true,
          appBar: const GlassAppBar(title: 'Assessment'),
          body: WoundBackdrop(
            child: BelowGlassAppBar(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: StateCard(icon: WoundIcons.doc, title: 'Not found.'),
                ),
              ),
            ),
          ),
        );
      }
      final v = AssessmentView(rows.first);
      return Scaffold(
        extendBodyBehindAppBar: true,
        appBar: GlassAppBar(
          title: widget.fromNewAssessment ? 'Assessment Summary' : v.displayId,
          showBack: !widget.fromNewAssessment,
          actions: [
            if (widget.fromNewAssessment)
              TextButton(
                key: const Key('done'),
                onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
                child: const Text('Done', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
          ],
        ),
        // The guidance button stays in reach at the bottom while the summary scrolls (§6 sticky action bar).
        bottomNavigationBar: StreamBuilder<RecommendationLocalData?>(
          stream: _newestAdvice(),
          builder: (context, adviceSnap) => _GuidanceButton(
            advice: adviceSnap.data,
            revision: v.revision,
            status: v.status,
            lastSync: _lastSync,
            slow: _slow,
            onOpen: (advice) async {
              final added = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => GuidanceScreen(
                    services: widget.services,
                    payload: jsonDecode(advice.payloadJson) as Map<String, dynamic>,
                    receivedAt: advice.receivedAt,
                  ),
                ),
              );
              if (added == true && mounted) _restartFetch();
            },
          ),
        ),
        body: WoundBackdrop(
          child: BelowGlassAppBar(
            // Short page: every part is built at once, so screen readers reach all of it without scrolling first.
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FutureBuilder<PatientLocalData?>(
                    future: widget.services.patients.byRef(v.patientRef),
                    builder: (context, p) => SurfaceCard(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Row(
                        children: [
                          ExcludeSemantics(
                            child: Container(
                              width: 34,
                              height: 34,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: t.tintFill, shape: BoxShape.circle),
                              child: Text(
                                p.data == null ? '–' : InitialsAvatar.initialsOf(p.data!.displayAlias),
                                style: WoundText.chip.copyWith(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: t.onTintFill,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              p.data?.displayAlias ?? 'Unlinked case',
                              style: WoundText.subhead.copyWith(fontWeight: FontWeight.w700, color: t.label),
                            ),
                          ),
                          Flexible(
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 28),
                              padding: const EdgeInsets.symmetric(horizontal: 11),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: t.neutralFill,
                                borderRadius: BorderRadius.circular(WoundRadii.chip),
                              ),
                              child: Text(
                                v.patientRef,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: WoundText.mono.copyWith(fontSize: 12.5, color: t.neutral),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SegmentedControl<bool>(
                    semanticLabel: 'Image view',
                    segments: const [Segment(false, 'Original'), Segment(true, 'Segmentation')],
                    selected: _segmentation,
                    onChanged: (s) => setState(() => _segmentation = s),
                  ),
                  const SizedBox(height: 14),
                  FutureBuilder<AssessmentMedia?>(
                    future: widget.services.media.load(v.assessmentId),
                    builder: (context, media) {
                      final real = media.data;
                      // The photo on the neutral grey, never on glass (rule 13).
                      return MediaFrame(
                        aspectRatio: 4 / 3,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(22),
                          child: ColoredBox(
                            color: WoundTokens.imageSurface,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                if (real != null)
                                  AssessmentPhoto(
                                    store: widget.services.media,
                                    assessmentId: v.assessmentId,
                                    showOutline: _segmentation,
                                    cacheWidth: 1400,
                                    fit: BoxFit.contain,
                                  )
                                else
                                  WoundIllustration(seed: v.assessmentId.hashCode),
                                // Without a kept photo (the prototype, or another phone) the outline is the stand-in drawing.
                                if (_segmentation && real == null)
                                  CustomPaint(painter: _OutlinePainter(v.assessmentId.hashCode)),
                                if (_segmentation && (real == null || real.outline != null))
                                  Positioned(
                                    left: 10,
                                    bottom: 10,
                                    child: _OverlayChip('Wound boundary — ${v.segmentationModel}'),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 14),
                  _AreaCard(v.areaMm2),
                  const SizedBox(height: 14),
                  SurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SectionLabel('Color distribution'),
                        FutureBuilder<AssessmentMedia?>(
                          future: widget.services.media.load(v.assessmentId),
                          builder: (context, media) {
                            final colours = regionSwatchColours(
                              media.data?.outline?.regionRgb ?? const [],
                              v.regionPercents.length,
                            );
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _ColourBar(v.regionPercents, colours),
                                const SizedBox(height: 6),
                                for (var i = 0; i < v.regionPercents.length; i++)
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(minHeight: 30),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 12,
                                          height: 12,
                                          decoration: BoxDecoration(
                                            color: colours[i],
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            'Color region ${String.fromCharCode(65 + i)}',
                                            style: WoundText.subhead.copyWith(color: t.label),
                                          ),
                                        ),
                                        Text(
                                          '${v.regionPercents[i]}%',
                                          style: WoundText.subhead.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: t.label,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Color clusters represent image appearance and are not clinical tissue diagnoses.',
                          style: WoundText.footnote.copyWith(fontSize: 12.5, color: t.secondaryLabel),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SurfaceCard(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                    child: Column(
                      children: [
                        const KvRow(
                          label: 'Segmentation',
                          value: StatusBadge('Completed', tone: StatusTone.success, icon: Icons.check_rounded),
                        ),
                        const KvDivider(),
                        const KvRow(
                          label: 'Reference marker',
                          value: StatusBadge('Detected', tone: StatusTone.success, icon: Icons.check_rounded),
                        ),
                        const KvDivider(),
                        const KvRow(
                          label: 'Skin-tone calibration',
                          value: StatusBadge('Applied', tone: StatusTone.success, icon: Icons.check_rounded),
                        ),
                        const KvDivider(),
                        KvRow(label: 'Sync', value: _syncBadge(v.status)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SurfaceCard(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SectionLabel('Clinical assessment'),
                        KvRow(
                          label: 'Ulcer site',
                          value: Text(
                            ClinicalLabels.site(v.clinical('ulcerLocation')).en,
                            key: const Key('ulcerSiteValue'),
                            textAlign: TextAlign.right,
                          ),
                        ),
                        const KvDivider(),
                        KvRow(label: 'Pedal pulses', value: Text(triStateLabel(v.pedalPulses))),
                        const KvDivider(),
                        KvRow(label: 'Protective sensation', value: Text(triStateLabel(v.protectiveSensation))),
                        for (final field in const [
                          'probeToBone',
                          'infectionGrade',
                          'toeDeformity',
                          'previousPlantarUlcer',
                        ]) ...[
                          const KvDivider(),
                          KvRow(
                            label: ClinicalLabels.field(field).en,
                            value: Text(ClinicalLabels.answer(v.clinical(field)).en),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SurfaceCard(
                    padding: EdgeInsets.zero,
                    child: Material(
                      type: MaterialType.transparency,
                      child: ExpansionTile(
                        minTileHeight: 56,
                        tilePadding: const EdgeInsets.symmetric(horizontal: 18),
                        iconColor: t.label,
                        collapsedIconColor: t.label,
                        title: Text(
                          'Analysis details',
                          style: WoundText.subhead.copyWith(fontSize: 15, fontWeight: FontWeight.w700, color: t.label),
                        ),
                        childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                        children: [
                          KvRow(label: 'Segmentation model', value: Text(v.segmentationModel)),
                          KvRow(label: 'Calibration', value: Text('v${v.calibrationVersion}')),
                          KvRow(label: 'Fitzpatrick category', value: Text(v.fitzpatrickClass)),
                          KvRow(
                            label: 'Captured',
                            value: Text('${formatDate(v.capturedAt)}, ${formatTime(v.capturedAt)}'),
                          ),
                          KvRow(label: 'Revision', value: Text('${v.revision}')),
                          if (widget.services.analyzer is SampleWoundAnalyzer) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Measurement values are demonstration data until the on-device pipeline is added.',
                              style: WoundText.footnote.copyWith(fontSize: 12.5, color: t.secondaryLabel),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const InlineNotice(
                    text:
                        'Decision-support information only. Clinical assessment and treatment decisions remain with the clinician.',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _syncBadge(QueueStatus s) {
    final (label, tone) = syncLabel(s);
    return StatusBadge(
      label,
      tone: switch (tone) {
        BadgeTone.success => StatusTone.success,
        BadgeTone.warning => StatusTone.warning,
        BadgeTone.error => StatusTone.error,
        BadgeTone.neutral => StatusTone.neutral,
        BadgeTone.accent => StatusTone.accent,
      },
    );
  }
}

/// The wound area on a solid ink card (§4 keeps it solid): the label, the area in cm² (Outfit 46, unit 24), the
/// area in mm² under it, and a dusty-blue measure badge on the right.
class _AreaCard extends StatelessWidget {
  const _AreaCard(this.areaMm2);

  final num areaMm2;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    const soft = Color(0xFFC9D1DC);
    final parts = formatArea(areaMm2).split(' ');
    return SurfaceCard(
      color: t.primary,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('WOUND AREA', style: WoundText.sectionLabel.copyWith(color: soft)),
                const SizedBox(height: 4),
                Text.rich(
                  key: const Key('woundArea'),
                  semanticsLabel: formatArea(areaMm2),
                  TextSpan(
                    children: [
                      TextSpan(
                        text: parts.first,
                        style: WoundText.metric.copyWith(color: t.onPrimary, letterSpacing: -1.4),
                      ),
                      if (parts.length > 1)
                        TextSpan(
                          text: ' ${parts.skip(1).join(' ')}',
                          style: WoundText.metricUnit.copyWith(color: t.onPrimary),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text('$areaMm2 mm²', style: WoundText.subhead.copyWith(fontSize: 14, color: soft)),
              ],
            ),
          ),
          ExcludeSemantics(
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: t.brand, shape: BoxShape.circle),
              child: Icon(Icons.straighten_rounded, color: t.onBrand),
            ),
          ),
        ],
      ),
    );
  }
}

/// The guidance button in the sticky bar. Until the guidance arrives it is disabled, with a line saying whether it is
/// preparing (a spinner), waiting for the network, or needs something from the nurse; it turns on by itself when the
/// guidance is stored.
class _GuidanceButton extends StatelessWidget {
  const _GuidanceButton({
    required this.advice,
    required this.revision,
    required this.status,
    required this.lastSync,
    required this.slow,
    required this.onOpen,
  });

  /// The newest guidance on the phone; it may be for an earlier revision than [revision].
  final RecommendationLocalData? advice;

  /// The assessment's latest revision, whose [status] is shown.
  final int revision;
  final QueueStatus status;
  final SyncReport? lastSync;
  final bool slow;
  final void Function(RecommendationLocalData) onOpen;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ready = advice != null;
    // Guidance for an earlier revision, while the latest (added details) waits for its own.
    final earlier = ready && advice!.revision < revision;
    final (wait, rawWhy) = describeGuidanceWait(status, lastSync, slow: slow);
    final why = earlier ? 'Showing the guidance from before the added details. Updated guidance: $rawWhy' : rawWhy;
    final (Widget icon, Color colour) = switch (wait) {
      GuidanceWait.preparing => (
        SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: t.tint)),
        t.tint,
      ),
      GuidanceWait.offline => (Icon(Icons.cloud_off_rounded, size: 16, color: t.warning), t.warning),
      GuidanceWait.attention => (Icon(Icons.priority_high_rounded, size: 16, color: t.warning), t.warning),
      GuidanceWait.none => (Icon(Icons.info_outline_rounded, size: 16, color: t.secondaryLabel), t.secondaryLabel),
    };
    return StickyActionBar(
      status: ready && !earlier
          ? null
          : Row(
              key: Key('guidance-${wait.name}'),
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(padding: const EdgeInsets.only(top: 1), child: icon),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    why,
                    key: const Key('guidancePending'),
                    style: WoundText.footnote.copyWith(fontWeight: FontWeight.w600, color: colour),
                  ),
                ),
              ],
            ),
      child: FilledButton.icon(
        key: const Key('viewGuidance'),
        onPressed: ready ? () => onOpen(advice!) : null,
        icon: const Icon(Icons.fact_check_outlined, size: 20),
        label: const Text('View Evidence-Based Guidance'),
      ),
    );
  }
}

class _OverlayChip extends StatelessWidget {
  const _OverlayChip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(16)),
    child: Text(
      text,
      style: WoundText.caption.copyWith(fontWeight: FontWeight.w600, color: Colors.white),
    ),
  );
}

/// Draws the segmentation outline over the illustration, using the same shape as its wound.
class _OutlinePainter extends CustomPainter {
  _OutlinePainter(this.seed);

  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width * (0.48 + (seed % 5) * 0.01), size.height * 0.52);
    final w = size.width * (0.36 + (seed % 3) * 0.04), h = size.height * (0.32 + (seed % 4) * 0.03);
    final r = Rect.fromCenter(center: c, width: w, height: h);
    canvas.drawOval(r, Paint()..color = const Color(0x405EE6C9));
    canvas.drawOval(
      r,
      Paint()
        ..color = const Color(0xFF5EE6C9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(_OutlinePainter old) => old.seed != seed;
}

class _ColourBar extends StatelessWidget {
  const _ColourBar(this.percents, this.colours);

  final List<double> percents;
  final List<Color> colours;

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (var i = 0; i < percents.length; i++)
        if (percents[i] > 0) i,
    ];
    return ClipRRect(
      borderRadius: BorderRadius.circular(7),
      child: SizedBox(
        height: 14,
        child: Row(
          children: [
            for (final i in shown) ...[
              if (i != shown.first) const SizedBox(width: 2),
              Expanded(
                flex: (percents[i] * 10).round(),
                child: Container(color: colours[i]),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
