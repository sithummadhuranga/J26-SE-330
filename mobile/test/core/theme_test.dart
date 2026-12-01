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
