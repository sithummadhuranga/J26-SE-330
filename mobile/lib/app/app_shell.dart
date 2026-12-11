import 'package:flutter/material.dart';

import '../core/ui/ui.dart' hide SyncStatus;
import '../features/assessment/new_assessment_screen.dart';
import '../features/history/history_screen.dart';
import '../features/home/home_screen.dart';
import '../features/patients/patients_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/sync/engine/sync_scheduler.dart';
import '../features/sync/ui/sign_in_screen.dart';
import 'app_services.dart';
import 'connection.dart';

/// The app once someone is signed in: the Home, Patients, History and Profile tabs on the floating tab bar, the
/// camera button that starts an assessment, and the offline or signed-out notice above every tab.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.services, required this.onSignedOut});

  final AppServices services;
  final VoidCallback onSignedOut;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tab = 0;

  /// The nurse closed the offline note. It stays closed until the phone is back online, then shows again the next time
  /// it goes offline. The signed-out note cannot be closed: nothing syncs until they sign in.
  bool _offlineDismissed = false;

  void _goTo(int tab) => setState(() => _tab = tab);

  void _newAssessment() => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => NewAssessmentScreen(services: widget.services)));

  @override
  Widget build(BuildContext context) {
    final s = widget.services;
    final pages = [
      HomeScreen(services: s, onViewAll: () => _goTo(2)),
      PatientsScreen(services: s),
      HistoryScreen(services: s),
      ProfileScreen(services: s, onSignedOut: widget.onSignedOut),
    ];
    // One page background behind the tabs and the tab bar. Content stops above the bar, so nothing is ever hidden
    // under it, including on the tabs not rebuilt yet.
    return WoundBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: ValueListenableBuilder<SyncStatus>(
          valueListenable: s.scheduler.status,
          builder: (context, status, _) {
            final connection = connectionOf(status);
            if (connection == Connection.connected || connection == Connection.signInNeeded) _offlineDismissed = false;
            // Home already says Offline in its connection pill, so the note is only for the other tabs.
            final hidden = connection == Connection.offline && (_offlineDismissed || _tab == 0);
            final banner = !hidden && _OfflineBanner.textFor(connection) != null;
            return Column(
              children: [
                _OfflineBanner(
                  connection: hidden ? Connection.unknown : connection,
                  onTap: connection == Connection.signInNeeded ? () => SignInScreen.again(context, s) : null,
                  onDismiss: connection == Connection.offline ? () => setState(() => _offlineDismissed = true) : null,
                ),
                // The notice already sits below the status bar, so the page underneath shouldn't add that padding again.
                Expanded(
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: banner,
                    child: IndexedStack(index: _tab, children: pages),
                  ),
                ),
              ],
            );
          },
        ),
        bottomNavigationBar: FloatingTabDock(currentIndex: _tab, onSelect: _goTo, onPrimary: _newAssessment),
      ),
    );
  }
}

/// A slim glass strip at the top while the phone is offline or signed out of sync: an orange icon, one short line,
/// and (offline only) a close button. Signed out, a tap opens sign-in. Colour is never the only signal (rule 15).
class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({required this.connection, this.onTap, this.onDismiss});

  final Connection connection;
  final VoidCallback? onTap;
  final VoidCallback? onDismiss;

  static String? textFor(Connection c) => switch (c) {
    Connection.offline => 'Offline — capture still works; assessments sync later',
    Connection.signInNeeded => 'Signed out of sync — your saved assessments are safe. Tap to sign in again',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = textFor(connection);
    Widget? strip;
    if (text != null) {
      final line = Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: WoundText.notice.copyWith(fontSize: 13, height: 1.35, fontWeight: FontWeight.w600, color: t.mutedLabel),
      );
      strip = OuterShadow(
        shadows: t.cardShadow,
        borderRadius: BorderRadius.circular(WoundRadii.notice),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: EdgeInsets.fromLTRB(14, 4, onDismiss == null ? 14 : 2, 4),
          decoration: BoxDecoration(
            color: t.card,
            borderRadius: BorderRadius.circular(WoundRadii.notice),
            border: Border.all(color: t.warningNoticeRim),
          ),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(color: t.warningFill, shape: BoxShape.circle),
                child: Icon(
                  connection == Connection.offline ? Icons.wifi_off_rounded : WoundIcons.personAlert,
                  size: 16,
                  color: t.warning,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: line),
              if (onTap != null) Icon(WoundIcons.chevronRight, color: t.secondaryLabel),
              if (onDismiss != null)
                IconButton(
                  key: const Key('dismissOffline'),
                  tooltip: 'Dismiss offline notice',
                  onPressed: onDismiss,
                  icon: Icon(WoundIcons.close, size: 20, color: t.secondaryLabel),
                ),
            ],
          ),
        ),
      );
    }
    return AnimatedSize(
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : WoundMotion.short,
      child: strip == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              key: const Key('offlineBanner'),
              padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 6, 16, 2),
              child: onTap == null
                  ? Semantics(container: true, liveRegion: true, child: strip)
                  : Pressable(
                      onPressed: onTap,
                      semanticLabel: text,
                      excludeChildSemantics: true,
                      borderRadius: BorderRadius.circular(WoundRadii.notice),
                      child: strip,
                    ),
            ),
    );
  }
}
