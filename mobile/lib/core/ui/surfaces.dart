import 'package:flutter/material.dart';

import '../theme.dart';
import 'icons.dart';
import 'pressable.dart';

BoxDecoration _cellDecoration(WoundTokens t, {List<BoxShadow>? shadow, Color? color}) => BoxDecoration(
  color: color ?? t.cell,
  borderRadius: BorderRadius.circular(WoundRadii.m),
  boxShadow: shadow ?? t.cardShadow,
  border: t.cellBorder.a == 0 ? null : Border.all(color: t.cellBorder),
);

/// A solid content card (`.card`): radius 14, 18 px padding, a hairline-weight shadow. Never glass.
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onPressed,
    this.semanticLabel,
    this.raised = false,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onPressed;
  final String? semanticLabel;

  /// The Home "New assessment" card, which sits over the band, has a slightly deeper shadow.
  final bool raised;

  /// Override the cell colour (inside sheets the prototype uses the fill colour, with no shadow).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final card = DecoratedBox(
      decoration: _cellDecoration(
        t,
        shadow: color != null ? const [] : (raised ? t.raisedCardShadow : null),
        color: color,
      ),
      child: Padding(padding: padding, child: child),
    );
    if (onPressed == null) return card;
    return Pressable(onPressed: onPressed, semanticLabel: semanticLabel, child: card);
  }
}

/// How far the hairline between rows is inset from the left: plain rows 16, rows with a 32 px tile 60, rows with a
/// 60 px thumbnail 88.
enum RowInset {
  plain(16),
  tile(60),
  thumbnail(88);

  const RowInset(this.left);
  final double left;
}

/// A grouped list (`.group`): rows on one card, separated by 0.5 px hairlines.
class GroupedList extends StatelessWidget {
  const GroupedList({super.key, required this.children, this.inset = RowInset.plain, this.color});

  final List<Widget> children;
  final RowInset inset;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
          Padding(
            padding: EdgeInsets.only(left: inset.left, right: 16),
            child: Container(height: WoundTokens.hairline, color: t.separator),
          ),
        );
      }
      rows.add(children[i]);
    }
    return DecoratedBox(
      decoration: _cellDecoration(t, color: color, shadow: color != null ? const [] : null),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(WoundRadii.m),
        child: Column(mainAxisSize: MainAxisSize.min, children: rows),
      ),
    );
  }
}

/// One row in a [GroupedList] (`.row`): at least 48 px tall, 12/16 padding, 12 px gaps.
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.below,
    this.onPressed,
    this.onLongPress,
    this.longPressLabel,
    this.semanticLabel,
    this.showChevron = false,
    this.selected,
    this.titleStyle,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;

  /// Extra content under the subtitle (tissue mix bar, sync status).
  final Widget? below;

  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final String? longPressLabel;

  /// A full sentence for screen readers. When set, the row's own text is not read separately.
  final String? semanticLabel;
  final bool showChevron;
  final bool? selected;
  final TextStyle? titleStyle;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: titleStyle ?? WoundText.body.copyWith(color: t.label, fontWeight: FontWeight.w600)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: WoundText.subhead.copyWith(color: t.secondaryLabel)),
                  ],
                  if (below != null) ...[const SizedBox(height: 2), below!],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 12), trailing!],
            if (showChevron) ...[
              const SizedBox(width: 8),
              Icon(WoundIcons.chevronRight, size: 18, color: t.tertiaryLabel),
            ],
          ],
        ),
      ),
    );
    if (onPressed == null && onLongPress == null) {
      return Semantics(label: semanticLabel, excludeSemantics: semanticLabel != null, child: content);
    }
    return Pressable(
      onPressed: onPressed,
      onLongPress: onLongPress,
      longPressLabel: longPressLabel,
      semanticLabel: semanticLabel,
      excludeChildSemantics: semanticLabel != null,
      selected: selected,
      borderRadius: BorderRadius.zero,
      pressedColor: t.fill,
      child: content,
    );
  }
}

/// Upper-case grouped-list header (`.sec-label`).
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
    child: Semantics(
      header: true,
      child: Text(text.toUpperCase(), style: WoundText.sectionLabel.copyWith(color: context.tokens.secondaryLabel)),
    ),
  );
}

/// A section title with an optional action on the right (`.sec-row`), e.g. "Recent" and "See all".
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 0, 8),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(title, style: WoundText.title3.copyWith(color: context.tokens.label)),
          ),
        ),
        ?action,
      ],
    ),
  );
}

/// Small grey note under a group (`.foot`).
class SectionFooter extends StatelessWidget {
  const SectionFooter(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
    child: Text(text, style: WoundText.footnote.copyWith(color: context.tokens.secondaryLabel)),
  );
}

enum NoticeTone { info, attention, neutral }

/// An inline notice (`.notice`). Notices stay inline; there are no routine pop-ups (hard rule 7).
/// Every notice has an icon and text as well as colour (hard rule 4).
class InlineNotice extends StatelessWidget {
  const InlineNotice({super.key, required this.text, this.tone = NoticeTone.info, this.icon});

  final String text;
  final NoticeTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (bg, fg, defaultIcon) = switch (tone) {
      NoticeTone.info => (t.infoFill, t.info, WoundIcons.info),
      NoticeTone.attention => (t.warningFill, t.warning, WoundIcons.warn),
      NoticeTone.neutral => (t.fill, t.secondaryLabel, WoundIcons.info),
    };
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(WoundRadii.s)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon ?? defaultIcon, size: 18, color: fg),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: WoundText.subhead.copyWith(color: t.label))),
          ],
        ),
      ),
    );
  }
}

/// A plain inline note on a cell (`.note`), e.g. the Home offline line.
class InlineNote extends StatelessWidget {
  const InlineNote({super.key, required this.text, required this.icon});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: _cellDecoration(t),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: t.secondaryLabel),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: WoundText.subhead.copyWith(color: t.label))),
        ],
      ),
    );
  }
}
