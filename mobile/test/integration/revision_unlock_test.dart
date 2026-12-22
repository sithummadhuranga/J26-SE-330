@Tags(['integration'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:melanin_wound_cdss/features/sync/api/sync_api.dart';
import 'package:melanin_wound_cdss/features/sync/auth/auth_session.dart';
import 'package:melanin_wound_cdss/features/sync/data/app_database.dart';
import 'package:melanin_wound_cdss/features/sync/data/queue_repository.dart';
import 'package:melanin_wound_cdss/features/sync/data/tables.dart';
import 'package:melanin_wound_cdss/features/sync/engine/sync_engine.dart';
import 'package:melanin_wound_cdss/features/sync/ui/sample_assessment.dart' show offsetTimestamp;
import 'package:uuid/uuid.dart';

import '../sync/support/password_grant_sign_in.dart';

/// The "add missing details" path against the real backend and the real recommendation service: revision 1 is sent with
/// pedal pulses not recorded and gets its guidance; later, revision 2 of the same assessment (same wound, photo, area and
/// capture time) records the pulses and gets new guidance in which they no longer withhold anything. Revision 1's
/// guidance stays on the phone. Runs only when SYNC_BACKEND_URL is set (flutter test --tags integration); it makes two
/// real guidance calls.
void main() {
  final url = Platform.environment['SYNC_BACKEND_URL'];

  test(
    'revision 2 with a missing field recorded gets new guidance; revision 1 keeps its own',
    () async {
      final dir = Directory.systemTemp.createTempSync('cdss-rev');
      final secrets = MemorySecretStore();
      final db = AppDatabase.encrypted(File('${dir.path}/it.db'), await DatabaseKeyStore.getOrCreate(secrets));
      final queue = QueueRepository(db);
      final api = HttpSyncApi(Uri.parse(url!));
      final auth = AuthSession(
        api,
        secrets,
        browser: PasswordGrantSignIn(Uri.parse(url), 'n.silva', 'Demo-Pass-2026!'),
      );
      final engine = SyncEngine(queue: queue, api: api, auth: auth);
      final deviceId = await queue.deviceId();
      await auth.signIn(deviceId: deviceId);

      final assessmentId = const Uuid().v7();
      final first = {
        'schemaVersion': '1.1',
        'eventId': const Uuid().v7(),
        'assessmentId': assessmentId,
        'revision': 1,
        'woundId': const Uuid().v7(),
        'patientRef': 'p-7f3a9c',
        'deviceId': deviceId,
        'facilityId': 'fac-001',
        'capturedAt': offsetTimestamp(DateTime.now().subtract(const Duration(minutes: 10))),
        'analytics': {
          'areaMm2': 412.6,
          'colourRegions': [
            {'cluster': 1, 'percent': 61.2},
          ],
          'fitzpatrickClass': 'V',
          'pipeline': {'calibration': '2.1.0', 'segmentation': 'yolo11n-seg-0.4'},
        },
        'clinicalAssessment': {
          'pedalPulses': 'not_recorded',
          'protectiveSensation': 'absent',
          'ulcerLocation': 'plantar_first_metatarsal_head',
          'probeToBone': 'absent',
          'infectionGrade': 'uninfected',
          'toeDeformity': 'none',
          'previousPlantarUlcer': 'no',
        },
      };

      Future<void> waitFor(int revision) async {
        for (var i = 0; i < 45; i++) {
          await engine.sync(force: true);
          final row = (await queue.all()).where((r) => r.assessmentId == assessmentId && r.revision == revision).single;
          if (row.status == QueueStatus.complete) return;
          await Future<void>.delayed(const Duration(seconds: 2));
        }
        fail('revision $revision got no guidance in time');
      }

      Map<String, dynamic> advice(int revision) => jsonDecode(_payload[revision]!) as Map<String, dynamic>;
      List<String> withheldFields(Map<String, dynamic> a) => [
        for (final w in (a['withheld'] as List)) (w as Map)['missingField'] as String,
      ];

      await queue.enqueue(first);
      await waitFor(1);
      _payload[1] = (await queue.recommendationFor(assessmentId, 1))!.payloadJson;
      expect(withheldFields(advice(1)), contains('pedalPulses'), reason: 'revision 1 did not record the pulses');

      // Revision 2: only the missing field changes; same wound, photo, area and capture time; a new event id.
      final second = jsonDecode(jsonEncode(first)) as Map<String, dynamic>;
      second['eventId'] = const Uuid().v7();
      second['revision'] = 2;
      (second['clinicalAssessment'] as Map<String, dynamic>)['pedalPulses'] = 'present';
      await queue.enqueue(second);
      await waitFor(2);
      _payload[2] = (await queue.recommendationFor(assessmentId, 2))!.payloadJson;

      expect(
        withheldFields(advice(2)),
        isNot(contains('pedalPulses')),
        reason: 'the recorded pulses unlock their guidance',
      );
      expect(advice(2)['revision'], 2);
      expect(advice(1)['revision'], 1);
      expect((await queue.recommendationFor(assessmentId, 1))?.payloadJson, _payload[1], reason: 'revision 1 kept');
      final rows = {for (final r in await queue.all()) r.revision: r.status};
      // ignore: avoid_print
      print(
        'statuses: $rows\nrev1 withheld: ${withheldFields(advice(1))}\nrev2 withheld: ${withheldFields(advice(2))}\n'
        'rev1 mode: ${advice(1)['mode']}, rev2 mode: ${advice(2)['mode']}\nassessmentId: $assessmentId',
      );

      await auth.signOut();
      await db.close();
      dir.deleteSync(recursive: true);
    },
    skip: url == null ? 'set SYNC_BACKEND_URL (e.g. http://localhost:8080) with the Docker stack running' : false,
    timeout: const Timeout(Duration(minutes: 4)),
  );
}

final _payload = <int, String>{};
