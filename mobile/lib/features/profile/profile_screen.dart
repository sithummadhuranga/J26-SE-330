import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../app/connection.dart';
import '../../app/form_language_setting.dart';
import '../../core/ui/ui.dart' hide SyncStatus;
import '../../core/widgets.dart' show InitialsAvatar, formatTime;
import '../account/account_screen.dart';
import '../assessment/clinical_labels.dart' show FormLanguage;
import '../sync/data/app_database.dart';
import '../sync/data/queue_repository.dart';
import '../sync/engine/sync_scheduler.dart';
import '../sync/ui/sign_in_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.services, required this.onSignedOut});

  final AppServices services;
  final VoidCallback onSignedOut;

  static String roleLabel(String role) => switch (role) {
    'nurse' => 'Nurse',
    'wound_specialist' => 'Wound specialist',
    'admin' => 'Admin',
    _ => role,
  };

  /// Privacy and About open as a sheet (rule 18 keeps centred dialogs for alerts only).
  Future<void> _info(BuildContext context, String title, String body) => showWoundSheet<void>(
    context: context,
    large: false,
    builder: (context) {
      final t = context.tokens;
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetHeader(
                title: title,
                trailing: const SheetCloseButton(label: 'Close'),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(body, style: WoundText.body.copyWith(fontSize: 15, height: 1.55, color: t.mutedLabel)),
                    const SizedBox(height: 18),
                    OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  /// The assessment form's language. Sinhala and Tamil keep the English term under each name, and the saved answers are
  /// the same codes in every language.
  Future<void> _pickFormLanguage(BuildContext context) async {
    final current = services.formLanguage.value;
    final picked = await showWoundSheet<FormLanguage>(
      context: context,
      large: false,
      builder: (context) {
        final t = context.tokens;
        return SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SheetHeader(
                title: 'Form language',
                trailing: SheetCloseButton(label: 'Close'),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final language in FormLanguage.values)
                      Semantics(
                        inMutuallyExclusiveGroup: true,
                        checked: language == current,
                        child: ListRow(
                          key: Key('formLanguage-${language.name}'),
                          title: FormLanguageSetting.nameOf(language),
                          titleStyle: WoundText.subhead.copyWith(fontSize: 15.5, color: t.label),
                          trailing: language == current ? Icon(Icons.check_rounded, color: t.tint) : null,
                          onPressed: () => Navigator.pop(context, language),
                        ),
                      ),
                    const SizedBox(height: 10),
                    Text(
                      'Changes the words on the assessment form and the foot map. Sinhala and Tamil show the English '
                      'term under each name; the translations are drafts still to be checked by a native-speaking '
                      'clinician. The answers saved are the same in every language.',
                      style: WoundText.footnote.copyWith(height: 1.45, color: t.secondaryLabel),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
    if (picked != null) await services.formLanguage.choose(picked);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Column(
      children: [
        // Who is signed in stays at the top, and the settings below it scroll.
        Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 12), child: _identity()),
        Expanded(child: _settings(context)),
      ],
    ),
  );

  Widget _identity() => FutureBuilder<AuthLocalData?>(
    future: services.cachedClinician(),
    builder: (context, snap) {
      final t = context.tokens;
      final who = snap.data;
      return Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('PROFILE', style: WoundText.eyebrow.copyWith(fontSize: 12.5, color: t.tint)),
                  const SizedBox(height: 6),
                  Text(
                    who?.username ?? 'Not signed in',
                    key: const Key('profileName'),
                    style: WoundText.largeTitle.copyWith(fontSize: 30, color: t.label),
                  ),
                  if (who != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      '${roleLabel(who.role)} · Facility ${who.facilityId}',
                      style: WoundText.subhead.copyWith(fontSize: 15, color: t.secondaryLabel),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          ExcludeSemantics(
            child: Container(
              width: 58,
              height: 58,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: t.primary, shape: BoxShape.circle),
              child: Text(
                InitialsAvatar.initialsOf(who?.username ?? '?'),
                style: WoundText.heroTitle.copyWith(fontSize: 20, color: t.onPrimary),
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _settings(BuildContext context) {
    final t = context.tokens;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      children: [
        const SectionLabel('Settings'),
        GroupedList(
          inset: RowInset.tile,
          children: [
            _SettingRow(
              key: const Key('account'),
              icon: Icons.manage_accounts_outlined,
              label: 'Account',
              sub: 'Name, password and where you\'re signed in',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AccountScreen(services: services, onSignedOut: onSignedOut),
                ),
              ),
            ),
            ValueListenableBuilder<FormLanguage>(
              valueListenable: services.formLanguage,
              builder: (context, language, _) => _SettingRow(
                key: const Key('formLanguage'),
                icon: Icons.translate_rounded,
                label: 'Form language',
                sub: FormLanguageSetting.nameOf(language),
                onTap: () => _pickFormLanguage(context),
              ),
            ),
            ValueListenableBuilder<SyncStatus>(
              valueListenable: services.scheduler.status,
              builder: (context, status, _) => StreamBuilder<QueueCounts>(
                stream: services.queue.watchCounts(),
                builder: (context, counts) {
                  final waiting = counts.data?.waitingToSend ?? 0;
                  return _SettingRow(
                    icon: Icons.sync_rounded,
                    label: 'Data synchronization',
                    sub:
                        '${syncSummary(status)}${waiting > 0 ? ' · $waiting waiting on this phone' : ''}'
                        '${status.lastRunAt == null ? '' : ' · checked ${formatTime(status.lastRunAt!)}'}',
                    trailing: status.running
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: t.tint),
                          )
                        : connectionOf(status) == Connection.signInNeeded
                        ? TextButton(
                            key: const Key('signInAgain'),
                            onPressed: () => SignInScreen.again(context, services),
                            child: const Text('Sign in'),
                          )
                        : TextButton(
                            key: const Key('syncNow'),
                            onPressed: services.scheduler.syncNow,
                            child: const Text('Sync now'),
                          ),
                  );
                },
              ),
            ),
            _SettingRow(
              icon: Icons.shield_outlined,
              label: 'Privacy',
              onTap: () => _info(
                context,
                'Privacy',
                'Wound images stay on this phone. Only measurements and your clinical answers are synced, under a '
                    'pseudonymous patient ID; no names or images reach the guidance service. Saved assessments are '
                    'encrypted on the phone until the server confirms them.',
              ),
            ),
            _SettingRow(
              icon: Icons.info_outline_rounded,
              label: 'About',
              onTap: () => _info(
                context,
                'About WoundAI',
                'Clinical wound assessment support for melanin-rich skin (project J26-SE-330). '
                    'Research prototype — decision support only; clinical decisions remain with the clinician.\n\n'
                    'Server: $syncBaseUrl',
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          key: const Key('signOut'),
          onPressed: () async {
            if (!await _confirmSignOut(context, services)) return;
            await services.signOut();
            onSignedOut();
          },
          icon: const Icon(Icons.logout_rounded, size: 18),
          label: const Text('Sign out'),
        ),
      ],
    );
  }
}

/// Asks before signing out (rule 18). With assessments not yet synced it says so and offers to sync first; otherwise
/// it says what signing out means. Returns true if the sign-out should go ahead.
Future<bool> _confirmSignOut(BuildContext context, AppServices services) async {
  final waiting = (await services.queue.counts()).waitingToSend;
  if (!context.mounted) return false;
  String? choice;
  if (waiting == 0) {
    await showWoundActionSheet(
      context: context,
      title: 'Sign out of this phone?',
      message: 'You\'ll need to sign in again to sync. Assessments saved on this phone stay here.',
      actions: [SheetAction(key: const Key('signOutConfirm'), label: 'Sign out', onPressed: () => choice = 'signOut')],
    );
    return choice == 'signOut';
  }
  await showWoundActionSheet(
    context: context,
    title: 'Not synced yet',
    messageKey: const Key('signOutWaiting'),
    message:
        '$waiting ${waiting == 1 ? 'assessment has' : 'assessments have'} not reached the server yet. '
        '${waiting == 1 ? 'It stays' : 'They stay'} saved on this phone and ${waiting == 1 ? 'is' : 'are'} sent after '
        'the next sign-in.',
    actions: [
      SheetAction(key: const Key('signOutSyncFirst'), label: 'Sync now', onPressed: () => choice = 'sync'),
      SheetAction(key: const Key('signOutAnyway'), label: 'Sign out anyway', onPressed: () => choice = 'signOut'),
    ],
  );
  if (choice == 'sync') await services.scheduler.syncNow();
  return choice == 'signOut';
}

/// One settings row: a blue icon tile, the name, an optional line under it, and a chevron or an action.
class _SettingRow extends StatelessWidget {
  const _SettingRow({super.key, required this.icon, required this.label, this.sub, this.trailing, this.onTap});

  final IconData icon;
  final String label;
  final String? sub;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: t.tintFill, borderRadius: BorderRadius.circular(11)),
                  child: Icon(icon, size: 19, color: t.tint),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: WoundText.subhead.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: t.label),
                      ),
                      if (sub != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          sub!,
                          key: Key('setting-$label'),
                          style: WoundText.footnote.copyWith(color: t.secondaryLabel),
                        ),
                      ],
                    ],
                  ),
                ),
                trailing ??
                    (onTap == null ? const SizedBox.shrink() : Icon(WoundIcons.chevronRight, color: t.secondaryLabel)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
