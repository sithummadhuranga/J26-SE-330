import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../core/ui/ui.dart' hide SyncStatus;
import '../../core/widgets.dart' show formatTime;
import '../assessment/add_details_action.dart';
import 'chat_api.dart';
import 'chat_repository.dart';
import 'chat_screen.dart';
import 'guideline_figure.dart';

/// The Recommendation Service's guidance (contracts/rag-response.schema.json 1.0) as delivered, readable offline.
/// Section text is shown exactly as sent; everything else (escalation, withheld, figures, evidence) is what the
/// service's code wrote beside it. Keys the response does not carry are simply not shown.
class GuidanceScreen extends StatelessWidget {
  const GuidanceScreen({
    super.key,
    required this.services,
    required this.payload,
    required this.receivedAt,
    this.chatApi,
  });

  final AppServices services;
  final Map<String, dynamic> payload;
  final DateTime receivedAt;

  /// DRAFT follow-up chat; the gateway's routes unless a test passes its own.
  final ChatApi? chatApi;

  List<Map<String, dynamic>> _list(String key) =>
      ((payload[key] as List?) ?? const []).whereType<Map<String, dynamic>>().toList();

  @override
  Widget build(BuildContext context) {
    final sections = _list('sections');
    final citationList = _list('citations');
    final citations = {for (final c in citationList) c['tag'] as String? ?? '': c};
    final withheld = _list('withheld');
    final nextBest = ((payload['nextBestAssessment'] as List?) ?? const []).whereType<String>().toList();
    // The healing trajectory can't be recorded: it comes from the next follow-up of the same wound, said below.
    final recordNext = [
      for (final f in nextBest)
        if (f != _trajectoryField) f,
    ];
    final trajectoryWithheld = withheld.any((w) => w['missingField'] == _trajectoryField);
    // The same entries FigureRepository prefetches, so a figure shown here is one the phone may already hold.
    final figures = [
      for (final f in _list('figures'))
        if (f['corpusVersion'] is String && f['figureId'] is String) f,
    ];
    final escalation = payload['escalation'] as Map<String, dynamic>?;
    final extractive = payload['mode'] == 'extractive';
    final trajectory = escalation?['triggered'] == true ? null : _trajectoryNote(escalation);
    final t = context.tokens;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const GlassAppBar(title: 'Evidence-Based Guidance'),
      body: WoundBackdrop(
        child: BelowGlassAppBar(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: StatusBadge(
                      extractive ? 'Guideline extracts' : 'Generated summary',
                      tone: StatusTone.accent,
                      icon: Icons.menu_book_outlined,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      'Received ${formatTime(receivedAt)}',
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: WoundText.footnote.copyWith(fontSize: 12.5, color: t.secondaryLabel),
                    ),
                  ),
                ],
              ),
              if (escalation?['triggered'] == true) ...[const SizedBox(height: 14), _EscalationBanner(escalation!)],
              if (trajectory != null) ...[
                const SizedBox(height: 14),
                Row(
                  key: const Key('trajectory'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.timeline_rounded, size: 18, color: t.tint),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(trajectory, style: WoundText.notice.copyWith(color: t.mutedLabel)),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              if (sections.isEmpty)
                const StateCard.empty(
                  icon: Icons.menu_book_outlined,
                  title: 'No guidance sections',
                  body: 'The service returned no guidance for this assessment.',
                ),
              for (final s in sections) ...[_SectionCard(s, citations), const SizedBox(height: 14)],
              if (withheld.isNotEmpty || nextBest.isNotEmpty) ...[
                const SectionLabel('Not shown until more is recorded'),
                SurfaceCard(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final w in withheld) ...[
                        KvRow(
                          label: _fieldLabel(w['missingField'] as String? ?? ''),
                          value: StatusBadge(
                            '${w['blockedCount'] ?? 0} withheld',
                            tone: StatusTone.warning,
                            icon: Icons.visibility_off_outlined,
                          ),
                        ),
                        if (w['message'] case final String message when message.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(message, style: WoundText.footnote.copyWith(color: t.secondaryLabel)),
                          ),
                      ],
                      if (recordNext.isNotEmpty) ...[
                        if (withheld.isNotEmpty) const KvDivider(),
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.edit_note_rounded, size: 20, color: t.tint),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Record next: ${recordNext.map(_fieldLabel).join(', ')}',
                                key: const Key('recordNext'),
                                style: WoundText.subhead.copyWith(fontWeight: FontWeight.w700, color: t.onTintFill),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (trajectoryWithheld) ...[
                        const SizedBox(height: 10),
                        Row(
                          key: const Key('trajectoryAtFollowUp'),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.timeline_rounded, size: 20, color: t.tint),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Healing trajectory: worked out at the next follow-up assessment of this wound. It '
                                'can\'t be entered by hand.',
                                style: WoundText.footnote.copyWith(color: t.mutedLabel),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      AddDetailsAction(
                        services: services,
                        payload: payload,
                        unlocks: {
                          for (final w in withheld)
                            if (w['missingField'] case final String f) f: (w['blockedCount'] as num?)?.toInt() ?? 0,
                        },
                        order: recordNext,
                        offerFollowUp: trajectoryWithheld,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              if (figures.isNotEmpty) ...[
                const SectionLabel('Figures'),
                for (final f in figures) ...[
                  GuidelineFigureCard(key: Key('figure-${f['figureId']}'), figures: services.figures, entry: f),
                  const SizedBox(height: 14),
                ],
              ],
              if (citationList.isNotEmpty) ...[
                SurfaceCard(
                  padding: EdgeInsets.zero,
                  child: Material(
                    type: MaterialType.transparency,
                    child: ExpansionTile(
                      minTileHeight: 56,
                      tilePadding: const EdgeInsets.symmetric(horizontal: 18),
                      iconColor: t.label,
                      collapsedIconColor: t.label,
                      leading: Icon(Icons.format_quote_rounded, color: t.tint),
                      title: Text(
                        'Evidence (${citationList.length} ${citationList.length == 1 ? 'passage' : 'passages'})',
                        style: WoundText.subhead.copyWith(fontSize: 15, fontWeight: FontWeight.w700, color: t.label),
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                      children: [for (final c in citationList) _EvidenceRow(c)],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              // The stand-in service (corpus "stub-…") has no chat, so say that instead of offering a button that can only fail.
              if (payload['caseId'] is String &&
                  payload['revision'] is int &&
                  '${payload['corpusVersion']}'.startsWith('stub')) ...[
                const InlineNotice(
                  key: Key('chatNotConnected'),
                  icon: Icons.forum_outlined,
                  tone: NoticeTone.neutral,
                  text: 'Follow-up questions need the guideline service, which is not connected in this setup.',
                ),
                const SizedBox(height: 14),
              ] else if (payload['caseId'] case final String caseId when payload['revision'] is int) ...[
                FilledButton.icon(
                  key: const Key('askAboutGuidance'),
                  style: FilledButton.styleFrom(backgroundColor: t.tintFill, foregroundColor: t.onTintFill),
                  icon: const Icon(Icons.forum_outlined),
                  label: const Text('Ask about this guidance'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ChatScreen(
                        chats: ChatRepository(
                          services.db,
                          chatApi ?? HttpChatApi(Uri.parse(syncBaseUrl)),
                          services.auth,
                        ),
                        assessmentId: caseId,
                        revision: payload['revision'] as int,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              const InlineNotice(
                text:
                    'Decision-support information only. Guidance is drawn from published guidelines; clinical assessment and '
                    'treatment decisions remain with the clinician.',
              ),
              const SizedBox(height: 10),
              Text(
                'Guideline snapshot ${payload['corpusVersion'] ?? '—'}',
                textAlign: TextAlign.center,
                style: WoundText.mono.copyWith(fontSize: 11.5, color: t.secondaryLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// What the trajectory measured when it did not escalate, or why it could not be measured.
  static String? _trajectoryNote(Map<String, dynamic>? escalation) {
    if (escalation == null) return null;
    if (escalation['reason'] case final String reason when reason.isNotEmpty) {
      return 'Healing trajectory not computed: $reason.';
    }
    final par = escalation['par'], weeks = escalation['elapsedWeeks'];
    if (par is! num || weeks is! num) return null;
    final change = par >= 0 ? '${_number(par)}% area reduction' : 'area grew ${_number(-par)}%';
    return 'Healing trajectory: $change over ${_number(weeks)} weeks.';
  }

  /// "pedalPulses" → "Pedal pulses".
  static const _trajectoryField = 'healingTrajectory';

  static String _fieldLabel(String field) {
    final words = field.replaceAllMapped(RegExp('([A-Z])'), (m) => ' ${m[1]!.toLowerCase()}').trim();
    return words.isEmpty ? 'More detail' : words[0].toUpperCase() + words.substring(1);
  }
}

/// The service rounds to one decimal; 6.0 reads better as "6".
String _number(num n) {
  final fixed = n.toStringAsFixed(1);
  return fixed.endsWith('.0') ? fixed.substring(0, fixed.length - 2) : fixed;
}

/// One guidance section on a glass card: a blue icon tile and the heading, the text exactly as sent with its [Sn]
/// tags picked out in blue, and a chip per cited source. Contraindications get an orange "do not" tile, so they are
/// never read as advice to act on (rule 4); red stays for destructive actions.
class _SectionCard extends StatelessWidget {
  const _SectionCard(this.section, this.citations);

  final Map<String, dynamic> section;
  final Map<String, Map<String, dynamic>> citations;

  static final _tag = RegExp(r'\[S\d+\]');

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final heading = section['heading'] as String? ?? '';
    final text = section['text'] as String? ?? '';
    final caution = heading.toLowerCase().startsWith('contraindication');
    final body = WoundText.body.copyWith(fontSize: 15, height: 1.55, color: t.label);
    final tagStyle = body.copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w700,
      color: t.onTintFill,
      backgroundColor: t.tintFill,
    );
    // The text is split only for layout and styling: the service writes one statement per line, each shown as a
    // bullet; read together, the lines are exactly what the service sent. A single-line section stays plain.
    List<TextSpan> spansOf(String line) {
      final spans = <TextSpan>[];
      var at = 0;
      for (final m in _tag.allMatches(line)) {
        if (m.start > at) spans.add(TextSpan(text: line.substring(at, m.start)));
        spans.add(TextSpan(text: m[0], style: tagStyle));
        at = m.end;
      }
      if (at < line.length) spans.add(TextSpan(text: line.substring(at)));
      return spans;
    }

    final lines = text.split('\n').where((l) => l.trim().isNotEmpty).toList();
    final tags = ((section['citationTags'] as List?) ?? const []).cast<String>();
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: caution ? t.warningFill : t.tint,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  caution ? Icons.do_not_disturb_on_outlined : Icons.medical_information_outlined,
                  size: 19,
                  color: caution ? t.warning : t.onTint,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    heading,
                    style: WoundText.title3.copyWith(fontSize: 18, fontWeight: FontWeight.w700, color: t.label),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (lines.length <= 1)
            Text.rich(TextSpan(style: body, children: spansOf(lines.isEmpty ? text : lines.single)))
          else
            for (final (i, line) in lines.indexed)
              Padding(
                key: Key('guidanceLine-$heading-$i'),
                padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The bullet sits on the first line of text (body size 15, line height 1.55).
                    Padding(
                      padding: const EdgeInsets.only(top: 8, right: 10),
                      child: caution
                          ? Icon(Icons.remove_circle_outline_rounded, size: 14, color: t.warning)
                          : Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(color: t.tint, shape: BoxShape.circle),
                            ),
                    ),
                    Expanded(child: Text.rich(TextSpan(style: body, children: spansOf(line.trim())))),
                  ],
                ),
              ),
          if (tags.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final tag in tags) _CitationChip(tag: tag, source: citations[tag]?['source'] as String?)],
            ),
          ],
        ],
      ),
    );
  }
}

/// Stalled healing (rule 5): orange and prominent, an icon tile, the measured weeks and reduction, the rule line.
class _EscalationBanner extends StatelessWidget {
  const _EscalationBanner(this.escalation);

  final Map<String, dynamic> escalation;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final weeks = escalation['elapsedWeeks'], par = escalation['par'], rule = escalation['rule'];
    final measured = [
      if (weeks is num) 'after ${_number(weeks)} weeks',
      if (par is num) '(${_number(par)}% area reduction)',
    ].join(' ');
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        key: const Key('escalation'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: t.warningNotice.withValues(alpha: 1),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFF3B877), width: 1.5),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: const Color(0xFFB25000), borderRadius: BorderRadius.circular(13)),
              child: const Icon(Icons.trending_flat_rounded, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Healing may be stalled${measured.isEmpty ? '' : ' $measured'}. Consider specialist review.',
                    style: WoundText.body.copyWith(
                      fontSize: 16,
                      height: 1.35,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF7A3500),
                    ),
                  ),
                  if (rule is String && rule.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      'Rule $rule, measured from capture times',
                      style: WoundText.footnote.copyWith(fontSize: 12.5, color: t.warning),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One delivered passage: tag, sub-guideline, recommendation, grade and the PDF page it came from.
class _EvidenceRow extends StatelessWidget {
  const _EvidenceRow(this.citation);

  final Map<String, dynamic> citation;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final tag = citation['tag'] as String? ?? '';
    final where = [
      if (citation['source'] case final String source) source,
      if (citation['recommendation'] case final String rec) 'Recommendation $rec',
      if (citation['pdfIndex'] case final num page) 'PDF page $page',
    ].join(' · ');
    return Padding(
      key: Key('evidence-$tag'),
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CitationChip(tag: tag, source: null),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (where.isNotEmpty) Text(where, style: WoundText.footnote.copyWith(color: t.label)),
                if (citation['grade'] case final String grade)
                  Text(grade, style: WoundText.footnote.copyWith(fontSize: 12.5, color: t.secondaryLabel)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A citation chip (`.chip`): deep blue on the blue tint.
class _CitationChip extends StatelessWidget {
  const _CitationChip({required this.tag, required this.source});

  final String tag;
  final String? source;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      constraints: const BoxConstraints(minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: t.tintFill, borderRadius: BorderRadius.circular(WoundRadii.chip)),
      child: Text(
        source == null ? tag : '$tag · $source',
        style: WoundText.chip.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: t.onTintFill),
      ),
    );
  }
}
