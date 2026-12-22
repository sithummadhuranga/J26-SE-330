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
      for (var i = 0; i < 40; i++)
        PickerPatient(id: (100 + i).toString(), ward: 'Ward ${i % 3 + 1}', site: 'Left heel'),
    ];
    await tester.pumpWidget(_host(PatientPicker(patients: patients, onSelect: (_) {}, onAddNew: (_) {})));
    // The picker has a horizontal chip row too: scroll the vertical list.
    final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;
    await tester.scrollUntilVisible(find.textContaining('Showing 25 of 40'), 400, scrollable: list);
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

  group('blue glass components', () {
    testWidgets('choice grid: Not recorded looks exactly like the other answers and reports the choice', (
      tester,
    ) async {
      var value = 'not_recorded';
      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (context, setState) => ChoiceGrid<String>(
              choices: const [
                Choice('present', 'Present', 'ඇත'),
                Choice('absent', 'Absent', 'නැත'),
                Choice('not_recorded', 'Not recorded', 'සටහන් කර නැත'),
              ],
              selected: value,
              onChanged: (v) => setState(() => value = v),
              choiceKey: (v) => Key('c-$v'),
            ),
          ),
        ),
      );
      BoxDecoration deco(String v) =>
          tester
                  .widget<AnimatedContainer>(
                    find.descendant(of: find.byKey(Key('c-$v')), matching: find.byType(AnimatedContainer)),
                  )
                  .decoration!
              as BoxDecoration;
      Size size(String v) => tester.getSize(find.byKey(Key('c-$v')));
      // Selected by default: ink. The others share one look and one size.
      expect(deco('not_recorded').color, WoundTokens.light.primary);
      expect(deco('present').color, deco('absent').color);
      expect(size('present'), size('not_recorded'));
      expect(size('present').height, greaterThanOrEqualTo(56));
      await tester.tap(find.byKey(const Key('c-present')));
      await tester.pump();
      expect(value, 'present');
      expect(deco('not_recorded').color, deco('absent').color, reason: 'unselected Not recorded is not dimmed');
      expect(find.text('සටහන් කර නැත'), findsOneWidget, reason: 'both languages are shown');
    });

    testWidgets('choice grid: with nothing selected no answer is highlighted, and a choice can be one line', (
      tester,
    ) async {
      String? value;
      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (context, setState) => ChoiceGrid<String>(
              choices: const [Choice('present', 'Present'), Choice('not_recorded', 'Not recorded')],
              selected: value,
              onChanged: (v) => setState(() => value = v),
              choiceKey: (v) => Key('c-$v'),
            ),
          ),
        ),
      );
      Color? fill(String v) =>
          (tester
                      .widget<AnimatedContainer>(
                        find.descendant(of: find.byKey(Key('c-$v')), matching: find.byType(AnimatedContainer)),
                      )
                      .decoration!
                  as BoxDecoration)
              .color;
      expect(fill('present'), isNot(WoundTokens.light.primary));
      expect(fill('not_recorded'), isNot(WoundTokens.light.primary), reason: 'not answered is not shown as chosen');
      expect(
        find.descendant(of: find.byKey(const Key('c-present')), matching: find.byType(WholeWordsText)),
        findsOneWidget,
        reason: 'no second line when there is none',
      );
      await tester.tap(find.byKey(const Key('c-not_recorded')));
      await tester.pump();
      expect(value, 'not_recorded');
      expect(fill('not_recorded'), WoundTokens.light.primary);
    });

    testWidgets('a status badge always has words, and an icon when given', (tester) async {
      await tester.pumpWidget(_host(const StatusBadge('Synced', tone: StatusTone.success, icon: WoundIcons.check)));
      expect(find.text('Synced'), findsOneWidget);
      expect(find.byIcon(WoundIcons.check), findsOneWidget);
      expect(tester.getSize(find.byType(StatusBadge)).height, greaterThanOrEqualTo(28));
    });

    testWidgets('the tab dock names every tab for screen readers but shows the label only on the active one', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          Align(
            alignment: Alignment.bottomCenter,
            child: FloatingTabDock(currentIndex: 1, onSelect: (_) {}, onPrimary: () {}),
          ),
        ),
      );
      expect(find.text('Patients'), findsOneWidget);
      expect(find.text('Home'), findsNothing);
      for (final label in ['Home', 'Patients', 'History', 'Profile', 'Start assessment']) {
        expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
      }
    });

    testWidgets('a destructive action in a confirmation sheet is red and waits for the tick', (tester) async {
      var ended = false;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showWoundActionSheet(
                context: context,
                title: 'Sign out everywhere?',
                message: 'This ends every session, including this one.',
                confirmLabel: 'I understand',
                actions: [SheetAction(label: 'Sign out everywhere', destructive: true, onPressed: () => ended = true)],
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('This ends every session, including this one.'), findsOneWidget);
      await tester.tap(find.text('Sign out everywhere'));
      await tester.pumpAndSettle();
      expect(ended, isFalse, reason: 'disabled until ticked');
      await tester.tap(find.text('I understand'));
      await tester.pump();
      await tester.tap(find.text('Sign out everywhere'));
      await tester.pumpAndSettle();
      expect(ended, isTrue);
    });

    for (final (scale, stacked) in [(1.0, false), (2.0, true)]) {
      testWidgets('a button pair sits side by side when the labels fit, and stacks at ${scale}x text', (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: woundTheme(),
            home: MediaQuery(
              data: MediaQueryData(size: const Size(390, 844), textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: ButtonPair(
                    labels: const ['Edit name', 'Change password'],
                    first: OutlinedButton(key: const Key('a'), onPressed: () {}, child: const Text('Edit name')),
                    second: OutlinedButton(key: const Key('b'), onPressed: () {}, child: const Text('Change password')),
                  ),
                ),
              ),
            ),
          ),
        );
        final a = tester.getRect(find.byKey(const Key('a'))), b = tester.getRect(find.byKey(const Key('b')));
        if (stacked) {
          expect(b.top, greaterThan(a.bottom), reason: 'one above the other');
          expect(a.width, b.width);
        } else {
          expect(a.top, b.top, reason: 'side by side');
          expect(a.height, b.height, reason: 'equal height');
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('progress steps say their status in words', (tester) async {
      await tester.pumpWidget(
        _host(
          const Column(
            children: [
              ProgressStep(label: 'Segmentation', status: StepStatus.done, statusText: 'Completed'),
              ProgressStep(
                label: 'Saved on this phone',
                status: StepStatus.attention,
                statusText: 'Needs attention — x',
                last: true,
              ),
            ],
          ),
        ),
      );
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Needs attention — x'), findsOneWidget);
    });
  });

  testWidgets('components build in every theme and at 200 % text', (tester) async {
    for (final theme in [woundTheme(), woundDarkTheme(), woundHighContrastTheme(), woundHighContrastDarkTheme()]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: MediaQuery(
            data: const MediaQueryData(size: Size(390, 844), textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: WoundBackdrop(
                child: ListView(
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
                    const SizedBox(height: 22),
                    const InlineNotice(text: 'Photos stay on this phone.'),
                    const SizedBox(height: 12),
                    const InlineNotice(text: 'Advice delayed.', tone: NoticeTone.attention),
                    const SizedBox(height: 12),
                    SurfaceCard(
                      child: Column(
                        children: const [
                          KvRow(
                            label: 'Segmentation',
                            value: StatusBadge('Completed', tone: StatusTone.success),
                          ),
                          KvDivider(),
                          KvRow(label: 'Ulcer site', value: Text('Big toe, sole side (hallux)')),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    ChoiceGrid<String>(
                      choices: const [
                        Choice('uninfected', 'Uninfected', 'தொற்று இல்லை'),
                        Choice('mild', 'Mild', 'லேசானது'),
                        Choice('moderate', 'Moderate', 'மிதமானது'),
                        Choice('severe', 'Severe', 'கடுமையானது'),
                        Choice('not_recorded', 'Not recorded', 'பதிவு செய்யப்படவில்லை'),
                      ],
                      selected: 'not_recorded',
                      onChanged: (_) {},
                    ),
                    const SizedBox(height: 12),
                    const RecordCard(
                      title: 'WA-7C21E9B0',
                      subtitle: '10 Dec 2026 · Bed 4',
                      value: '2.38 cm²',
                      valueCaption: 'area',
                    ),
                    const SizedBox(height: 12),
                    const ProgressStep(
                      label: 'Saved on this phone',
                      status: StepStatus.active,
                      statusText: 'Processing…',
                      last: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    }
  });
}
