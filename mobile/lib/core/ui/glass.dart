import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme.dart';

/// A frosted surface (§4) that really blurs what scrolls behind it: the tab bar, the sticky app bar, pills, sheets
/// and pinned bars. Cards and notices do not need it: they sit on the still page background, where blurring
/// changes nothing, so they are drawn translucent without a blur (§4's own advice for older Android).
/// Under increased contrast the token colours are opaque, so the blur has no visible effect.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(WoundRadii.pill)),
    this.strong = false,
    this.shadow = true,
    this.blur = 20,
    this.color,
    this.rim,
  });

  final Widget child;
  final BorderRadius borderRadius;

  /// The sheet glass (`.sheet`) instead of the light glass (`.glass`).
  final bool strong;
  final bool shadow;

  /// The CSS blur radius; Flutter's sigma is half of it.
  final double blur;

  /// Override the fill (the tab bar's dark glass) and the 1 px rim.
  final Color? color;
  final Color? rim;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final edge = rim ?? (color == null ? t.cardRim : null);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: borderRadius, boxShadow: shadow ? t.glassShadow : null),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur / 2, sigmaY: blur / 2),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color ?? (strong ? t.glassStrong : t.glass),
              borderRadius: borderRadius,
              border: edge == null ? null : Border.all(color: edge),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// The page ground with its colour spots (§2), drawn once behind a whole screen. Put it under the screen's
/// content, for example as the Scaffold body's first layer: `WoundBackdrop(child: ListView(...))`.
class WoundBackdrop extends StatelessWidget {
  const WoundBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return CustomPaint(
      painter: _BackdropPainter(t.groupedBackground, t.backdrop),
      // The spots never change while the page scrolls, so they are kept apart from the content's repaints.
      isComplex: true,
      child: child,
    );
  }
}

class _BackdropPainter extends CustomPainter {
  _BackdropPainter(this.ground, this.spots);

  final Color ground;
  final List<BackdropSpot> spots;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = ground);
    for (final s in spots) {
      // The design's left/top/right/bottom offsets, measured from the spot's anchor corner.
      final r = s.diameter / 2;
      final x = s.anchor.x < 0 ? s.offset.dx + r : size.width - (s.offset.dx + r);
      final y = s.anchor.y < 0 ? s.offset.dy + r : size.height - (s.offset.dy + r);
      final centre = Offset(x, y);
      // A circle blurred by 80 px reaches about 80 px past its edge, fading out.
      final reach = r + 80;
      canvas.drawCircle(
        centre,
        reach,
        Paint()
          ..shader = RadialGradient(
            colors: [s.color, s.color, s.color.withValues(alpha: 0)],
            stops: [0, (r - 80).clamp(0, reach) / reach, 1],
          ).createShader(Rect.fromCircle(center: centre, radius: reach)),
      );
    }
  }

  @override
  bool shouldRepaint(_BackdropPainter old) => old.ground != ground || old.spots != spots;
}

/// Shadows drawn only outside a rounded box, the way CSS draws `box-shadow`. Flutter's own box shadow also paints
/// under the box, which shows through a see-through glass card as a grey smudge.
class OuterShadow extends StatelessWidget {
  const OuterShadow({super.key, required this.shadows, required this.borderRadius, required this.child});

  final List<BoxShadow> shadows;
  final BorderRadius borderRadius;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      shadows.isEmpty ? child : CustomPaint(painter: _OuterShadowPainter(shadows, borderRadius), child: child);
}

class _OuterShadowPainter extends CustomPainter {
  _OuterShadowPainter(this.shadows, this.borderRadius);

  final List<BoxShadow> shadows;
  final BorderRadius borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final box = borderRadius.toRRect(Offset.zero & size);
    canvas.save();
    // Everything except the box itself.
    canvas.clipPath(
      Path.combine(PathOperation.difference, Path()..addRect((Offset.zero & size).inflate(400)), Path()..addRRect(box)),
    );
    for (final s in shadows) {
      canvas.drawRRect(box.shift(s.offset).inflate(s.spreadRadius), s.toPaint());
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OuterShadowPainter old) => old.shadows != shadows || old.borderRadius != borderRadius;
}
