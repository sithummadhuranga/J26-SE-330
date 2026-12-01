import 'package:flutter/material.dart';

import '../theme.dart';
import 'pressable.dart';

@immutable
class Segment<T> {
  const Segment(this.value, this.label);
  final T value;
  final String label;
}

/// The pill segmented control (`.seg`): a fill track, the selected segment raised in the background colour.
/// Used for tri-state checks (Yes / No / Not recorded), photo source, view switches and filters.
/// Segments wrap their text instead of truncating, so long Sinhala and Tamil labels stay readable at 200 %.
class SegmentedControl<T> extends StatelessWidget {
  const SegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.semanticLabel,
  });

  final List<Segment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  /// Names the group for screen readers, e.g. "Pedal pulses present".
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final onColor = dark ? const Color(0xFF3A4045) : t.background;

    return Semantics(
      container: true,
      label: semanticLabel,
      explicitChildNodes: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: t.fill, borderRadius: BorderRadius.circular(WoundRadii.pill)),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < segments.length; i++) ...[
                if (i > 0) const SizedBox(width: 2),
                Expanded(
                  child: _SegmentButton(
                    label: segments[i].label,
                    on: segments[i].value == selected,
                    onColor: onColor,
                    reduce: reduce,
                    onTap: () => onChanged(segments[i].value),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.label,
    required this.on,
    required this.onColor,
    required this.reduce,
    required this.onTap,
  });

  final String label;
  final bool on;
  final Color onColor;
  final bool reduce;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      child: Pressable(
        onPressed: onTap,
        selected: on,
        borderRadius: BorderRadius.circular(WoundRadii.pill),
        child: AnimatedContainer(
          duration: reduce ? Duration.zero : WoundMotion.medium,
          curve: WoundMotion.spring,
          constraints: const BoxConstraints(minHeight: 38),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? onColor : Colors.transparent,
            borderRadius: BorderRadius.circular(WoundRadii.pill),
            boxShadow: on
                ? const [
                    BoxShadow(color: Color(0x1F000000), blurRadius: 2, offset: Offset(0, 1)),
                    BoxShadow(color: Color(0x0A000000), spreadRadius: 0.5),
                  ]
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: WoundText.subhead.copyWith(
              fontSize: 14,
              height: 1.2,
              color: t.label,
              fontWeight: on ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

/// A horizontally scrolling row of filter chips (`.chiprow` + `.fchip`), e.g. ward filters.
class FilterChipRow<T> extends StatelessWidget {
  const FilterChipRow({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.semanticLabel,
  });

  final List<Segment<T>> options;
  final T? selected;
  final ValueChanged<T> onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      container: true,
      label: semanticLabel,
      explicitChildNodes: true,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        // Bleeds to the screen edges like the prototype (margin 0 -16px; padding 0 16px).
        padding: const EdgeInsets.symmetric(horizontal: 16),
        clipBehavior: Clip.none,
        child: Row(
          children: [
            for (var i = 0; i < options.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Pressable(
                onPressed: () => onChanged(options[i].value),
                selected: options[i].value == selected,
                borderRadius: BorderRadius.circular(WoundRadii.pill),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: options[i].value == selected ? t.tint : t.fill,
                    borderRadius: BorderRadius.circular(WoundRadii.pill),
                  ),
                  child: Text(
                    options[i].label,
                    style: WoundText.subhead.copyWith(
                      fontSize: 14,
                      color: options[i].value == selected ? t.onTint : t.label,
                      fontWeight: options[i].value == selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
