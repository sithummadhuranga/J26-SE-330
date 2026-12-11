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

/// The foot drawn on a fixed 300 × 492 canvas (a right foot, big toe on the left), from the blue glass design
/// (`design/FootSite.dc.html`). Shapes are schematic: they mark the IWGDF offloading sites (hallux, toes 2–5, first and
/// lesser metatarsal heads, midfoot, heel, toe tips), not anatomy. The design's drawing runs from y = −14, so every
/// shape is moved down by 14 to start the canvas at 0.
abstract final class FootMap {
  static const size = Size(300, 492);
  static const _down = Offset(0, 14);

  static Path _svg(Path p) => p.shift(_down);
  static Offset _at(double x, double y) => Offset(x, y) + _down;

  static Path _oval(double cx, double cy, double rx, double ry) =>
      Path()..addOval(Rect.fromCenter(center: _at(cx, cy), width: rx * 2, height: ry * 2));

  static Path _ovals(List<(double, double, double, double)> ovals) {
    final p = Path();
    for (final (cx, cy, rx, ry) in ovals) {
      p.addOval(Rect.fromCenter(center: _at(cx, cy), width: rx * 2, height: ry * 2));
    }
    return p;
  }

  static Path _rect(double x, double y, double w, double h) => Path()..addRect(Rect.fromLTWH(x, y, w, h).shift(_down));

  /// The sole: the arch curves in on the big-toe side.
  static final Path outline = _svg(
    Path()
      ..moveTo(158, 458)
      ..cubicTo(122, 458, 100, 432, 100, 394)
      ..cubicTo(100, 352, 113, 322, 108, 292)
      ..cubicTo(104, 262, 78, 236, 70, 198)
      ..cubicTo(63, 162, 70, 130, 92, 116)
      ..cubicTo(128, 100, 210, 104, 244, 120)
      ..cubicTo(262, 130, 270, 152, 265, 180)
      ..cubicTo(258, 228, 237, 262, 229, 300)
      ..cubicTo(221, 340, 223, 372, 219, 400)
      ..cubicTo(213, 440, 192, 458, 158, 458)
      ..close(),
  );

  /// The top of the foot: wider, without the arch.
  static final Path topOutline = _svg(
    Path()
      ..moveTo(162, 466)
      ..cubicTo(126, 466, 112, 444, 110, 404)
      ..cubicTo(108, 354, 96, 304, 82, 254)
      ..cubicTo(70, 212, 64, 162, 76, 126)
      ..cubicTo(100, 106, 200, 104, 250, 122)
      ..cubicTo(268, 138, 272, 170, 263, 202)
      ..cubicTo(251, 252, 238, 302, 231, 352)
      ..cubicTo(225, 402, 214, 466, 162, 466)
      ..close(),
  );

  static const _soleLesserToes = [
    (152.0, 54.0, 17.0, 21.0),
    (186.0, 64.0, 15.0, 18.0),
    (216.0, 80.0, 13.0, 16.0),
    (241.0, 101.0, 11.0, 13.0),
  ];

  /// The toe pads, drawn apart from the sole (big toe first).
  static final Path soleToes = _ovals([(100, 68, 30, 38), ..._soleLesserToes]);

  /// The toes seen from above. On the top view they are not selectable themselves, only their tips and the gaps.
  static final Path topToes = _ovals([
    (100, 70, 30, 40),
    (152, 56, 17, 22),
    (186, 66, 15, 19),
    (216, 82, 13, 16),
    (241, 103, 11, 13),
  ]);

  /// The toenails, which are the toe-tip regions (big toe first).
  static const _nails = [
    (100.0, 46.0, 17.0, 14.0),
    (152.0, 38.0, 10.0, 9.0),
    (186.0, 50.0, 9.0, 8.0),
    (216.0, 67.0, 8.0, 7.0),
    (241.0, 90.0, 7.0, 6.0),
  ];
  static final Path nails = _ovals(_nails);

  /// The drawing for [view]: its outline and its toes.
  static Path outlineOf(FootView view) => view == FootView.sole ? outline : topOutline;
  static Path toesOf(FootView view) => view == FootView.sole ? soleToes : topToes;

  // A region cut to its view's outline, so neither its fill nor a tap reaches past the edge of the foot.
  static Path _inSole(Path shape) => Path.combine(PathOperation.intersect, shape, outline);
  static Path _inTop(Path shape) => Path.combine(PathOperation.intersect, shape, topOutline);

