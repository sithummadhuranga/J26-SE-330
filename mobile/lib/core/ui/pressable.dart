import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/semantics.dart';

import '../theme.dart';

/// Press feedback used by every tappable surface: dim to 72 % and scale to 0.98, no bounce (v3 `.press:active`).
/// Also gives the control a button role, a semantic label, keyboard activation and a visible focus ring.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    required this.onPressed,
    this.semanticLabel,
    this.onLongPress,
    this.longPressLabel,
    this.borderRadius = const BorderRadius.all(Radius.circular(WoundRadii.m)),
    this.pressedColor,
    this.selected,
    this.excludeChildSemantics = false,
  });

  final Widget child;
  final VoidCallback? onPressed;

  /// Read by screen readers. Required when the child has no readable text.
  final String? semanticLabel;

  /// Long press opens extra options. [longPressLabel] names it as a custom accessibility action, so screen-reader
  /// users can reach it without a long press.
  final VoidCallback? onLongPress;
  final String? longPressLabel;

  final BorderRadius borderRadius;

  /// Optional background shown while pressed (list rows use the fill colour instead of dimming).
  final Color? pressedColor;

  /// For toggle-like controls (tabs, chips, segments).
  final bool? selected;

  final bool excludeChildSemantics;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  bool _focused = false;

  bool get _enabled => widget.onPressed != null;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final useFill = widget.pressedColor != null;
    final pressed = _down && _enabled;

    Widget child = widget.child;
    if (useFill) {
      child = AnimatedContainer(
        duration: reduce ? Duration.zero : WoundMotion.short,
        decoration: BoxDecoration(
          color: pressed ? widget.pressedColor : Colors.transparent,
          borderRadius: widget.borderRadius,
        ),
        child: child,
      );
    } else {
      child = AnimatedOpacity(
        duration: reduce ? Duration.zero : WoundMotion.short,
        opacity: pressed ? WoundTokens.pressedOpacity : 1,
        child: AnimatedScale(
          duration: reduce ? Duration.zero : WoundMotion.short,
          curve: WoundMotion.ease,
          scale: pressed && !reduce ? WoundTokens.pressedScale : 1,
          child: child,
        ),
      );
    }

    if (_focused) {
      child = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: widget.borderRadius,
          border: Border.all(color: t.focus, width: 3, strokeAlign: BorderSide.strokeAlignOutside),
        ),
        child: child,
      );
    }

    return Semantics(
      button: true,
      enabled: _enabled,
      selected: widget.selected,
      label: widget.semanticLabel,
      excludeSemantics: widget.excludeChildSemantics,
      customSemanticsActions: widget.onLongPress != null && widget.longPressLabel != null
          ? {CustomSemanticsAction(label: widget.longPressLabel!): widget.onLongPress!}
          : null,
      child: FocusableActionDetector(
        enabled: _enabled,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onPressed?.call()),
        },
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _enabled ? (_) => _set(true) : null,
          onTapUp: _enabled ? (_) => _set(false) : null,
          onTapCancel: () => _set(false),
          onTap: widget.onPressed,
          onLongPress: widget.onLongPress == null
              ? null
              : () {
                  _set(false);
                  HapticFeedback.mediumImpact();
                  widget.onLongPress!();
                },
          child: child,
        ),
      ),
    );
  }
}
