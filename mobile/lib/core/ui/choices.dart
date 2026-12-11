import 'package:flutter/material.dart';

import '../theme.dart';
import 'pressable.dart';

/// One answer in a [ChoiceGrid]: its value, its English name and its name in the second language.
@immutable
class Choice<T> {
  const Choice(this.value, this.en, this.second);
  final T value;
  final String en;
  final String second;
}

/// The clinical choice grid (§6): equal answers in rows of three, each 56 tall, English (13.5 Bold) with the second
/// language under it (11). The selected answer is ink with white text; the others are light glass with a border.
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
    child: LayoutBuilder(
      builder: (context, constraints) {
        final perRow = choices.length < columns ? choices.length : columns;
        final width = (constraints.maxWidth - 8 * (perRow - 1)) / perRow;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in choices)
              SizedBox(
                width: width,
                child: ChoiceButton(
                  key: choiceKey?.call(c.value),
                  en: c.en,
                  second: c.second,
                  selected: c.value == selected,
                  onPressed: () => onChanged(c.value),
                ),
              ),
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
    required this.second,
    required this.selected,
    required this.onPressed,
  });

  final String en;
  final String second;
  final bool selected;
  final VoidCallback onPressed;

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
        semanticLabel: '$en, $second',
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
              Text(
                en,
                textAlign: TextAlign.center,
                style: WoundText.fieldLabel.copyWith(fontWeight: FontWeight.w700, height: 1.25, color: fg),
              ),
              WholeWordsText(
                second,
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
  const WholeWordsText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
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
      final fits = !constraints.hasBoundedWidth || widest <= constraints.maxWidth;
      final size = fits ? style.fontSize! : style.fontSize! * constraints.maxWidth / widest * 0.98;
      return Text(
        text,
        textAlign: TextAlign.center,
        style: style.copyWith(fontSize: size),
      );
    },
  );
}
