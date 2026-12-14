import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melanin_wound_cdss/core/theme.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  final themes = {
    'light': WoundTokens.light,
    'dark': WoundTokens.dark,
    'light high contrast': WoundTokens.lightHighContrast,
    'dark high contrast': WoundTokens.darkHighContrast,
  };

  for (final MapEntry(key: name, value: t) in themes.entries) {
    group('$name tokens', () {
      test('measurements reach 7:1 on cells and the grouped background', () {
        expect(_contrast(t.label, t.cell), greaterThanOrEqualTo(7));
        expect(_contrast(t.label, t.groupedBackground), greaterThanOrEqualTo(7));
      });

      test('secondary text and status colours reach 4.5:1 on cells and the grouped background', () {
        for (final c in [t.secondaryLabel, t.tint, t.success, t.warning, t.info, t.destructive]) {
          expect(_contrast(c, t.cell), greaterThanOrEqualTo(4.5), reason: '$c on cell');
          expect(_contrast(c, t.groupedBackground), greaterThanOrEqualTo(4.5), reason: '$c on grouped');
        }
      });

      test('tertiary label (chevrons, decoration) reaches the 3:1 non-text minimum', () {
        expect(_contrast(t.tertiaryLabel, t.groupedBackground), greaterThanOrEqualTo(3));
      });

      test('text on the tint and on the band reaches 4.5:1', () {
        expect(_contrast(t.onTint, t.tint), greaterThanOrEqualTo(4.5));
        expect(_contrast(WoundTokens.onBand, t.band), greaterThanOrEqualTo(4.5));
      });
    });
  }

  group('blue glass', () {
    for (final MapEntry(key: name, value: t) in {
      'light': WoundTokens.light,
      'light high contrast': WoundTokens.lightHighContrast,
    }.entries) {
      // The page under a card at its brightest-blue point: the strongest colour spot on the ground.
      final grounds = [t.groupedBackground, for (final s in t.backdrop) Color.alphaBlend(s.color, t.groupedBackground)];

      test('$name: text on a glass card keeps its contrast over every colour spot', () {
        for (final g in grounds) {
          final card = Color.alphaBlend(t.card, g);
          expect(_contrast(t.label, card), greaterThanOrEqualTo(7), reason: 'label on card over $g');
          for (final c in [t.secondaryLabel, t.mutedLabel, t.tint, t.success, t.warning, t.destructive, t.error]) {
            expect(_contrast(c, card), greaterThanOrEqualTo(4.5), reason: '$c on card over $g');
          }
          final notice = Color.alphaBlend(t.notice, g);
          expect(_contrast(t.mutedLabel, notice), greaterThanOrEqualTo(4.5), reason: 'notice text over $g');
          final warning = Color.alphaBlend(t.warningNotice, g);
          expect(_contrast(t.warning, warning), greaterThanOrEqualTo(4.5), reason: 'warning notice over $g');
        }
      });

      test('$name: text written straight on the page keeps 4.5:1 over every colour spot (rule 16)', () {
        for (final g in grounds) {
          for (final c in [t.secondaryLabel, t.tint, t.mutedLabel]) {
            expect(_contrast(c, g), greaterThanOrEqualTo(4.5), reason: '$c on page $g');
          }
        }
      });

      test('$name: text on ink, tint, dusty blue, badges and the dock reaches 4.5:1', () {
        expect(_contrast(t.onPrimary, t.primary), greaterThanOrEqualTo(4.5));
        expect(_contrast(t.onTintFill, t.tintFill), greaterThanOrEqualTo(4.5));
        expect(_contrast(t.onBrand, t.brand), greaterThanOrEqualTo(4.5));
        expect(_contrast(t.neutral, t.neutralFill), greaterThanOrEqualTo(4.5));
        expect(_contrast(t.success, t.successFill), greaterThanOrEqualTo(4.5));
        expect(_contrast(t.warning, t.warningFill), greaterThanOrEqualTo(4.5));
        expect(_contrast(t.destructive, t.destructiveFill), greaterThanOrEqualTo(4.5));
        expect(_contrast(t.onDestructive, t.destructive), greaterThanOrEqualTo(4.5));
        // Unselected tab icons are not text: 3:1 against the dark glass over the page.
        expect(_contrast(t.onDock, Color.alphaBlend(t.dock, t.groupedBackground)), greaterThanOrEqualTo(3));
      });
    }

    test('increased contrast makes every glass surface opaque and drops the colour spots', () {
      final t = WoundTokens.lightHighContrast;
      for (final c in [t.card, t.notice, t.warningNotice, t.glass, t.glassStrong, t.bar, t.dock]) {
        expect(c.a, 1, reason: '$c');
      }
      expect(t.backdrop, isEmpty);
    });

    test('the main button is ink and links are clinical blue', () {
      expect(WoundTokens.light.primary, const Color(0xFF111827));
      expect(WoundTokens.light.tint, const Color(0xFF2F5E9E));
    });
  });

  test('white glyphs on category tiles and avatars reach 4.5:1', () {
    for (final c in WoundTokens.avatars) {
      expect(_contrast(Colors.white, c), greaterThanOrEqualTo(4.5), reason: '$c');
    }
  });

  test('wound images always sit on #767676', () {
    expect(WoundTokens.imageSurface, const Color(0xFF767676));
  });

  test('increased contrast removes the grid pattern and shows a cell border', () {
    expect(WoundTokens.light.showGridPattern, isTrue);
    expect(WoundTokens.lightHighContrast.showGridPattern, isFalse);
    expect(WoundTokens.darkHighContrast.showGridPattern, isFalse);
    expect(WoundTokens.lightHighContrast.cellBorder.a, greaterThan(0));
  });

  testWidgets('every theme exposes its tokens through the context', (tester) async {
    for (final theme in [woundTheme(), woundDarkTheme(), woundHighContrastTheme(), woundHighContrastDarkTheme()]) {
      late WoundTokens seen;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          // Switching themes animates by default; read the new theme, not one part-way through the change.
          themeAnimationDuration: Duration.zero,
          home: Builder(
            builder: (context) {
              seen = context.tokens;
              return const SizedBox();
            },
          ),
        ),
      );
      expect(seen, same(theme.extension<WoundTokens>()));
    }
  });
}
