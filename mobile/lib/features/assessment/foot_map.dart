import 'package:flutter/material.dart';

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

  static const _lesserToes = [
    (150.0, 50.0, 19.0, 22.0),
    (188.0, 60.0, 16.0, 19.0),
    (219.0, 76.0, 14.0, 16.0),
    (245.0, 98.0, 12.0, 14.0),
  ];

  /// The toes in skin colour under both views; on the top view they are not selectable themselves, only their tips.
  static final Path topToes = _ovals([(96, 62, 33, 40), ..._lesserToes]);

  /// Every region, the small ones first: a tap goes to the first region whose shape holds it.
  static final List<FootRegion> regions = [
    // The sole.
    FootRegion('plantar_hallux', FootView.sole, _oval(96, 62, 33, 40), const Offset(96, 62)),
    FootRegion('plantar_lesser_toes', FootView.sole, _ovals(_lesserToes), const Offset(196, 22)),
    FootRegion(
      'plantar_first_metatarsal_head',
      FootView.sole,
      _inFoot(_oval(106, 152, 40, 30)),
      const Offset(106, 152),
    ),
    FootRegion(
      'plantar_lesser_metatarsal_heads',
      FootView.sole,
      _inFoot(_oval(196, 162, 52, 30)),
      const Offset(196, 162),
    ),
    FootRegion('plantar_forefoot_other', FootView.sole, _inFoot(_rrect(64, 112, 262, 218, 30)), const Offset(158, 204)),
    FootRegion('plantar_midfoot', FootView.sole, _inFoot(_rrect(86, 218, 236, 338, 34)), const Offset(162, 278)),
    FootRegion('plantar_hindfoot', FootView.sole, _inFoot(_oval(160, 396, 62, 56)), const Offset(160, 396)),
    // The top and sides.
    FootRegion('apex_hallux', FootView.top, _oval(96, 30, 18, 12), const Offset(96, 10)),
    FootRegion(
      'apex_lesser_toes',
      FootView.top,
      _ovals([(150, 25, 12, 8), (188, 38, 10, 7), (219, 57, 9, 6), (245, 81, 8, 6)]),
      const Offset(214, 16),
    ),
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

/// Draws one view of the foot (blue glass §7): skin in a medium-deep tone with a soft blue shadow, every region
/// almost clear with a dashed white edge, the chosen region clinical blue with a solid white edge, and each region's
/// short name on a pill (white; ink for the chosen one).
class FootMapPainter extends CustomPainter {
  FootMapPainter({required this.view, required this.selected});

  final FootView view;
  final String? selected;

  // Skin: a diagonal gradient in a medium-deep tone, which fits the population the app is for.
  static const _skin = [Color(0xFFC99470), Color(0xFFB07A55), Color(0xFF946140)];
  static const _edge = Color(0x40502C16); // rgba(80,44,22,.25)
  static const _shadow = Color(0x381E3F70); // deep blue, 22 %
  static const _chosen = Color(0xD12F5E9E); // rgba(47,94,158,.82)
  static const _ink = Color(0xFF111827);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / FootMap.size.width;
    canvas.save();
    canvas.scale(scale);

    // The foot: a soft blue shadow offset down and right, then the skin.
    final skin = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: _skin,
      ).createShader(Offset.zero & FootMap.size);
    final body = Path.from(FootMap.outline)..addPath(FootMap.topToes, Offset.zero);
    canvas.drawPath(
      body.shift(const Offset(6, 10)),
      Paint()
        ..color = _shadow
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawPath(FootMap.outline, skin);
    canvas.drawPath(FootMap.topToes, skin);
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = _edge,
    );

    // Big regions first, so the small ones stay visible on top: almost clear, with a dashed white edge.
    final regions = FootMap.regions.reversed.where((r) => r.view == view).toList();
    final dash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = const Color(0x8CFFFFFF);
    for (final r in regions) {
      canvas.drawPath(r.shape, Paint()..color = const Color(0x14FFFFFF));
      canvas.drawPath(_dashed(r.shape, 4, 4), dash);
    }

    // The chosen region last, so its edge is never covered.
    for (final r in regions.where((r) => r.code == selected)) {
      canvas.drawPath(r.shape, Paint()..color = _chosen);
      canvas.drawPath(
        r.shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = Colors.white,
      );
    }

    for (final r in FootMap.regions.where((r) => r.view == view)) {
      _label(canvas, ClinicalLabels.sites[r.code]!.$1, r.labelAt, r.code == selected);
    }
    canvas.restore();
  }

  /// [path] as dashes [on] long with [off] gaps.
  static Path _dashed(Path path, double on, double off) {
    final out = Path();
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += on + off) {
        out.addPath(metric.extractPath(d, (d + on).clamp(0, metric.length)), Offset.zero);
      }
    }
    return out;
  }

  // The name on a pill, so it reads on any fill: white for the others, ink for the chosen one.
  void _label(Canvas canvas, String text, Offset at, bool selected) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: selected ? Colors.white : _ink,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final box = RRect.fromRectAndRadius(
      Rect.fromCenter(center: at, width: painter.width + 14, height: painter.height + 6),
      const Radius.circular(999),
    );
    canvas.drawRRect(box.shift(const Offset(0, 1)), Paint()..color = const Color(0x24000000));
    canvas.drawRRect(box, Paint()..color = selected ? _ink : const Color(0xE0FFFFFF));
    painter.paint(
      canvas,
      Offset(box.left + (box.width - painter.width) / 2, box.top + (box.height - painter.height) / 2),
    );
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
