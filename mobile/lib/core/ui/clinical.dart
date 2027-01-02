import 'package:flutter/material.dart';

import '../theme.dart';

/// One colour region of a wound and its share of the area.
@immutable
class TissueShare {
  const TissueShare({required this.label, required this.percent, required this.color});

  /// Plain name, e.g. "Red tissue". Read out by screen readers.
  final String label;

  /// 0 to 100.
  final double percent;

  /// The wound's own measured colour when available, otherwise one of the WoundTokens defaults.
  final Color color;
}

/// The thin tissue mix bar under an assessment row (`.mix`): each region in proportion, in the wound's own colours.
/// Colour is never the only signal (hard rule 4): the bar carries a full text equivalent for screen readers.
class TissueMixBar extends StatelessWidget {
  const TissueMixBar({super.key, required this.shares, this.maxWidth = 140, this.height = 6});

  final List<TissueShare> shares;
  final double maxWidth;
  final double height;

  static String describe(List<TissueShare> shares) =>
      'Tissue mix: ${shares.map((s) => '${s.label.toLowerCase()} ${s.percent.round()} percent').join(', ')}';

  @override
  Widget build(BuildContext context) {
    final total = shares.fold<double>(0, (a, s) => a + s.percent);
    if (shares.isEmpty || total <= 0) return const SizedBox.shrink();
    return Semantics(
      label: describe(shares),
      child: Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 2),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Container(
            height: height,
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(height / 2),
              border: Border.all(color: const Color(0x26000000), width: 0.5),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(height / 2),
              child: Row(
                children: [
                  for (final s in shares)
                    if (s.percent > 0)
                      Expanded(
                        flex: (s.percent / total * 1000).round().clamp(1, 1000).toInt(),
                        child: ColoredBox(color: s.color),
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

/// Wound area change since the last visit (`.chg`). Green "↓ 13%" when smaller, orange "↑ 5%" when larger,
/// grey "First" for a first visit. Arrow and number go with the colour (hard rule 4).
class ChangeChip extends StatelessWidget {
  const ChangeChip({super.key, required this.area, this.previousArea, this.previousDate});

  final double area;
  final double? previousArea;

  /// For the screen-reader sentence, e.g. "12 May".
  final String? previousDate;

  /// Rounded percentage change, or null on a first visit.
  static int? percentChange(double area, double? previous) {
    if (previous == null || previous <= 0) return null;
    return ((area - previous) / previous * 100).round();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final change = percentChange(area, previousArea);
    final String text;
    final String spoken;
    final Color bg;
    final Color fg;
    if (change == null) {
      text = 'First';
      spoken = 'First measurement';
      bg = t.fill;
      fg = t.secondaryLabel;
    } else if (area < previousArea!) {
      text = '↓ ${change.abs()}%';
      spoken = 'Smaller by ${change.abs()} percent${previousDate == null ? '' : ' since $previousDate'}';
      bg = t.successFill;
      fg = t.success;
    } else {
      text = '↑ ${change.abs()}%';
      spoken = 'Larger by ${change.abs()} percent${previousDate == null ? '' : ' since $previousDate'}';
      bg = t.warningFill;
      fg = t.warning;
    }
    return Semantics(
      label: spoken,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(WoundRadii.pill)),
        child: Text(text, style: WoundText.chip.copyWith(color: fg)),
      ),
    );
  }
}

/// Wound area with its unit, right-aligned in a list row (`.area-chip`), e.g. "1,240 mm²".
class AreaLabel extends StatelessWidget {
  const AreaLabel({super.key, required this.value, this.unit = 'mm²'});

  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: value),
          TextSpan(
            text: ' $unit',
            style: WoundText.chip.copyWith(color: t.secondaryLabel),
          ),
        ],
      ),
      textAlign: TextAlign.right,
      style: WoundText.areaChip.copyWith(color: t.label),
    );
  }
}

/// The wound image always sits on the neutral grey surface, in every theme (hard rule 2). No tint on the image.
class ImageSurface extends StatelessWidget {
  const ImageSurface({super.key, required this.child, this.padding = 10, this.radius = WoundRadii.s});

  final Widget child;
  final double padding;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(padding),
    decoration: BoxDecoration(color: WoundTokens.imageSurface, borderRadius: BorderRadius.circular(radius)),
    child: child,
  );
}

/// A 60 px wound thumbnail on the grey surface (`.thumb`), for assessment rows.
class WoundThumbnail extends StatelessWidget {
  const WoundThumbnail({super.key, required this.image});

  final ImageProvider? image;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: 60,
      height: 60,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: WoundTokens.imageSurface, borderRadius: BorderRadius.circular(16)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: image == null ? const SizedBox.expand() : Image(image: image!, fit: BoxFit.cover),
      ),
    ),
  );
}
