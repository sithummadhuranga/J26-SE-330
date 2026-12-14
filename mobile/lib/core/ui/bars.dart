import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'buttons.dart';
import 'icons.dart';

/// The sticky app bar (§4): page-coloured glass blurred by 16, a round glass back button, a centred title, and
/// actions on the right (for example a ghost "Done"). Use with `Scaffold(extendBodyBehindAppBar: true)`, the page
/// background in the body, and the content inside [BelowGlassAppBar].
class GlassAppBar extends StatelessWidget implements PreferredSizeWidget {
  const GlassAppBar({super.key, required this.title, this.actions = const [], this.showBack = true, this.onBack});

  final String title;
  final List<Widget> actions;

  /// False hides the back button (Analyzing while it runs; the summary after a new assessment).
  final bool showBack;
  final VoidCallback? onBack;

  @override
  Size get preferredSize => const Size.fromHeight(60);

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final canPop = showBack && (ModalRoute.of(context)?.canPop ?? false);
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: ColoredBox(
          color: t.bar,
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              height: preferredSize.height,
              child: NavigationToolbar(
                leading: canPop
                    ? Padding(
                        padding: const EdgeInsets.only(left: 12),
                        // Centred, so the toolbar's height does not stretch the round button.
                        child: Center(
                          widthFactor: 1,
                          child: RoundIconButton(
                            key: const Key('back'),
                            icon: WoundIcons.chevronLeft,
                            semanticLabel: 'Back',
                            onPressed: onBack ?? () => Navigator.of(context).maybePop(),
                          ),
                        ),
                      )
                    : null,
                middle: Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: WoundText.headline.copyWith(fontSize: 17, color: t.label),
                  ),
                ),
                trailing: actions.isEmpty
                    ? null
                    : Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Row(mainAxisSize: MainAxisSize.min, children: actions),
                      ),
                centerMiddle: true,
                middleSpacing: 12,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The scrolling content of a screen with a [GlassAppBar]. The page background runs on behind the bar, but the
/// content starts below it, so a field scrolled into view (by focus or a screen reader) is never left under the
/// bar where a tap would reach the bar instead.
class BelowGlassAppBar extends StatelessWidget {
  const BelowGlassAppBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    // With `extendBodyBehindAppBar` the Scaffold already counts the app bar in the top padding.
    padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
    child: MediaQuery.removePadding(context: context, removeTop: true, child: child),
  );
}

/// The sticky action bar (§6, Assessment summary): a fade from transparent to the page colour, the main button, and
/// an optional status line under it. Put it in `Scaffold.bottomNavigationBar` so it never scrolls away.
class StickyActionBar extends StatelessWidget {
  const StickyActionBar({super.key, required this.child, this.status});

  final Widget child;

  /// Shown under the button, for example why it is still disabled.
  final Widget? status;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 22, 16, 12 + bottom),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.35],
          colors: [t.groupedBackground.withValues(alpha: 0), t.groupedBackground],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          child,
          if (status != null) ...[const SizedBox(height: 10), status!],
        ],
      ),
    );
  }
}

/// The pinned bottom bar of the ulcer site screen (§4): sheet-like glass, 26 px top corners, a white top edge.
class PinnedGlassBar extends StatelessWidget {
  const PinnedGlassBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 11, sigmaY: 11),
        child: Container(
          padding: EdgeInsets.fromLTRB(20, 14, 20, 12 + bottom),
          decoration: BoxDecoration(
            // rgba(246,248,252,.78); opaque under increased contrast.
            color: t.glassStrong.a == 1 ? t.glassStrong : t.glassStrong.withValues(alpha: 0.78),
            border: Border(top: BorderSide(color: t.cardRim)),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// The toast (`.toast`): an ink pill above the tab bar with a dismiss button. Use for confirmations only; anything
/// the clinician must act on stays inline (no routine pop-ups).
void showWoundToast(BuildContext context, String text, {bool aboveDock = true}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(text),
      margin: EdgeInsets.fromLTRB(16, 0, 16, aboveDock ? 94 : 16),
      showCloseIcon: true,
      closeIconColor: context.tokens.onPrimary,
    ),
  );
}
