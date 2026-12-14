import 'package:flutter/material.dart';

import '../theme.dart';
import 'buttons.dart';
import 'icons.dart';
import 'surfaces.dart';

enum StateTone { accent, neutral, attention }

/// A centred state card (§6 "Empty state"): a 52 px circle icon on blue tint, a title (17), one calm sentence (14),
/// an optional tint button.
/// Use the named constructors for the standard empty, error and offline states (hard rule 10).
class StateCard extends StatelessWidget {
  const StateCard({
    super.key,
    required this.icon,
    required this.title,
    this.body,
    this.tone = StateTone.neutral,
    this.actionLabel,
    this.onAction,
    this.actionVariant = ButtonVariant.gray,
    this.flat = false,
  });

  /// Nothing to show yet.
  const StateCard.empty({
    super.key,
    required this.title,
    this.body,
    this.icon = WoundIcons.camera,
    this.tone = StateTone.neutral,
    this.actionLabel,
    this.onAction,
    this.flat = false,
  }) : actionVariant = ButtonVariant.tinted;

  /// Something failed to load. Reassures that saved work is safe and offers a retry.
  const StateCard.error({
    super.key,
    required this.title,
    this.body = 'Your saved assessments are safe on this phone.',
    this.actionLabel = 'Try again',
    this.onAction,
    this.flat = false,
  }) : icon = WoundIcons.warn,
       tone = StateTone.attention,
       actionVariant = ButtonVariant.gray;

  /// Needs the network and there is none.
  const StateCard.offline({
    super.key,
    required this.title,
    this.body,
    this.actionLabel,
    this.onAction,
    this.flat = false,
  }) : icon = WoundIcons.cloudSlash,
       tone = StateTone.neutral,
       actionVariant = ButtonVariant.gray;

  final IconData icon;
  final String title;
  final String? body;
  final StateTone tone;
  final String? actionLabel;
  final VoidCallback? onAction;
  final ButtonVariant actionVariant;

  /// On a fill with no shadow, for use inside sheets.
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (bg, fg) = switch (tone) {
      StateTone.accent => (t.tintFill, t.tint),
      StateTone.neutral => (t.tintFill, t.tint),
      StateTone.attention => (t.warningFill, t.warning),
    };
    return SurfaceCard(
      color: flat ? t.cell : null,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
      child: Semantics(
        container: true,
        liveRegion: tone == StateTone.attention,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
                child: Icon(icon, color: fg),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: WoundText.headline.copyWith(fontSize: 17, fontWeight: FontWeight.w700, color: t.label),
            ),
            if (body != null) ...[
              const SizedBox(height: 6),
              Text(
                body!,
                textAlign: TextAlign.center,
                style: WoundText.subhead.copyWith(fontSize: 14, color: t.secondaryLabel),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 14),
              WoundButton(label: actionLabel!, onPressed: onAction, variant: actionVariant, size: ButtonSize.medium),
            ],
          ],
        ),
      ),
    );
  }
}

/// A shimmering placeholder block (`.sk`). Holds still when animations are off.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.width, required this.height, this.radius = 8});

  final double? width;
  final double height;
  final double radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final x = Curves.easeInOut.transform(_c.value);
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(1 - 4 * x, 0),
              end: Alignment(3 - 4 * x, 0),
              colors: [t.fill, t.fillStrong, t.fill],
              stops: const [0, 0.4, 0.8],
            ),
          ),
        );
      },
    );
  }
}

/// A loading group of placeholder rows, announced to screen readers as busy.
class LoadingRows extends StatelessWidget {
  const LoadingRows({super.key, required this.semanticLabel, this.count = 3, this.thumbnails = true});

  /// e.g. "Loading recent assessments".
  final String semanticLabel;
  final int count;
  final bool thumbnails;

  static const _widths = [0.6, 0.7, 0.55, 0.65];
  static const _subWidths = [0.4, 0.35, 0.45, 0.3];

  @override
  Widget build(BuildContext context) => Semantics(
    label: semanticLabel,
    excludeSemantics: true,
    child: GroupedList(
      inset: thumbnails ? RowInset.thumbnail : RowInset.plain,
      children: [
        for (var i = 0; i < count; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                if (thumbnails) ...[const Skeleton(width: 60, height: 60, radius: 16), const SizedBox(width: 12)],
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, c) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Skeleton(width: c.maxWidth * _widths[i % 4], height: 14),
                        const SizedBox(height: 8),
                        Skeleton(width: c.maxWidth * _subWidths[i % 4], height: 12),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
