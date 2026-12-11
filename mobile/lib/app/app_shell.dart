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
            final banner = _OfflineBanner.textFor(connection) != null;
            return Column(
              children: [
                _OfflineBanner(
                  connection: connection,
                  onTap: connection == Connection.signInNeeded ? () => SignInScreen.again(context, s) : null,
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

/// The orange glass notice (`.note.nw`) while the phone is offline or signed out of sync. Signed out, a tap opens
/// sign-in.
class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({required this.connection, this.onTap});

  final Connection connection;
  final VoidCallback? onTap;

  static String? textFor(Connection c) => switch (c) {
    Connection.offline => 'Offline — capture still works; saved assessments sync when you are back online',
    Connection.signInNeeded => 'Signed out of sync — your saved assessments are safe. Tap to sign in again',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final text = textFor(connection);
    final notice = text == null
        ? null
        : InlineNotice(
            tone: NoticeTone.attention,
            icon: connection == Connection.offline ? Icons.wifi_off_rounded : WoundIcons.personAlert,
            text: text,
          );
    return AnimatedSize(
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : WoundMotion.short,
      child: notice == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              key: const Key('offlineBanner'),
              padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 8, 16, 4),
              child: onTap == null
                  ? notice
                  : Pressable(
                      onPressed: onTap,
                      semanticLabel: text,
                      excludeChildSemantics: true,
                      borderRadius: BorderRadius.circular(WoundRadii.notice),
                      child: notice,
                    ),
            ),
    );
  }
}
