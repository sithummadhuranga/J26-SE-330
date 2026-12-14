import 'package:flutter_test/flutter_test.dart';
import 'package:melanin_wound_cdss/features/assessment/guidance_status.dart';
import 'package:melanin_wound_cdss/features/sync/data/tables.dart';
import 'package:melanin_wound_cdss/features/sync/engine/sync_engine.dart';

void main() {
  SyncReport report(SyncOutcome o, {String? detail}) => SyncReport(o, detail: detail);

  group('what the summary says while the guidance has not arrived', () {
    test('a refused or replaced assessment has nothing to wait for', () {
      expect(guidanceExpected(QueueStatus.rejected), isFalse);
      expect(guidanceExpected(QueueStatus.superseded), isFalse);
      for (final s in [QueueStatus.pending, QueueStatus.inFlight, QueueStatus.accepted, QueueStatus.adviceDeferred, QueueStatus.complete]) {
        expect(guidanceExpected(s), isTrue, reason: '$s');
      }
    });

    test('a rejected assessment says so and keeps the server\'s detail', () {
      final (wait, note) = describeGuidanceWait(QueueStatus.rejected, report(SyncOutcome.success, detail: 'schema: areaMm2 must be >= 0'));
      expect(wait, GuidanceWait.none);
      expect(note, contains('did not accept'));
      expect(note, contains('areaMm2 must be >= 0'));
    });

    test('advice the server deferred is named as the guideline service not answering', () {
      final (wait, note) = describeGuidanceWait(QueueStatus.adviceDeferred, report(SyncOutcome.success));
      expect(wait, GuidanceWait.attention);
      expect(note, contains('guideline service could not answer yet'));
      expect(note, contains('tries again by itself'));
    });

    test('offline and busy say offline, that it is saved, and the reason the sync gave', () {
      for (final o in [SyncOutcome.offline, SyncOutcome.serverBusy, SyncOutcome.backingOff]) {
        for (final s in [QueueStatus.pending, QueueStatus.accepted]) {
          final (wait, note) = describeGuidanceWait(s, report(o, detail: 'connection reset'));
          expect(wait, GuidanceWait.offline, reason: '$o $s');
          expect(note, contains('Offline'), reason: '$o $s');
          expect(note, contains('saved on this phone'), reason: '$o $s');
          expect(note, contains('connection reset'), reason: '$o $s');
        }
      }
      expect(describeGuidanceWait(QueueStatus.pending, report(SyncOutcome.offline)).$2, isNot(contains('(')));
    });

    test('a signed-out phone is told to sign in again', () {
      final (wait, note) = describeGuidanceWait(QueueStatus.pending, report(SyncOutcome.needsSignIn));
      expect(wait, GuidanceWait.attention);
      expect(note, contains('Sign in again'));
    });

    test('before and during the first sync it is preparing', () {
      expect(describeGuidanceWait(QueueStatus.pending, null), (GuidanceWait.preparing, 'Sending the assessment for guidance…'));
      final (wait, note) = describeGuidanceWait(QueueStatus.accepted, report(SyncOutcome.success));
      expect(wait, GuidanceWait.preparing);
      expect(note, contains('Preparing guidance'));
    });

    test('a long wait names the last sync result and its detail instead of looking stuck', () {
      final (wait, note) = describeGuidanceWait(QueueStatus.accepted, report(SyncOutcome.success, detail: 'no change'), slow: true);
      expect(wait, GuidanceWait.preparing);
      expect(note, contains('Still preparing'));
      expect(note, contains('success'));
      expect(note, contains('no change'));
    });
  });
}
