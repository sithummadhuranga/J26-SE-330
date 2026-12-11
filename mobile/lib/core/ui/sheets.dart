import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'buttons.dart';
import 'icons.dart';
import 'pressable.dart';

/// Opens a sheet (`.sheet`): sheet glass blurred by 24, 30 px top corners, over the dimmed and blurred page.
/// Put a [SheetHeader] first. [large] fills the screen below the status bar; otherwise it fits its content up to
/// 92 % of the screen.
Future<T?> showWoundSheet<T>({required BuildContext context, required WidgetBuilder builder, bool large = true}) {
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
      final body = ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(WoundRadii.sheet)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: ColoredBox(color: context.tokens.glassStrong, child: builder(context)),
        ),
      );
      return large
          ? SizedBox(height: height - 14, child: body)
          : ConstrainedBox(
              constraints: BoxConstraints(maxHeight: height * 0.92),
              child: body,
            );
    },
  );
}

/// The grab handle and title row at the top of a sheet: a 40 × 5 handle, the title (21 Bold) on the left and the
/// close button on the right. [leading] is for a back button inside a multi-step sheet.
class SheetHeader extends StatelessWidget {
  const SheetHeader({super.key, required this.title, this.leading, this.trailing});

  final String title;
  final Widget? leading;

  /// Usually a [SheetCloseButton].
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 14, 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 5,
            decoration: BoxDecoration(color: const Color(0xFFD1D7E0), borderRadius: BorderRadius.circular(3)),
          ),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: 8)],
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title, style: WoundText.title2.copyWith(color: t.label)),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The pinned footer of a sheet: the buttons on sheet glass, fading in at the top edge.
class SheetFooter extends StatelessWidget {
  const SheetFooter({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(20, 16, 20, bottom + 22),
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
  const SheetAction({required this.label, required this.onPressed, this.destructive = false, this.key});

  final String label;
  final VoidCallback onPressed;

  /// A key for the button, so tests and tools can find it.
  final Key? key;

  /// Red text. Only for actions that delete or remove something (hard rule 5).
  final bool destructive;
}

/// A confirmation sheet for destructive or security actions (rule 18): it always says what will happen in
/// [message], then the actions as full-width buttons, stacked, and Cancel last. A destructive action is red
/// (rule 14). When [confirmLabel] is set, destructive actions stay disabled until the person ticks it.
Future<void> showWoundActionSheet({
  required BuildContext context,
  required String title,
  required String message,
  required List<SheetAction> actions,
  String? confirmLabel,
  String cancelLabel = 'Cancel',
  Key? messageKey,
}) {
  final t = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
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
      messageKey: messageKey,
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
    this.messageKey,
  });

  final String title;
  final String message;
  final List<SheetAction> actions;
  final String? confirmLabel;
  final String cancelLabel;
  final Key? messageKey;

  @override
  State<_ActionSheet> createState() => _ActionSheetState();
}

class _ActionSheetState extends State<_ActionSheet> {
  bool _confirmed = false;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final needsConfirm = widget.confirmLabel != null;

    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: widget.title,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(WoundRadii.sheet)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: ColoredBox(
            color: t.glassStrong,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SheetHeader(title: widget.title),
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, 0, 20, bottom + 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          widget.message,
                          key: widget.messageKey,
                          style: WoundText.body.copyWith(fontSize: 15, height: 1.55, color: t.mutedLabel),
                        ),
                        if (needsConfirm) ...[
                          const SizedBox(height: 10),
                          Semantics(
                            checked: _confirmed,
                            child: Pressable(
                              onPressed: () => setState(() => _confirmed = !_confirmed),
                              borderRadius: BorderRadius.circular(WoundRadii.field),
                              pressedColor: t.fill,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                child: Row(
                                  children: [
                                    Icon(
                                      _confirmed ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                                      color: _confirmed ? t.destructive : t.secondaryLabel,
                                      size: 22,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        widget.confirmLabel!,
                                        style: WoundText.subhead.copyWith(color: t.label),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                        for (final a in widget.actions) ...[
                          const SizedBox(height: 10),
                          WoundButton(
                            key: a.key,
                            label: a.label,
                            block: true,
                            variant: a.destructive ? ButtonVariant.destructive : ButtonVariant.filled,
                            onPressed: a.destructive && needsConfirm && !_confirmed
                                ? null
                                : () {
                                    Navigator.of(context).pop();
                                    a.onPressed();
                                  },
                          ),
                        ],
                        const SizedBox(height: 10),
                        WoundButton(
                          label: widget.cancelLabel,
                          block: true,
                          variant: ButtonVariant.gray,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The close button of a sheet: a 44 px light-glass circle with an × (`.ico`).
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
        decoration: BoxDecoration(
          color: t.glass,
          shape: BoxShape.circle,
          border: Border.all(color: t.cardRim),
        ),
        child: Icon(back ? WoundIcons.chevronLeft : WoundIcons.close, size: 18, color: t.label),
      ),
    );
  }
}
