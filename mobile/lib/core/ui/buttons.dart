import 'package:flutter/material.dart';

import '../theme.dart';
import 'glass.dart';
import 'pressable.dart';

/// Button styles from the prototype: `filled` (primary), `tinted`, `gray` (secondary), `plain` (text only),
/// and `destructive` (red, for destructive actions only, hard rule 5).
enum ButtonVariant { filled, tinted, gray, plain, destructive }

/// `.btn` (52 px, 17 pt) or `.btn-m` (44 px, 15 pt).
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
    final (bg, fg) = switch (variant) {
      ButtonVariant.filled => (t.tint, t.onTint),
      ButtonVariant.tinted => (t.tintFill, t.tint),
      ButtonVariant.gray => (t.fill, t.label),
      ButtonVariant.plain => (Colors.transparent, t.tint),
      ButtonVariant.destructive => (t.destructive, t.onDestructive),
    };
    final large = size == ButtonSize.large;
    final style = (large ? WoundText.headline : WoundText.subhead.copyWith(fontWeight: FontWeight.w600)).copyWith(
      color: fg,
    );
    final enabled = onPressed != null;

    final body = Container(
      constraints: BoxConstraints(minHeight: large ? 52 : 44, minWidth: 44),
      padding: EdgeInsets.symmetric(horizontal: large ? 22 : 16, vertical: large ? 12 : 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(WoundRadii.pill)),
      child: Row(
        mainAxisSize: block ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[Icon(icon, size: 18, color: fg), const SizedBox(width: 8)],
          Flexible(child: Text(label, style: style, textAlign: TextAlign.center)),
        ],
      ),
    );

    return Pressable(
      onPressed: onPressed,
      semanticLabel: semanticLabel,
      borderRadius: BorderRadius.circular(WoundRadii.pill),
      // `.btn:disabled`: 38 % opacity.
      child: Opacity(opacity: enabled ? 1 : 0.38, child: body),
    );
  }
}

/// A 44 px round icon button. On glass for the floating nav (`.gbtn.glass`), or on a plain fill inside sheets.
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
          ? GlassSurface(child: glyph)
          : DecoratedBox(
              decoration: BoxDecoration(color: background ?? t.fill, shape: BoxShape.circle),
              child: glyph,
            ),
    );
  }
}
