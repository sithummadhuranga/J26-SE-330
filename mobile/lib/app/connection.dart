import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../features/sync/engine/sync_engine.dart';
import '../features/sync/engine/sync_scheduler.dart';

enum Connection { connected, syncing, offline, signInNeeded, unknown }

/// What the last sync run tells us about the connection to the server. Being on a network isn't enough;
/// the server has to actually answer (§6.2).
Connection connectionOf(SyncStatus s) {
  if (s.running) return Connection.syncing;
  return switch (s.last?.outcome) {
    null => Connection.unknown,
    SyncOutcome.success || SyncOutcome.alreadyRunning => Connection.connected,
    SyncOutcome.offline || SyncOutcome.serverBusy || SyncOutcome.backingOff => Connection.offline,
    SyncOutcome.needsSignIn => Connection.signInNeeded,
  };
}

String connectionLabel(Connection c) => switch (c) {
  Connection.connected => 'Connected',
  Connection.syncing => 'Syncing',
  Connection.offline => 'Offline',
  Connection.signInNeeded => 'Sign in to sync',
  Connection.unknown => 'Not synced yet',
};

/// The line under "Data synchronization", such as "Up to date" or "Waiting to sync".
String syncSummary(SyncStatus s) => switch (connectionOf(s)) {
  Connection.connected => 'Up to date',
  Connection.syncing => 'Syncing…',
  Connection.offline => 'Waiting to sync',
  Connection.signInNeeded => 'Sign in again to sync',
  Connection.unknown => 'Not synced yet',
};

/// The connection pill in the Home header (blue glass): white, 40 tall, an icon and the word in the state's colour,
/// a spinner while syncing. Colour is never the only signal (rule 15). A tap syncs now, or opens sign-in.
class ConnectionPill extends StatelessWidget {
  const ConnectionPill({super.key, required this.connection, this.onTap});

  final Connection connection;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (icon, fg) = switch (connection) {
      Connection.connected => (Icons.wifi_rounded, t.success),
      Connection.syncing => (Icons.sync_rounded, t.tint),
      Connection.offline => (Icons.wifi_off_rounded, t.warning),
      Connection.signInNeeded => (Icons.lock_outline_rounded, t.destructive),
      Connection.unknown => (Icons.cloud_queue_rounded, t.secondaryLabel),
    };
    final label = connectionLabel(connection);
    return Semantics(
      button: true,
      label: 'Sync status: $label. ${connection == Connection.signInNeeded ? 'Sign in' : 'Sync now'}',
      excludeSemantics: true,
      child: Material(
        color: t.cell,
        shape: StadiumBorder(side: BorderSide(color: t.outline)),
        child: InkWell(
          key: const Key('connectionPill'),
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (connection == Connection.syncing && !MediaQuery.disableAnimationsOf(context))
                  SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
                else
                  Icon(icon, size: 16, color: fg),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: WoundText.subhead.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: fg),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
