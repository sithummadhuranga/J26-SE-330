import 'package:flutter/material.dart';

import '../theme.dart';
import 'pressable.dart';

@immutable
class Segment<T> {
  const Segment(this.value, this.label);
  final T value;
  final String label;
}

/// The segmented control (`.seg`): a light glass track, the selected segment in ink with white text.
/// Used for tri-state checks (Yes / No / Not recorded), photo source, view switches and filters.
/// Segments wrap their text instead of truncating, so long Sinhala and Tamil labels stay readable at 200 %.
class SegmentedControl<T> extends StatelessWidget {
  const SegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.semanticLabel,
    this.compact = false,
  });

  final List<Segment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  /// The small form for an app bar (the language switch): 38 px segments sized to their text, 3 px track padding.
  final bool compact;

  /// Names the group for screen readers, e.g. "Pedal pulses present".
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final reduce = MediaQuery.disableAnimationsOf(context);

    return Semantics(
      container: true,
      label: semanticLabel,
      explicitChildNodes: true,
      child: Container(
        constraints: BoxConstraints(minHeight: compact ? 44 : 52),
        padding: EdgeInsets.all(compact ? 3 : 4),
        decoration: BoxDecoration(
          color: t.notice,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: t.noticeRim),
        ),
        child: IntrinsicHeight(
          child: Row(
            mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < segments.length; i++) ...[
                if (i > 0) SizedBox(width: compact ? 2 : 4),
                Flexible(
                  fit: compact ? FlexFit.loose : FlexFit.tight,
                  child: _SegmentButton(
                    label: segments[i].label,
                    on: segments[i].value == selected,
                    reduce: reduce,
                    compact: compact,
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
    required this.reduce,
    required this.onTap,
    this.compact = false,
  });

  final String label;
  final bool on;
  final bool reduce;
  final bool compact;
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
          constraints: BoxConstraints(minHeight: compact ? 38 : 44, minWidth: compact ? 44 : 0),
          padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 6, vertical: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? t.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(compact ? 19 : 22),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: WoundText.subhead.copyWith(
              fontSize: 14,
              height: 1.2,
              color: on ? t.onPrimary : t.mutedLabel,
              fontWeight: FontWeight.w600,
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
                    color: options[i].value == selected ? t.primary : t.notice,
                    border: Border.all(color: options[i].value == selected ? t.primary : t.noticeRim),
                    borderRadius: BorderRadius.circular(WoundRadii.pill),
                  ),
                  child: Text(
                    options[i].label,
                    style: WoundText.subhead.copyWith(
                      fontSize: 14,
                      color: options[i].value == selected ? t.onPrimary : t.label,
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
