import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'clinical_labels.dart';

/// The two drawings of the foot: the sole, and the top with its sides and toe tips.
enum FootView { sole, top }

/// One tappable part of the foot: its site code (the contract's word), its shape and where its name is written.
class FootRegion {
  const FootRegion(this.code, this.view, this.shape, this.labelAt);

  final String code;
  final FootView view;
  final Path shape;
  final Offset labelAt;
}

/// The foot drawn on a fixed 300 × 470 canvas (a right foot, big toe on the left). Shapes are schematic: they mark the
/// IWGDF offloading sites (hallux, toes 2–5, first and lesser metatarsal heads, midfoot, heel, toe tips), not anatomy.
abstract final class FootMap {
  static const size = Size(300, 470);

  /// The sole and the top share one outline; toes are drawn on top of it.
  static final Path outline = Path()
    ..moveTo(150, 455)
    ..cubicTo(95, 455, 92, 390, 98, 340)
    ..cubicTo(104, 290, 72, 250, 62, 205)
    ..cubicTo(52, 160, 55, 112, 70, 98)
    ..cubicTo(120, 92, 230, 100, 262, 118)
    ..cubicTo(276, 170, 258, 230, 240, 270)
    ..cubicTo(228, 320, 222, 360, 218, 395)
    ..cubicTo(214, 440, 190, 455, 150, 455)
    ..close();

  static Path _oval(double cx, double cy, double rx, double ry) =>
      Path()..addOval(Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2));

  static Path _ovals(List<(double, double, double, double)> ovals) {
    final p = Path();
    for (final (cx, cy, rx, ry) in ovals) {
      p.addOval(Rect.fromCenter(center: Offset(cx, cy), width: rx * 2, height: ry * 2));
    }
    return p;
  }

  static Path _rrect(double l, double t, double r, double b, double radius) =>
      Path()..addRRect(RRect.fromLTRBR(l, t, r, b, Radius.circular(radius)));

  // A region cut to the outline, so neither its fill nor a tap reaches past the edge of the foot.
  static Path _inFoot(Path shape) => Path.combine(PathOperation.intersect, shape, outline);

  static const _lesserToes = [(150.0, 50.0, 19.0, 22.0), (188.0, 60.0, 16.0, 19.0), (219.0, 76.0, 14.0, 16.0), (245.0, 98.0, 12.0, 14.0)];

  /// The toes in skin colour under both views; on the top view they are not selectable themselves, only their tips.
  static final Path topToes = _ovals([(96, 62, 33, 40), ..._lesserToes]);

  /// Every region, the small ones first: a tap goes to the first region whose shape holds it.
  static final List<FootRegion> regions = [
    // The sole.
    FootRegion('plantar_hallux', FootView.sole, _oval(96, 62, 33, 40), const Offset(96, 62)),
    FootRegion('plantar_lesser_toes', FootView.sole, _ovals(_lesserToes), const Offset(196, 22)),
    FootRegion('plantar_first_metatarsal_head', FootView.sole, _inFoot(_oval(106, 152, 40, 30)), const Offset(106, 152)),
    FootRegion('plantar_lesser_metatarsal_heads', FootView.sole, _inFoot(_oval(196, 162, 52, 30)), const Offset(196, 162)),
    FootRegion('plantar_forefoot_other', FootView.sole, _inFoot(_rrect(64, 112, 262, 218, 30)), const Offset(158, 204)),
    FootRegion('plantar_midfoot', FootView.sole, _inFoot(_rrect(86, 218, 236, 338, 34)), const Offset(162, 278)),
    FootRegion('plantar_hindfoot', FootView.sole, _inFoot(_oval(160, 396, 62, 56)), const Offset(160, 396)),
    // The top and sides.
    FootRegion('apex_hallux', FootView.top, _oval(96, 30, 18, 12), const Offset(96, 10)),
    FootRegion('apex_lesser_toes', FootView.top, _ovals([(150, 25, 12, 8), (188, 38, 10, 7), (219, 57, 9, 6), (245, 81, 8, 6)]), const Offset(214, 16)),
    FootRegion(
      'interdigital',
      FootView.top,
      _ovals([(127, 74, 6, 18), (170, 70, 5, 16), (204, 84, 5, 14), (233, 100, 4, 12)]),
      const Offset(180, 124),
    ),
    FootRegion('medial', FootView.top, _inFoot(_rrect(56, 140, 96, 420, 20)), const Offset(84, 230)),
    FootRegion('lateral', FootView.top, _inFoot(_rrect(228, 140, 268, 420, 20)), const Offset(240, 230)),
    FootRegion('dorsal', FootView.top, _inFoot(_rrect(98, 140, 226, 430, 40)), const Offset(162, 290)),
  ];

  static FootRegion region(String code) => regions.firstWhere((r) => r.code == code);

  /// The site a tap at [point] (canvas coordinates) means on [view], or null outside every region.
  static String? hitTest(FootView view, Offset point) {
    for (final r in regions) {
      if (r.view == view && r.shape.contains(point)) return r.code;
    }
    return null;
  }

  /// A point inside each region where a tap means that region (tests tap here).
  static Offset tapPointOf(String code) => switch (code) {
        'plantar_lesser_toes' => const Offset(150, 50),
        'apex_hallux' => const Offset(96, 30),
        'apex_lesser_toes' => const Offset(150, 25),
        'interdigital' => const Offset(127, 74),
        'plantar_forefoot_other' => const Offset(150, 124),
        _ => region(code).labelAt,
      };
}

