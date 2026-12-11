import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melanin_wound_cdss/core/ui/ui.dart';

Widget _host(Widget child, {ThemeData? theme}) => MaterialApp(
  theme: theme ?? woundTheme(),
  home: Scaffold(body: child),
);

void main() {
  group('ChangeChip', () {
    testWidgets('smaller wound: green down arrow with the percentage', (tester) async {
      await tester.pumpWidget(_host(const ChangeChip(area: 870, previousArea: 1000, previousDate: '12 May')));
      expect(find.text('↓ 13%'), findsOneWidget);
      expect(find.bySemanticsLabel('Smaller by 13 percent since 12 May'), findsOneWidget);
    });

    testWidgets('larger wound: up arrow', (tester) async {
      await tester.pumpWidget(_host(const ChangeChip(area: 1050, previousArea: 1000)));
      expect(find.text('↑ 5%'), findsOneWidget);
    });

    testWidgets('first visit says First', (tester) async {
      await tester.pumpWidget(_host(const ChangeChip(area: 900)));
      expect(find.text('First'), findsOneWidget);
      expect(find.bySemanticsLabel('First measurement'), findsOneWidget);
    });
  });

  testWidgets('tissue mix bar has a text equivalent for screen readers', (tester) async {
    await tester.pumpWidget(
      _host(
        const TissueMixBar(
          shares: [
            TissueShare(label: 'Red tissue', percent: 62, color: WoundTokens.granulation),
            TissueShare(label: 'Yellow tissue', percent: 28, color: WoundTokens.slough),
            TissueShare(label: 'Black tissue', percent: 10, color: WoundTokens.necrotic),
          ],
        ),
      ),
    );
    expect(
      find.bySemanticsLabel('Tissue mix: red tissue 62 percent, yellow tissue 28 percent, black tissue 10 percent'),
      findsOneWidget,
    );
  });

  group('facility ID', () {
    test('digits only, at least 3, unique', () {
      expect(validateFacilityId('', const []), isNotNull);
      expect(validateFacilityId('12', const []), 'Facility IDs have at least 3 digits.');
      expect(validateFacilityId('12a', const []), 'Use digits only.');
      expect(validateFacilityId('0250', const ['0250']), contains('already exists'));
      expect(validateFacilityId('0250', const ['0251']), isNull);
    });
  });

  testWidgets('patient picker shows 25 rows, then "Showing 25 of N"', (tester) async {
    final patients = [
      for (var i = 0; i < 40; i++) PickerPatient(id: (100 + i).toString(), ward: 'Ward ${i % 3 + 1}', site: 'Left heel'),
    ];
    await tester.pumpWidget(
      _host(PatientPicker(patients: patients, onSelect: (_) {}, onAddNew: (_) {})),
    );
    await tester.scrollUntilVisible(find.textContaining('Showing 25 of 40'), 400);
    expect(find.textContaining('Showing 25 of 40'), findsOneWidget);
  });

  testWidgets('patient picker offers to add a typed ID that matches nobody', (tester) async {
    String? added;
    await tester.pumpWidget(
      _host(
        PatientPicker(
          patients: const [PickerPatient(id: '0250', ward: 'Ward 3', site: 'Left heel')],
          onSelect: (_) {},
          onAddNew: (id) => added = id,
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '0999');
    await tester.pump();
    expect(find.text('Add patient 0999'), findsWidgets);
    await tester.tap(find.text('Add patient 0999').first);
    expect(added, '0999');
  });

  testWidgets('segmented control reports the chosen value', (tester) async {
    var value = 'nr';
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (context, setState) => SegmentedControl<String>(
            semanticLabel: 'Pedal pulses present',
            segments: const [Segment('yes', 'Yes'), Segment('no', 'No'), Segment('nr', 'Not recorded')],
            selected: value,
            onChanged: (v) => setState(() => value = v),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Yes'));
    await tester.pump();
    expect(value, 'yes');
  });

  testWidgets('sync pill announces its status', (tester) async {
    await tester.pumpWidget(_host(SyncPill(status: SyncStatus.savedOnPhone, onPressed: () {})));
    expect(find.text('On this phone'), findsOneWidget);
    expect(find.bySemanticsLabel('Sync status: Saved on this phone. Open sync.'), findsOneWidget);
  });

  testWidgets('components build in every theme and at 200 % text', (tester) async {
    for (final theme in [woundTheme(), woundDarkTheme(), woundHighContrastTheme(), woundHighContrastDarkTheme()]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: MediaQuery(
            data: const MediaQueryData(size: Size(390, 844), textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const BandHeader(title: 'Good morning', eyebrow: 'Monday 1 December', subtitle: 'Ward 3'),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: TileCard(
                          icon: WoundIcons.wave,
                          category: TileCategory.assessments,
                          value: '4',
                          label: 'Today',
                          onPressed: () {},
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  const StateCard.error(title: 'Couldn’t load recent assessments'),
                  const SizedBox(height: 22),
                  const LoadingRows(semanticLabel: 'Loading recent assessments'),
                  const SizedBox(height: 22),
                  WoundButton(label: 'Start assessment', onPressed: () {}, block: true),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    }
  });
}
