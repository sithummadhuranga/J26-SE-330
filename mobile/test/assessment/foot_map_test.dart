import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melanin_wound_cdss/features/assessment/assessment_draft.dart';
import 'package:melanin_wound_cdss/features/assessment/clinical_labels.dart';
import 'package:melanin_wound_cdss/features/assessment/foot_map.dart';
import 'package:melanin_wound_cdss/features/assessment/foot_site_screen.dart';
import 'package:melanin_wound_cdss/features/sync/domain/wound_event_validator.dart';

/// The foot map, the site screen and the 1.1 event the form saves (DRAFT, Member 3).
void main() {
  group('foot map', () {
    test('every site of the gate has exactly one region and a name', () {
      expect(FootMap.regions.map((r) => r.code).toSet(), ClinicalLabels.sites.keys.toSet());
      expect(FootMap.regions.length, ClinicalLabels.sites.length);
    });

    for (final code in ClinicalLabels.sites.keys) {
      test('a tap inside $code means $code', () {
        final region = FootMap.region(code);
        expect(FootMap.hitTest(region.view, FootMap.tapPointOf(code)), code);
      });
    }

    test('a tap outside the foot means nothing', () {
      expect(FootMap.hitTest(FootView.sole, const Offset(5, 465)), isNull);
    });

    test('the sole regions stop at the edge of the foot', () {
      // Inside the heel's and the midfoot's boxes as drawn, but past the outline (the arch curves in here).
      expect(FootMap.outline.contains(const Offset(225, 414)), isFalse);
      expect(FootMap.hitTest(FootView.sole, const Offset(225, 414)), isNull);
      expect(FootMap.outline.contains(const Offset(100, 314)), isFalse);
      expect(FootMap.hitTest(FootView.sole, const Offset(100, 314)), isNull);
    });

    test('the top regions stop at the edge of the foot', () {
      // Inside the inner and outer side boxes as drawn, but past the top outline.
      expect(FootMap.topOutline.contains(const Offset(60, 314)), isFalse);
      expect(FootMap.hitTest(FootView.top, const Offset(60, 314)), isNull);
      expect(FootMap.topOutline.contains(const Offset(280, 314)), isFalse);
      expect(FootMap.hitTest(FootView.top, const Offset(280, 314)), isNull);
    });

    test('every tap point is on the drawing of its view, and the drawing fits the canvas', () {
      for (final code in ClinicalLabels.sites.keys) {
        final view = FootMap.region(code).view;
        final at = FootMap.tapPointOf(code);
        expect(
          FootMap.outlineOf(view).contains(at) || FootMap.toesOf(view).contains(at),
          isTrue,
          reason: '$code at $at',
        );
      }
      for (final view in FootView.values) {
        final bounds = FootMap.outlineOf(view).getBounds().expandToInclude(FootMap.toesOf(view).getBounds());
        expect((Offset.zero & FootMap.size).contains(bounds.topLeft), isTrue, reason: '$view top-left');
        expect(bounds.bottom, lessThanOrEqualTo(FootMap.size.height), reason: '$view bottom');
      }
    });

    test('a toe on the top view is not a region itself; only its tip and the gaps are', () {
      // The middle of the big toe, below its nail.
      expect(FootMap.topToes.contains(const Offset(100, 100)), isTrue);
      expect(FootMap.hitTest(FootView.top, const Offset(100, 100)), isNull);
    });

    test('the site words are the ones the event schema allows', () {
      for (final code in ClinicalLabels.sites.keys) {
        expect(WoundEventValidator.clinicalWords['ulcerLocation'], contains(code));
      }
    });
  });

  group('site screen', () {
    Future<String?> open(WidgetTester tester, {String? initial}) async {
      String? result = 'unset';
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await FootSiteScreen.pick(context, initial: initial),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return result;
    }

    Future<void> tapRegion(WidgetTester tester, String code) async {
      final canvas = find.byKey(const Key('footCanvas'));
      final box = tester.getRect(canvas);
      final scale = box.width / FootMap.size.width;
      await tester.tapAt(box.topLeft + FootMap.tapPointOf(code) * scale);
      await tester.pumpAndSettle();
    }

    testWidgets('Done waits for a site; a tap names it (Sinhala with the English under it); Done returns its code', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.6;
      addTearDown(tester.view.reset);
      String? picked;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => picked = await FootSiteScreen.pick(context, language: FormLanguage.sinhala),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.byKey(const Key('siteDone')), 200);
      expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('siteDone'))).onPressed, isNull);
      await tester.scrollUntilVisible(find.byKey(const Key('footCanvas')), -200);
      await tapRegion(tester, 'plantar_hindfoot');
      expect(find.descendant(of: find.byKey(const Key('chosenSite')), matching: find.text('Heel')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('chosenSite')), matching: find.text('විලුඹ')), findsOneWidget);

      await tester.scrollUntilVisible(find.byKey(const Key('siteDone')), 200);
      await tester.tap(find.byKey(const Key('siteDone')));
      await tester.pumpAndSettle();
      expect(picked, 'plantar_hindfoot');
    });

    testWidgets('the top view selects a toe tip', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.6;
      addTearDown(tester.view.reset);
      await open(tester);
      await tester.tap(find.text('Top, sides, toe tips'));
      await tester.pumpAndSettle();
      await tapRegion(tester, 'apex_hallux');
      expect(
        find.descendant(of: find.byKey(const Key('chosenSite')), matching: find.text('Tip of the big toe')),
        findsOneWidget,
      );
      // English is the default and shows English only.
      expect(find.text(ClinicalLabels.site('apex_hallux').si), findsNothing);
      expect(find.text(ClinicalLabels.site('apex_hallux').ta), findsNothing);
    });

    testWidgets('Not recorded returns not_recorded, never a site', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.6;
      addTearDown(tester.view.reset);
      String? picked;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => picked = await FootSiteScreen.pick(context, initial: 'plantar_hallux'),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const Key('siteNotRecorded')), 200);
      await tester.tap(find.byKey(const Key('siteNotRecorded')));
      await tester.pumpAndSettle();
      expect(picked, ClinicalLabels.notRecorded);
    });
  });

  group('1.1 event', () {
    Map<String, dynamic> event(AssessmentDraft d) {
      d.analytics = {
        'areaMm2': 412.6,
        'colourRegions': [
          {'cluster': 1, 'percent': 61.2},
        ],
        'fitzpatrickClass': 'V',
        'pipeline': {'calibration': '2.1.0', 'segmentation': 'seg'},
      };
      return d.toEvent(deviceId: 'dev-a41c', facilityId: 'fac-001', patientRef: 'p-7f3a9c');
    }

    test('a new draft saves all seven keys as not recorded and is valid', () {
      final e = event(AssessmentDraft());
      expect(e['schemaVersion'], '1.1');
      expect((e['clinicalAssessment'] as Map).values.toSet(), {'not_recorded'});
      expect((e['clinicalAssessment'] as Map).length, 7);
      expect(WoundEventValidator.validate(e), isEmpty);
    });

    test('the answers are saved as given', () {
      final d = AssessmentDraft()
        ..ulcerLocation = 'plantar_hallux'
        ..probeToBone = 'absent'
        ..infectionGrade = 'mild'
        ..toeDeformity = 'none'
        ..previousPlantarUlcer = 'no';
      final clinical = event(d)['clinicalAssessment'] as Map;
      expect(
        [
          clinical['ulcerLocation'],
          clinical['probeToBone'],
          clinical['infectionGrade'],
          clinical['toeDeformity'],
          clinical['previousPlantarUlcer'],
        ],
        ['plantar_hallux', 'absent', 'mild', 'none', 'no'],
      );
      expect(WoundEventValidator.validate(event(d)), isEmpty);
    });

    test('a follow-up keeps the earlier wound id; a new wound gets its own', () {
      final first = AssessmentDraft();
      final followUp = AssessmentDraft()..followUpWoundId = first.woundId;
      expect(event(followUp)['woundId'], first.woundId);
      expect(AssessmentDraft().woundId, isNot(first.woundId));
    });

    test('a 1.1 event missing a key, or with a site off the map, is refused', () {
      final e = event(AssessmentDraft());
      (e['clinicalAssessment'] as Map).remove('infectionGrade');
      expect(WoundEventValidator.validate(e).join(), contains('infectionGrade is required'));
      final f = event(AssessmentDraft());
      (f['clinicalAssessment'] as Map)['ulcerLocation'] = 'left_foot';
      expect(WoundEventValidator.validate(f).join(), contains('ulcerLocation'));
    });
  });
}
