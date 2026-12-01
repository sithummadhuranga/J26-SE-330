import 'package:flutter/material.dart';

import '../theme.dart';

/// The solid teal band behind the large title on Home, Patients, History and Profile, with a faint white
/// measuring grid (8 px minor, 40 px major). The band paints beyond the header's own box, upwards behind the
/// status bar and nav, and [extendBelow] pixels downwards, so the next widget in the column overlaps it.
/// That is how the Home "New assessment" card sits half on the band.
///
/// Place it as the first child of a scrolling column with 16 px side padding.
class BandHeader extends StatelessWidget {
  const BandHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.extendBelow = 12,
  });

  /// Large title, 34 pt.
  final String title;

  /// Small upper-case line above the title (Home: the date).
  final String? eyebrow;

  /// One line under the title (Home: clinician and ward).
  final String? subtitle;

  /// How far the band reaches below the header. 12 on most tab roots; 84 on Home, where the card overlaps.
  final double extendBelow;

  /// Matches the scroll view's 16 px side padding, so the band runs edge to edge.
  static const sideBleed = 16.0;

  /// Enough to cover the status bar and floating nav above the first row.
  static const topBleed = 200.0;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final faded = WoundTokens.onBand.withValues(alpha: 0.82);
    return Semantics(
      header: true,
      child: CustomPaint(
        painter: _BandPainter(
          color: t.band,
          minor: t.bandGridMinor,
          major: t.bandGridMajor,
          grid: t.showGridPattern,
          extendBelow: extendBelow,
        ),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (eyebrow != null) ...[
                Text(eyebrow!.toUpperCase(), style: WoundText.eyebrow.copyWith(color: faded)),
                const SizedBox(height: 4),
              ],
              Text(title, style: WoundText.largeTitle.copyWith(color: WoundTokens.onBand)),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: WoundText.subhead.copyWith(color: faded)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BandPainter extends CustomPainter {
  _BandPainter({
    required this.color,
    required this.minor,
    required this.major,
    required this.grid,
    required this.extendBelow,
  });

  final Color color;
  final Color minor;
  final Color major;
  final bool grid;
  final double extendBelow;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTRB(
      -BandHeader.sideBleed,
      -BandHeader.topBleed,
      size.width + BandHeader.sideBleed,
      size.height + extendBelow,
    );
    canvas.drawRect(rect, Paint()..color = color);
    if (!grid) return;

    final minorPaint = Paint()..color = minor;
    final majorPaint = Paint()..color = major;
    // Lines are 1 px wide, anchored to the band's top-left corner like the CSS background.
    for (double x = rect.left; x < rect.right; x += 8) {
      final isMajor = ((x - rect.left) / 8).round() % 5 == 0;
      canvas.drawRect(Rect.fromLTWH(x, rect.top, 1, rect.height), isMajor ? majorPaint : minorPaint);
    }
    for (double y = rect.top; y < rect.bottom; y += 8) {
      final isMajor = ((y - rect.top) / 8).round() % 5 == 0;
      canvas.drawRect(Rect.fromLTWH(rect.left, y, rect.width, 1), isMajor ? majorPaint : minorPaint);
    }
  }

  @override
  bool shouldRepaint(_BandPainter old) =>
      old.color != color ||
      old.minor != minor ||
      old.major != major ||
      old.grid != grid ||
      old.extendBelow != extendBelow;
}
