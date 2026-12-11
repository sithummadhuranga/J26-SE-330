import 'package:flutter/material.dart';

import '../theme.dart';
import 'glass.dart';
import 'pressable.dart';

/// Button styles (§6): `filled` is the ink primary (`.pri`), `tinted` the blue tint (`.tint`), `gray` the light-glass
/// outline (`.out`), `plain` the clinical-blue ghost (`.gh`), and `destructive` red, only inside a confirmation
/// sheet (rules 14 and 18).
enum ButtonVariant { filled, tinted, gray, plain, destructive }

/// `.btn` (54 px, 16) or `.btn.sm` (42 px, 14).
enum ButtonSize { large, medium }

class WoundButton extends StatelessWidget {
  const WoundButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = ButtonVariant.filled,
    this.size = ButtonSize.large,
    this.icon,
    this.block = false,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final ButtonVariant variant;
  final ButtonSize size;
  final IconData? icon;

  /// Fill the available width.
  final bool block;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (bg, fg, border) = switch (variant) {
      ButtonVariant.filled => (t.primary, t.onPrimary, null),
      ButtonVariant.tinted => (t.tintFill, t.onTintFill, null),
      ButtonVariant.gray => (t.glass, t.label, t.outline),
      ButtonVariant.plain => (Colors.transparent, t.tint, null),
      ButtonVariant.destructive => (t.destructive, t.onDestructive, null),
    };
    final large = size == ButtonSize.large;
    final style = (large ? WoundText.headline : WoundText.headline.copyWith(fontSize: 14)).copyWith(color: fg);
    final enabled = onPressed != null;
    // A ghost button is 44 tall (§6); the others 54, or 42 when small.
    final height = variant == ButtonVariant.plain ? 44.0 : (large ? 54.0 : 42.0);

    final body = Container(
      constraints: BoxConstraints(minHeight: height, minWidth: 44),
      padding: EdgeInsets.symmetric(horizontal: variant == ButtonVariant.plain ? 12 : (large ? 22 : 16), vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(WoundRadii.pill),
        border: border == null ? null : Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: block ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[Icon(icon, size: 18, color: fg), const SizedBox(width: 8)],
          Flexible(
            child: Text(label, style: style, textAlign: TextAlign.center),
          ),
        ],
      ),
    );

    return Pressable(
      onPressed: onPressed,
      semanticLabel: semanticLabel,
      borderRadius: BorderRadius.circular(WoundRadii.pill),
      // Disabled: 40 % opacity (§6).
      child: Opacity(opacity: enabled ? 1 : 0.4, child: body),
    );
  }
}

/// A 44 px round icon button (`.ico`): light glass with a white rim (back, close), or a solid circle.
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onPressed,
    this.glass = true,
    this.background,
    this.foreground,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onPressed;

  /// Glass in the floating nav; false gives a solid circle in [background] (default: fill).
  final bool glass;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final glyph = SizedBox(
      width: 44,
      height: 44,
      child: Icon(icon, size: glass ? 22 : 18, color: foreground ?? t.label),
    );
    return Pressable(
      onPressed: onPressed,
      semanticLabel: semanticLabel,
      borderRadius: BorderRadius.circular(22),
      child: glass
          ? GlassSurface(shadow: false, child: glyph)
          : DecoratedBox(
              decoration: BoxDecoration(color: background ?? t.fill, shape: BoxShape.circle),
              child: glyph,
            ),
    );
  }
}
