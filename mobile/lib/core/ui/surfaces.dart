import 'package:flutter/material.dart';

import '../theme.dart';
import 'glass.dart';
import 'icons.dart';
import 'pressable.dart';

BoxDecoration _cellDecoration(WoundTokens t, {Color? color}) => BoxDecoration(
  color: color ?? t.card,
  borderRadius: BorderRadius.circular(WoundRadii.m),
  border: Border.all(color: color == null ? t.cardRim : t.cellBorder),
);

/// A card's shadow, outside it only ([OuterShadow]); none on a solid-colour card.
Widget _cellShadow(WoundTokens t, {List<BoxShadow>? shadow, required Widget child}) =>
    OuterShadow(shadows: shadow ?? t.cardShadow, borderRadius: BorderRadius.circular(WoundRadii.m), child: child);

/// A glass content card (`.card`): white 66 % with a white rim, radius 24, 18 px padding, a soft blue drop shadow.
/// It sits on the still page background, so it is translucent without a live blur (see [GlassSurface]).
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

  /// A deeper shadow, for a card that floats over others.
  final bool raised;

  /// A solid colour instead of glass, with no shadow (inside sheets, or the ink wound-area card).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final card = _cellShadow(
      t,
      shadow: color != null ? const [] : (raised ? t.raisedCardShadow : null),
      child: DecoratedBox(
        decoration: _cellDecoration(t, color: color),
        child: Padding(padding: padding, child: child),
      ),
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

/// A grouped list: rows on one glass card, separated by 1 px dividers (`.hr`).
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
            child: Container(height: 1, color: t.separator),
          ),
        );
      }
      rows.add(children[i]);
    }
    return _cellShadow(
      t,
      shadow: color != null ? const [] : null,
      child: DecoratedBox(
        decoration: _cellDecoration(t, color: color),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(WoundRadii.m),
          child: Column(mainAxisSize: MainAxisSize.min, children: rows),
        ),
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
                  Text(
                    title,
                    style: titleStyle ?? WoundText.body.copyWith(color: t.label, fontWeight: FontWeight.w600),
                  ),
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

/// An inline notice (`.note`): light glass with a clinical-blue icon, or the orange glass warning (`.nw`).
/// Notices stay inline; there are no routine pop-ups. Every notice has an icon and words as well as colour (rule 15).
class InlineNotice extends StatelessWidget {
  const InlineNotice({super.key, required this.text, this.tone = NoticeTone.info, this.icon});

  final String text;
  final NoticeTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (bg, rim, fg, ink, defaultIcon) = switch (tone) {
      NoticeTone.info => (t.notice, t.noticeRim, t.tint, t.mutedLabel, WoundIcons.info),
      NoticeTone.attention => (t.warningNotice, t.warningNoticeRim, t.warning, t.warning, WoundIcons.warn),
      NoticeTone.neutral => (t.notice, t.noticeRim, t.secondaryLabel, t.mutedLabel, WoundIcons.info),
    };
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(WoundRadii.notice),
          border: Border.all(color: rim),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon ?? defaultIcon, size: 18, color: fg),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text, style: WoundText.notice.copyWith(color: ink)),
            ),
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
    return _cellShadow(
      t,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: _cellDecoration(t),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: t.secondaryLabel),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text, style: WoundText.subhead.copyWith(color: t.label)),
            ),
          ],
        ),
      ),
    );
  }
}

/// A key–value row (`.kv`): the label in secondary text on the left, the value SemiBold on the right, at least
/// 44 tall. Put several in a [SurfaceCard] with [KvDivider]s between them.
class KvRow extends StatelessWidget {
  const KvRow({super.key, required this.label, required this.value});

  final String label;

  /// Usually a [Text] or a [StatusBadge].
  final Widget value;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: WoundText.subhead.copyWith(color: t.secondaryLabel)),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Align(
              alignment: Alignment.centerRight,
              child: DefaultTextStyle.merge(
                textAlign: TextAlign.right,
                style: WoundText.subhead.copyWith(color: t.label, fontWeight: FontWeight.w600),
                child: value,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The 1 px divider between [KvRow]s (`.hr`).
class KvDivider extends StatelessWidget {
  const KvDivider({super.key});

  @override
  Widget build(BuildContext context) =>
      Container(height: 1, margin: const EdgeInsets.symmetric(vertical: 2), color: context.tokens.separator);
}

/// A tappable record on a glass card (§6 "Assessment card"): a thumbnail on the left, a bold title, a secondary
/// line, a status below, and a value on the right with its caption (the wound area).
class RecordCard extends StatelessWidget {
  const RecordCard({
    super.key,
    required this.title,
    required this.subtitle,
    this.leading,
    this.status,
    this.value,
    this.valueCaption,
    this.onPressed,
    this.semanticLabel,
  });

  /// A 60 px thumbnail on grey (`WoundThumbnail`), or an avatar.
  final Widget? leading;
  final String title;
  final String subtitle;
  final Widget? status;
  final String? value;
  final String? valueCaption;
  final VoidCallback? onPressed;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    // With large text there is no room for the value on the right, so it goes under the status instead.
    final large = MediaQuery.textScalerOf(context).scale(10) > 13;
    final valueBlock = value == null
        ? null
        : Column(
            crossAxisAlignment: large ? CrossAxisAlignment.start : CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(value!, style: WoundText.areaChip.copyWith(color: t.label)),
              if (valueCaption != null) Text(valueCaption!, style: WoundText.caption.copyWith(color: t.secondaryLabel)),
            ],
          );
    return SurfaceCard(
      onPressed: onPressed,
      semanticLabel: semanticLabel,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 14)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: WoundText.subhead.copyWith(fontSize: 15, fontWeight: FontWeight.w700, color: t.label),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: large ? 3 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: WoundText.footnote.copyWith(color: t.secondaryLabel),
                ),
                if (status != null) ...[const SizedBox(height: 8), status!],
                if (large && valueBlock != null) ...[const SizedBox(height: 8), valueBlock],
              ],
            ),
          ),
          if (!large && valueBlock != null) ...[const SizedBox(width: 12), valueBlock],
        ],
      ),
    );
  }
}
