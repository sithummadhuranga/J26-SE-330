import '../sync/data/tables.dart';
import '../sync/engine/sync_engine.dart';

/// Where the guidance for a saved assessment is, while it has not arrived. The analysis no longer waits for it: the summary
/// shows this under the guidance button and keeps syncing until the guidance is there.
enum GuidanceWait { preparing, offline, attention, none }

/// True while it is still worth syncing to bring the guidance: the server has not refused the assessment and no newer
/// revision has taken its place.
bool guidanceExpected(QueueStatus status) => status != QueueStatus.rejected && status != QueueStatus.superseded;

/// What to say for the queue [status] and the [last] sync (null before the first one). [slow] is set once it has been
/// waiting a while, so a long wait names the last sync result instead of looking stuck.
(GuidanceWait, String) describeGuidanceWait(QueueStatus status, SyncReport? last, {bool slow = false}) {
  String withDetail(String text) => last?.detail == null || last!.detail!.isEmpty ? text : '$text (${last.detail})';
  switch (status) {
    case QueueStatus.rejected:
      return (GuidanceWait.none, withDetail('The server did not accept this assessment, so there is no guidance.'));
    case QueueStatus.superseded:
      return (GuidanceWait.none, 'A newer revision of this assessment received the guidance.');
    case QueueStatus.adviceDeferred:
      return (GuidanceWait.attention, 'The guideline service could not answer yet. It tries again by itself; the assessment is saved and synced.');
    default:
  }
  switch (last?.outcome) {
    case SyncOutcome.offline || SyncOutcome.serverBusy || SyncOutcome.backingOff:
      return (GuidanceWait.offline, withDetail('Offline or the server is busy. The assessment is saved on this phone; guidance comes once it syncs.'));
    case SyncOutcome.needsSignIn:
      return (GuidanceWait.attention, 'Sign in again to sync. The assessment is saved on this phone.');
    default:
  }
  if (status == QueueStatus.pending || status == QueueStatus.inFlight) {
    return (GuidanceWait.preparing, 'Sending the assessment for guidance…');
  }
  if (slow && last != null) {
    return (GuidanceWait.preparing, withDetail('Still preparing guidance (last sync: ${last.outcome.name}). It appears here when ready.'));
  }
  return (GuidanceWait.preparing, 'Preparing guidance. You can leave this screen; it appears here when ready.');
}
