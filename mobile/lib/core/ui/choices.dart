import 'package:flutter/material.dart';

import '../theme.dart';
import 'pressable.dart';

/// One answer in a [ChoiceGrid]: its value, its name in the form language ([en] in English) and, when there is one, a
/// second line under it (the English term when the form is in Sinhala or Tamil).
@immutable
class Choice<T> {
  const Choice(this.value, this.en, [this.second]);
  final T value;
  final String en;
  final String? second;
}

/// The clinical choice grid (§6): equal answers in rows of three, each 56 tall, the name (13.5 Bold) with the second
/// line under it (11) when there is one. With [selected] null no answer is highlighted (a question not answered yet). The selected answer is ink with white text; the others are light glass with a border.
/// "Not recorded" is passed in like any other answer and looks exactly like the others (rule 1).
class ChoiceGrid<T> extends StatelessWidget {
  const ChoiceGrid({
    super.key,
    required this.choices,
    required this.selected,
    required this.onChanged,
    this.columns = 3,
    this.semanticLabel,
    this.choiceKey,
  });

  final List<Choice<T>> choices;
  final T? selected;
  final ValueChanged<T> onChanged;

  /// At most this many in a row; fewer answers share the row equally.
  final int columns;

  /// Names the question for screen readers.
  final String? semanticLabel;

  /// A key for each answer, so tests can find it.
  final Key Function(T value)? choiceKey;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: semanticLabel,
    explicitChildNodes: true,
    // Rows of [columns] equal answers; every answer in a row is as tall as the tallest, so large text keeps a tidy grid.
    child: LayoutBuilder(
      builder: (context, constraints) {
        final perRow = choices.length < columns ? choices.length : columns;
        // Measured here, outside the rows, so each button's text knows its width without measuring itself.
        final cell = (constraints.maxWidth - 8 * (perRow - 1)) / perRow;
        final rows = [for (var i = 0; i < choices.length; i += perRow) choices.skip(i).take(perRow).toList()];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (r, row) in rows.indexed) ...[
              if (r > 0) const SizedBox(height: 8),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < perRow; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: i < row.length
                            ? ChoiceButton(
                                key: choiceKey?.call(row[i].value),
                                width: cell,
                                en: row[i].en,
                                second: row[i].second,
                                selected: row[i].value == selected,
                                onPressed: () => onChanged(row[i].value),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    ),
  );
}

/// One answer button, for grids and for pairs such as New wound / Follow-up.
class ChoiceButton extends StatelessWidget {
  const ChoiceButton({
    super.key,
    required this.en,
    this.second,
    required this.selected,
    required this.onPressed,
    this.width,
  });

  final String en;

  /// The line under [en]; none when null.
  final String? second;
  final bool selected;
  final VoidCallback onPressed;

  /// The button's width when the caller knows it (inside a grid row); otherwise the text measures its own.
  final double? width;

  // The width inside the 4 px padding and the 1 px border.
  double? get _textWidth => width == null ? null : width! - 2 * 4 - 2;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fg = selected ? t.onPrimary : t.label;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: Pressable(
        onPressed: onPressed,
        selected: selected,
        semanticLabel: second == null ? en : '$en, $second',
        excludeChildSemantics: true,
        borderRadius: BorderRadius.circular(WoundRadii.field),
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : WoundMotion.short,
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? t.primary : t.cell.withValues(alpha: t.card.a == 1 ? 1 : 0.7),
            borderRadius: BorderRadius.circular(WoundRadii.field),
            border: Border.all(color: selected ? t.primary : t.outline),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Whole words only: a long word shrinks to fit rather than breaking ("recorde / d").
              WholeWordsText(
                en,
                maxWidth: _textWidth,
                style: WoundText.fieldLabel.copyWith(fontWeight: FontWeight.w700, height: 1.25, color: fg),
              ),
              if (second != null)
                WholeWordsText(
                  second!,
                  maxWidth: _textWidth,
                  style: WoundText.caption.copyWith(
                    fontSize: 11,
                    height: 1.3,
                    color: selected ? t.onPrimary : t.secondaryLabel,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Centred text that wraps only between words: when one word is wider than the box (long Tamil words in a third of
/// the row), the font shrinks until that word fits, instead of the word being split across lines.
class WholeWordsText extends StatelessWidget {
  const WholeWordsText(this.text, {super.key, required this.style, this.maxWidth});

  final String text;
  final TextStyle style;

  /// The width to fit, when known; otherwise it is measured (which cannot be done inside an [IntrinsicHeight]).
  final double? maxWidth;

  Widget _fit(BuildContext context, double? width) {
    final scaler = MediaQuery.textScalerOf(context);
    var widest = 0.0;
    for (final word in text.split(RegExp(r'\s+'))) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    if (width == null || widest <= width) return Text(text, textAlign: TextAlign.center, style: style);
    // Android scales large text non-linearly, so shrink the size as rendered and draw it unscaled; scaling a smaller
    // base size would not shrink the word in proportion.
    final shown = scaler.scale(style.fontSize!) * width / widest * 0.98;
    return Text(
      text,
      textAlign: TextAlign.center,
      textScaler: TextScaler.noScaling,
      style: style.copyWith(fontSize: shown),
    );
  }

  @override
  Widget build(BuildContext context) => maxWidth != null
      ? _fit(context, maxWidth)
      : LayoutBuilder(
          builder: (context, constraints) => _fit(context, constraints.hasBoundedWidth ? constraints.maxWidth : null),
        );
}
