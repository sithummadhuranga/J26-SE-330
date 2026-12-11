import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import '../../core/ui/ui.dart' hide SyncStatus;
import '../sync/data/app_database.dart';
import '../sync/data/figure_repository.dart';

/// One figure the guidance cites, from the phone's cache (fetched once when missing). The image is shown whole and
/// unaltered: no crop, overlay or colour change, since the guideline's licence does not allow adapted copies.
class GuidelineFigureCard extends StatefulWidget {
  const GuidelineFigureCard({super.key, required this.figures, required this.entry});

  final FigureRepository figures;

  /// The response's `figures[]` entry: figureId and corpusVersion, plus label, caption, source, pdfIndex, citedBy
  /// and attribution when the service sends them.
  final Map<String, dynamic> entry;

  @override
  State<GuidelineFigureCard> createState() => _GuidelineFigureCardState();
}

class _GuidelineFigureCardState extends State<GuidelineFigureCard> {
  // Asked once per screen, not on every rebuild.
  late final Future<FigureLookup> _lookup = widget.figures.figureFor(
    widget.entry['corpusVersion'] as String,
    widget.entry['figureId'] as String,
  );

  String get _label => widget.entry['label'] as String? ?? widget.entry['figureId'] as String;

  String get _whereFrom => [
    if ((widget.entry['citedBy'] as List?)?.isNotEmpty ?? false)
      'Cited by ${(widget.entry['citedBy'] as List).join(', ')}',
    if (widget.entry['source'] case final String source) source,
    if (widget.entry['pdfIndex'] case final num page) 'PDF page $page',
  ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SurfaceCard(
      child: FutureBuilder<FigureLookup>(
        future: _lookup,
        builder: (context, snap) {
          final figure = snap.data?.figure;
          final attribution = figure != null && figure.attribution.isNotEmpty
              ? figure.attribution
              : widget.entry['attribution'] as String? ?? '';
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _label,
                style: WoundText.subhead.copyWith(fontSize: 16, fontWeight: FontWeight.w700, color: t.label),
              ),
              if (_whereFrom.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(_whereFrom, style: WoundText.footnote.copyWith(fontSize: 12.5, color: t.secondaryLabel)),
              ],
              const SizedBox(height: 12),
              if (figure != null) ...[
                // The figure whole and unaltered (rule 6) on a plain white mat; the mat's margin keeps its rounded corners
                // off the figure itself.
                Semantics(
                  button: true,
                  label: '$_label. View full screen',
                  child: GestureDetector(
                    onTap: () => _openFull(figure, attribution),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: ColoredBox(
                        color: Colors.white,
                        child: Padding(padding: const EdgeInsets.all(6), child: _image(figure)),
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => _openFull(figure, attribution),
                    icon: const Icon(Icons.zoom_in_rounded, size: 18),
                    label: const Text('View full screen'),
                  ),
                ),
              ] else
                _Placeholder(
                  snap.connectionState == ConnectionState.done ? _missText(snap.data?.miss) : 'Loading figure…',
                ),
              if (widget.entry['caption'] case final String caption when caption.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(caption, style: WoundText.subhead.copyWith(height: 1.5, color: t.label)),
              ],
              if (attribution.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(attribution, style: WoundText.footnote.copyWith(fontSize: 12, color: t.secondaryLabel)),
              ],
              if (figure != null && figure.licence.isNotEmpty)
                Text(
                  'Licence: ${figure.licence}',
                  style: WoundText.footnote.copyWith(fontSize: 12, color: t.secondaryLabel),
                ),
            ],
          );
        },
      ),
    );
  }

  void _openFull(FiguresLocalData figure, String attribution) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => FigureViewerScreen(title: _label, figure: figure, attribution: attribution),
    ),
  );

  static String _missText(FigureMiss? miss) => switch (miss) {
    FigureMiss.offline => 'The figure shows once the phone is back online.',
    FigureMiss.notFound => 'This figure is not available.',
    FigureMiss.needsSignIn => 'Sign in to load this figure.',
    FigureMiss.unavailable || null => 'The figure could not be loaded. Try again later.',
  };
}

Widget _image(FiguresLocalData figure) => Image.memory(
  figure.bytes,
  fit: BoxFit.contain,
  gaplessPlayback: true,
  errorBuilder: (_, _, _) => const _Placeholder('The figure could not be displayed.'),
);

class _Placeholder extends StatelessWidget {
  const _Placeholder(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => InlineNotice(text: text, icon: Icons.image_outlined, tone: NoticeTone.neutral);
}

/// The figure full screen and dark, to pinch and zoom into small print on a phone. Shown whole and unaltered, with
/// its copyright line.
class FigureViewerScreen extends StatelessWidget {
  const FigureViewerScreen({super.key, required this.title, required this.figure, required this.attribution});

  final String title;
  final FiguresLocalData figure;
  final String attribution;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: const Color(0xFF0D1716),
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 60,
              child: NavigationToolbar(
                leading: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Center(
                    widthFactor: 1,
                    child: RoundIconButton(
                      icon: WoundIcons.chevronLeft,
                      semanticLabel: 'Back',
                      glass: false,
                      background: Colors.white.withValues(alpha: 0.12),
                      foreground: Colors.white,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ),
                middle: Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: WoundText.headline.copyWith(fontSize: 17, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                ),
                middleSpacing: 12,
              ),
            ),
            Expanded(
              child: InteractiveViewer(
                maxScale: 6,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    // The rounded white mat has a margin, so its corners never clip the figure itself (rule 6).
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: ColoredBox(
                        color: Colors.white,
                        child: Padding(padding: const EdgeInsets.all(6), child: _image(figure)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (attribution.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
                child: Text(
                  attribution,
                  style: WoundText.footnote.copyWith(fontSize: 12, color: Colors.white.withValues(alpha: 0.7)),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