  /// Every region, the small ones first: a tap goes to the first region whose shape holds it. Labels sit where the
  /// design centres its name pills.
  static final List<FootRegion> regions = [
    // The sole.
    FootRegion('plantar_hallux', FootView.sole, _oval(100, 68, 30, 38), _at(100, 70)),
    FootRegion('plantar_lesser_toes', FootView.sole, _ovals(_soleLesserToes), _at(196, 28)),
    FootRegion('plantar_first_metatarsal_head', FootView.sole, _inSole(_oval(104, 150, 34, 27)), _at(104, 151)),
    FootRegion('plantar_lesser_metatarsal_heads', FootView.sole, _inSole(_oval(194, 158, 52, 27)), _at(196, 159)),
    FootRegion('plantar_forefoot_other', FootView.sole, _inSole(_rect(40, 108, 250, 106)), _at(166, 198)),
    FootRegion('plantar_midfoot', FootView.sole, _inSole(_rect(40, 214, 250, 128)), _at(166, 282)),
    FootRegion('plantar_hindfoot', FootView.sole, _inSole(_rect(40, 342, 250, 128)), _at(160, 404)),
    // The top, toe tips and sides.
    FootRegion('apex_hallux', FootView.top, _ovals([_nails.first]), _at(100, 8)),
    FootRegion('apex_lesser_toes', FootView.top, _ovals(_nails.skip(1).toList()), _at(214, 22)),
    FootRegion(
      'interdigital',
      FootView.top,
      _ovals([(128, 84, 7, 17), (170, 78, 5, 15), (202, 90, 5, 13), (230, 108, 4, 11)]),
      _at(170, 132),
    ),
    FootRegion('medial', FootView.top, _inTop(_rect(40, 124, 64, 346)), _at(80, 300)),
    FootRegion('lateral', FootView.top, _inTop(_rect(228, 124, 62, 346)), _at(248, 300)),
    FootRegion('dorsal', FootView.top, _inTop(_rect(104, 112, 124, 358)), _at(166, 330)),
  ];

  static FootRegion region(String code) => regions.firstWhere((r) => r.code == code);

  /// The site a tap at [point] (canvas coordinates) means on [view], or null outside every region.
  static String? hitTest(FootView view, Offset point) {
    for (final r in regions) {
      if (r.view == view && r.shape.contains(point)) return r.code;
    }
    return null;
  }

  /// A point inside each region where a tap means that region (tests tap here). Most labels sit on their region;
  /// these do not (they are above the toes, or past the edge of the foot), so a point inside is named instead.
  static Offset tapPointOf(String code) => switch (code) {
    'plantar_lesser_toes' => _at(152, 54),
    'apex_hallux' => _at(100, 46),
    'apex_lesser_toes' => _at(152, 38),
    'interdigital' => _at(128, 84),
    'medial' => _at(90, 200),
    'lateral' => _at(240, 200),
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
  static const _edge = Color(0x73462614); // rgba(70,38,20,.45)
  static const _crease = Color(0x40502C16); // rgba(80,44,22,.25)
  static const _shadow = Color(0x381E3F70); // deep blue, 22 %
  static const _chosen = Color(0xD12F5E9E); // rgba(47,94,158,.82)
  static const _ink = Color(0xFF111827);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / FootMap.size.width;
    canvas.save();
    canvas.scale(scale);

    final outline = FootMap.outlineOf(view);
    final toes = FootMap.toesOf(view);

    // The foot: a deep-blue shadow 22 % strong, offset down and right, then the skin.
    final skin = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: _skin,
        stops: [0, 0.55, 1],
      ).createShader(Offset.zero & FootMap.size);
    final shadow = Paint()..color = _shadow;
    canvas.drawPath(outline.shift(const Offset(6, 10)), shadow);
    canvas.drawPath(toes.shift(const Offset(6, 10)), shadow);
    canvas.drawPath(outline, skin);
    canvas.drawPath(toes, skin);

    // Drawn detail, not regions: the arch crease and soft highlights on the sole; toenails and tendons on the top.
    if (view == FootView.sole) {
      canvas.drawPath(
        Path()
          ..moveTo(112, 314)
          ..cubicTo(122, 284, 118, 260, 104, 240),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..color = _crease,
      );
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(160, 418), width: 88, height: 68),
        Paint()..color = const Color(0x1AFFFFFF),
      );
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(150, 172), width: 144, height: 44),
        Paint()..color = const Color(0x14FFFFFF),
      );
    } else {
      canvas.drawPath(FootMap.nails, Paint()..color = const Color(0x8CFFECE0));
      canvas.drawPath(
        FootMap.nails,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = _crease,
      );
      canvas.drawPath(
        Path()
          ..moveTo(128, 164)
          ..cubicTo(140, 244, 142, 344, 136, 434)
          ..moveTo(196, 164)
          ..cubicTo(186, 244, 186, 344, 192, 434),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = const Color(0x24502C16),
      );
    }

    // Big regions first, so the small ones stay visible on top: almost clear, with a dashed white edge.
    final regions = FootMap.regions.reversed.where((r) => r.view == view).toList();
    final dash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = const Color(0x8CFFFFFF);
    for (final r in regions) {
      canvas.drawPath(r.shape, Paint()..color = const Color(0x0AFFFFFF));
      canvas.drawPath(_dashed(r.shape, 4, 4), dash);
    }

    // The chosen region, with a solid white edge.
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

    // The edge of the foot and of each toe, over the regions.
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..color = _edge;
    canvas.drawPath(outline, edge..strokeWidth = 1.6);
    canvas.drawPath(toes, edge..strokeWidth = 1.4);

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
      Rect.fromCenter(center: at, width: painter.width + 16, height: 20),
      const Radius.circular(10),
    );
    canvas.drawRRect(box, Paint()..color = selected ? _ink : const Color(0xE0FFFFFF));
    canvas.drawRRect(
      box,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xE6FFFFFF),
    );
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
      // At most 270 wide (443 tall), so the whole foot fits above the bottom bar on a phone without scrolling.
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