/// Draws one view of the foot, the selected region filled and outlined, and each region's short name.
class FootMapPainter extends CustomPainter {
  FootMapPainter({required this.view, required this.selected});

  final FootView view;
  final String? selected;

  static const _skinLight = Color(0xFFF8EBDF);
  static const _skinDark = Color(0xFFEBD3BF);
  static const _edge = Color(0xFFB08A6C);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / FootMap.size.width;
    canvas.save();
    canvas.scale(scale);

    // The foot: a soft shadow under it, and a skin fill lit from the top.
    final skin = Paint()
      ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_skinLight, _skinDark])
          .createShader(Offset.zero & FootMap.size);
    final body = Path.from(FootMap.outline)..addPath(FootMap.topToes, Offset.zero);
    canvas.drawShadow(body, const Color(0x55000000), 6, false);
    canvas.drawPath(FootMap.outline, skin);
    canvas.drawPath(FootMap.topToes, skin);

    // Big regions first, so the small ones stay visible on top. White seams keep neighbouring regions apart.
    final regions = FootMap.regions.reversed.where((r) => r.view == view).toList();
    for (final r in regions) {
      canvas.drawPath(r.shape, Paint()..color = const Color(0x1FA07A5E));
      canvas.drawPath(
        r.shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xCCFFFFFF),
      );
    }
    canvas.drawPath(
      FootMap.outline,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = _edge,
    );

    // The chosen region last, so its glow and edge are never covered.
    for (final r in regions.where((r) => r.code == selected)) {
      canvas.drawPath(
        r.shape,
        Paint()
          ..color = WoundColors.accent.withValues(alpha: 0.45)
          ..maskFilter = const MaskFilter.blur(BlurStyle.outer, 7),
      );
      canvas.drawPath(r.shape, Paint()..color = WoundColors.accent.withValues(alpha: 0.88));
      canvas.drawPath(
        r.shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = WoundColors.accentDark,
      );
    }

    for (final r in FootMap.regions.where((r) => r.view == view)) {
      _label(canvas, ClinicalLabels.sites[r.code]!.$1, r.labelAt, r.code == selected);
    }
    canvas.restore();
  }

  // The name on a pill, so it reads on any fill: white for the others, solid accent for the chosen one.
  void _label(Canvas canvas, String text, Offset at, bool selected) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: selected ? 13 : 11.5,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
          color: selected ? Colors.white : WoundColors.text,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final box = RRect.fromRectAndRadius(
      Rect.fromCenter(center: at, width: painter.width + (selected ? 14 : 10), height: painter.height + (selected ? 6 : 4)),
      const Radius.circular(10),
    );
    canvas.drawRRect(box.shift(const Offset(0, 1)), Paint()..color = const Color(0x22000000));
    canvas.drawRRect(box, Paint()..color = selected ? WoundColors.accentDark : const Color(0xF2FFFFFF));
    painter.paint(canvas, Offset(box.left + (box.width - painter.width) / 2, box.top + (box.height - painter.height) / 2));
    painter.dispose();
  }

  @override
  bool shouldRepaint(FootMapPainter old) => old.view != view || old.selected != selected;
}

/// The foot drawing at the width it is given; a tap selects the region under it.
class FootMapCanvas extends StatelessWidget {
  const FootMapCanvas({super.key, required this.view, required this.selected, required this.onSelect});

  final FootView view;
  final String? selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          // At most 270 wide (423 tall), so the whole foot fits above the bottom bar on a phone without scrolling.
          final width = constraints.maxWidth.clamp(0.0, 270.0);
          final scale = width / FootMap.size.width;
          return Center(
            child: GestureDetector(
              key: const Key('footCanvas'),
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) {
                final code = FootMap.hitTest(view, d.localPosition / scale);
                if (code != null) onSelect(code);
              },
              child: CustomPaint(
                size: Size(width, FootMap.size.height * scale),
                painter: FootMapPainter(view: view, selected: selected),
              ),
            ),
          );
        },
      );
}
