import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme.dart';

/// iOS-style translucent material for floating navigation only (tab bar, sync pill, sheets, menus).
/// Content never sits on glass. Under increased contrast the token colours are opaque, so the blur has no effect.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(WoundRadii.pill)),
    this.strong = false,
    this.shadow = true,
    this.blur = 20,
  });

  final Widget child;
  final BorderRadius borderRadius;

  /// `--glass-strong` (sheets, menus) instead of `--glass` (bars, pills).
  final bool strong;
  final bool shadow;
  final double blur;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: borderRadius, boxShadow: shadow ? t.glassShadow : null),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: ColoredBox(color: strong ? t.glassStrong : t.glass, child: child),
        ),
      ),
    );
  }
}
