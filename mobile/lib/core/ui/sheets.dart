import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'icons.dart';
import 'pressable.dart';

/// Opens a sheet in the prototype's style: strong glass, 22 px top corners, a grabber, a centred title with
/// optional leading and trailing controls. [large] fills the screen below the status bar; otherwise 58 %.
Future<T?> showWoundSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool large = true,
}) {
  final t = context.tokens;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    barrierColor: t.scrim,
    builder: (context) {
      final height = MediaQuery.sizeOf(context).height;
      return SizedBox(
        height: large ? height - 14 : height * 0.58,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(WoundRadii.sheet)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: ColoredBox(color: context.tokens.glassStrong, child: builder(context)),
          ),
        ),
      );
    },
  );
}

/// The grabber and title row at the top of a sheet (`.grabber` + `.sheet-h`).
class SheetHeader extends StatelessWidget {
  const SheetHeader({super.key, required this.title, this.leading, this.trailing});

  final String title;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 24,
          child: Center(
            child: Container(
              width: 38,
              height: 5,
              decoration: BoxDecoration(color: t.fillStrong, borderRadius: BorderRadius.circular(3)),
            ),
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Expanded(child: Align(alignment: Alignment.centerLeft, child: leading)),
                Flexible(
                  flex: 2,
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: WoundText.headline.copyWith(color: t.label),
                    ),
                  ),
                ),
                Expanded(child: Align(alignment: Alignment.centerRight, child: trailing)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The pinned footer of a sheet (`.sheet-foot`): the primary button on strong glass, fading in at the top edge.
class SheetFooter extends StatelessWidget {
  const SheetFooter({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 16, 16, bottom + 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.2],
          colors: [t.glassStrong.withValues(alpha: 0), t.glassStrong],
        ),
      ),
      child: child,
    );
  }
}

/// One button in an action sheet.
@immutable
class SheetAction {
  const SheetAction({required this.label, required this.onPressed, this.destructive = false});

  final String label;
  final VoidCallback onPressed;

  /// Red text. Only for actions that delete or remove something (hard rule 5).
  final bool destructive;
}

/// An action sheet (`.asheet`) for destructive or security actions (hard rule 6). It always says what will happen
/// in [message]. When [confirmLabel] is set, destructive actions stay disabled until the person ticks it.
Future<void> showWoundActionSheet({
  required BuildContext context,
  required String title,
  required String message,
  required List<SheetAction> actions,
  String? confirmLabel,
  String cancelLabel = 'Cancel',
}) {
  final t = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: t.scrim,
    showDragHandle: false,
    elevation: 0,
    builder: (context) => _ActionSheet(
      title: title,
      message: message,
      actions: actions,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
    ),
  );
}

class _ActionSheet extends StatefulWidget {
  const _ActionSheet({
    required this.title,
    required this.message,
    required this.actions,
    required this.confirmLabel,
    required this.cancelLabel,
  });

  final String title;
  final String message;
  final List<SheetAction> actions;
  final String? confirmLabel;
  final String cancelLabel;

  @override
  State<_ActionSheet> createState() => _ActionSheetState();
}

class _ActionSheetState extends State<_ActionSheet> {
  bool _confirmed = false;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final bottom = MediaQuery.paddingOf(context).bottom;

    Widget group(List<Widget> children) => ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: ColoredBox(
          color: t.glassStrong,
          child: Column(mainAxisSize: MainAxisSize.min, children: children),
        ),
      ),
    );

    Widget divider() => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(height: WoundTokens.hairline, color: t.separator),
    );

    Widget button(String label, VoidCallback? onPressed, {bool red = false}) => Pressable(
      onPressed: onPressed,
      borderRadius: BorderRadius.zero,
      pressedColor: t.fill,
      child: Opacity(
        opacity: onPressed == null ? 0.38 : 1,
        child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          alignment: Alignment.center,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: WoundText.body.copyWith(
              fontSize: 19,
              fontWeight: FontWeight.w600,
              color: red ? t.destructive : t.tint,
            ),
          ),
        ),
      ),
    );

    final needsConfirm = widget.confirmLabel != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(10, 0, 10, bottom + 2),
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        label: widget.title,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            group([
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
                child: Column(
                  children: [
                    Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      style: WoundText.subhead.copyWith(color: t.label, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.message,
                      textAlign: TextAlign.center,
                      style: WoundText.footnote.copyWith(color: t.secondaryLabel),
                    ),
                  ],
                ),
              ),
              if (needsConfirm) ...[
                divider(),
                Semantics(
                  checked: _confirmed,
                  child: Pressable(
                    onPressed: () => setState(() => _confirmed = !_confirmed),
                    borderRadius: BorderRadius.zero,
                    pressedColor: t.fill,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      child: Row(
                        children: [
                          Icon(
                            _confirmed ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                            color: _confirmed ? t.destructive : t.secondaryLabel,
                            size: 22,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(widget.confirmLabel!, style: WoundText.subhead.copyWith(color: t.label)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              for (final a in widget.actions) ...[
                divider(),
                button(
                  a.label,
                  a.destructive && needsConfirm && !_confirmed
                      ? null
                      : () {
                          Navigator.of(context).pop();
                          a.onPressed();
                        },
                  red: a.destructive,
                ),
              ],
            ]),
            const SizedBox(height: 8),
            group([button(widget.cancelLabel, () => Navigator.of(context).pop())]),
          ],
        ),
      ),
    );
  }
}

/// Leading "close" button for sheets: a small round fill button with an × (`.gbtn` on fill).
class SheetCloseButton extends StatelessWidget {
  const SheetCloseButton({super.key, this.label = 'Cancel', this.back = false, this.onPressed});

  final String label;

  /// A chevron instead of an ×, for going back a step inside a sheet.
  final bool back;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Pressable(
      onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
      semanticLabel: label,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: t.fill, shape: BoxShape.circle),
        child: Icon(back ? WoundIcons.chevronLeft : WoundIcons.close, size: 18, color: t.label),
      ),
    );
  }
}
