import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:melanin_wound_cdss/features/assessment/add_details.dart';
import 'package:melanin_wound_cdss/features/sync/data/app_database.dart';
import 'package:melanin_wound_cdss/features/sync/data/tables.dart';

Map<String, dynamic> _event({int revision = 1, Map<String, String> clinical = const {}}) => {
  'schemaVersion': '1.1',
  'eventId': 'e-$revision',
  'assessmentId': 'a-1',
  'revision': revision,
  'woundId': 'w-1',
  'patientRef': 'p-7f3a9c',
  'deviceId': 'dev-1',
  'facilityId': 'fac-001',
  'capturedAt': '2026-12-22T09:00:00+05:30',
  'analytics': {
    'areaMm2': 412.6,
    'colourRegions': [
      {'cluster': 1, 'percent': 61.2},
    ],
    'fitzpatrickClass': 'V',
    'pipeline': {'calibration': '2.1.0', 'segmentation': 'yolo11n-seg-0.4'},
  },
  'clinicalAssessment': {
    'pedalPulses': 'present',
    'protectiveSensation': 'not_recorded',
    'ulcerLocation': 'plantar_hallux',
    'probeToBone': 'not_recorded',
    'infectionGrade': 'uninfected',
    'toeDeformity': 'none',
    'previousPlantarUlcer': 'no',
    ...clinical,
  },
};

QueuedEvent _row(Map<String, dynamic> event, QueueStatus status) => QueuedEvent(
  eventId: event['eventId'] as String,
  assessmentId: event['assessmentId'] as String,
  revision: event['revision'] as int,
  payloadJson: jsonEncode(event),
  sizeBytes: 1,
  status: status,
  attemptCount: 0,
  createdAt: DateTime.utc(2026, 12, 22),
);

void main() {
  // The visit: 09:00 +05:30 is 03:30 UTC; the window closes 24 hours later.
  final visit = DateTime.utc(2026, 12, 22, 3, 30);

  group('the next revision', () {
    test('adds only the answered missing fields; a new event id, revision + 1, everything else unchanged', () {
      final before = _event();
      final next = nextRevision(before, {'protectiveSensation': 'absent'}, eventId: 'e-2');
      expect(next['eventId'], 'e-2');
      expect(next['revision'], 2);
      expect((next['clinicalAssessment'] as Map)['protectiveSensation'], 'absent');
      expect((next['clinicalAssessment'] as Map)['probeToBone'], 'not_recorded', reason: 'left untouched');
      final expected = jsonDecode(jsonEncode(before)) as Map<String, dynamic>
        ..['eventId'] = 'e-2'
        ..['revision'] = 2;
      (expected['clinicalAssessment'] as Map)['protectiveSensation'] = 'absent';
      expect(next, expected, reason: 'wound, patient, analytics and capture time are the same');
      expect((before['clinicalAssessment'] as Map)['protectiveSensation'], 'not_recorded', reason: 'not modified');
    });

    test('never changes an answer recorded at the visit', () {
      expect(() => nextRevision(_event(), {'pedalPulses': 'absent'}), throwsArgumentError);
    });

    test('an answer of not recorded adds nothing', () {
      final next = nextRevision(_event(), {'probeToBone': 'not_recorded', 'protectiveSensation': 'present'});
      expect((next['clinicalAssessment'] as Map)['probeToBone'], 'not_recorded');
      expect((next['clinicalAssessment'] as Map)['protectiveSensation'], 'present');
    });
  });

  group('when details can be added', () {
    test('the latest revision, with its guidance, within 24 hours: the missing questions in form order', () {
      final check = AddDetailsCheck.of([_row(_event(), QueueStatus.complete)], 1, visit.add(const Duration(hours: 3)));
      expect(check.allowed, isTrue);
      expect(check.missing, ['protectiveSensation', 'probeToBone']);
      expect(check.deadline, visit.add(const Duration(hours: 24)));
    });

    test('exactly 24 hours after the visit is still allowed; a minute later is not', () {
      final rows = [_row(_event(), QueueStatus.complete)];
      expect(AddDetailsCheck.of(rows, 1, visit.add(const Duration(hours: 24))).allowed, isTrue);
      expect(
        AddDetailsCheck.of(rows, 1, visit.add(const Duration(hours: 24, minutes: 1))).block,
        AddDetailsBlock.tooLate,
      );
    });

    test('not on this phone, waiting, older guidance and nothing missing each say so', () {
      final now = visit.add(const Duration(hours: 1));
      expect(AddDetailsCheck.of([], 1, now).block, AddDetailsBlock.notOnThisPhone);
      expect(AddDetailsCheck.of([_row(_event(), QueueStatus.accepted)], 1, now).block, AddDetailsBlock.waiting);
      final both = [
        _row(_event(), QueueStatus.complete),
        _row(_event(revision: 2, clinical: {'protectiveSensation': 'absent'}), QueueStatus.pending),
      ];
      expect(AddDetailsCheck.of(both, 1, now).block, AddDetailsBlock.waiting, reason: 'revision 2 is on its way');
      final done = [both.first, _row(jsonDecode(both.last.payloadJson) as Map<String, dynamic>, QueueStatus.complete)];
      expect(AddDetailsCheck.of(done, 1, now).block, AddDetailsBlock.notLatest);
      expect(AddDetailsCheck.of(done, 2, now).allowed, isTrue, reason: 'probe-to-bone is still missing');
      final full = _event(clinical: {'protectiveSensation': 'absent', 'probeToBone': 'absent'});
      expect(AddDetailsCheck.of([_row(full, QueueStatus.complete)], 1, now).block, AddDetailsBlock.nothingMissing);
    });
  });
}
