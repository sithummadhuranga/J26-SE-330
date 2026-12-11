import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../core/ui/ui.dart' hide SyncStatus;
import '../../core/widgets.dart' show formatDate, formatTime;
import '../profile/profile_screen.dart';
import '../sync/api/sync_api.dart';
import 'account_api.dart';

/// Your own account: details, name, password and where you're signed in. It talks to the server directly,
/// so unlike the rest of the app it needs a connection.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key, required this.services, required this.onSignedOut});

  final AppServices services;

  /// Called after something here ended this phone's session (a password change or signing out everywhere).
  final VoidCallback onSignedOut;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  MyProfile? _profile;
  List<MySession>? _sessions;
  String? _thisDevice;
  Object? _error;
  bool _busy = false;

  AccountApi get _api => widget.services.account;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final results = await Future.wait([_api.profile(), _api.sessions(), widget.services.queue.deviceId()]);
      if (!mounted) return;
      setState(() {
        _profile = results[0] as MyProfile;
        _sessions = results[1] as List<MySession>;
        _thisDevice = results[2] as String;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _toast(String text) => showWoundToast(context, text, aboveDock: false);

  /// The server has ended this phone's session, so sign out here too and tell the clinician why.
  /// Saved assessments stay in the queue and sync after the next sign-in.
  Future<void> _signedOutBecause(String why) async {
    await widget.services.signOut();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => AlertDialog(
        title: const Text('Signed out'),
        content: Text('$why Assessments saved on this phone are kept and sync once you sign in.'),
        actions: [
          FilledButton(key: const Key('signedOutOk'), onPressed: () => Navigator.pop(dialog), child: const Text('OK')),
        ],
      ),
    );
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    widget.onSignedOut();
  }

  Future<void> _rename() async {
    final saved = await showWoundSheet<MyProfile>(
      context: context,
      large: false,
      builder: (_) => _EditNameDialog(api: _api, current: _profile!.fullName),
    );
    if (saved == null || !mounted) return;
    setState(() => _profile = saved);
    _toast('Name updated');
  }

  Future<void> _changePassword() async {
    final changed = await showWoundSheet<bool>(
      context: context,
      large: false,
      builder: (_) => _ChangePasswordDialog(api: _api),
    );
    if (changed == true) await _signedOutBecause('Your password was changed, so every session ended, this one too.');
  }

  Future<void> _end(MySession session) async {
    final thisPhone = session.deviceId == _thisDevice;
    if (!await _confirm(
      thisPhone ? 'Sign out this phone?' : 'End this session?',
      thisPhone
          ? 'You\'ll need to sign in again to sync.'
          : session.client == 'admin-dashboard'
          ? 'The admin dashboard will have to sign in again.'
          : 'That phone will have to sign in again.',
      'End session',
    )) {
      return;
    }
    await _guarded(() async {
      await _api.endSession(session.sessionId);
      if (thisPhone) {
        await _signedOutBecause('You ended this phone\'s session.');
      } else {
        _toast('Session ended');
        await _load();
      }
    });
  }

  Future<void> _endAll() async {
    if (!await _confirm(
      'Sign out everywhere?',
      'This ends every session, on all phones and the dashboard, including this one.',
      'Sign out everywhere',
    )) {
      return;
    }
    await _guarded(() async {
      await _api.endAllSessions();
      await _signedOutBecause('You signed out everywhere.');
    });
  }

  /// Runs a call that changes something, showing a spinner and turning any error into a message.
  Future<void> _guarded(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) _toast(accountMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Ending sessions confirms in a sheet that says what happens, with the action in red (rules 14 and 18).
  Future<bool> _confirm(String title, String body, String action) async {
    var confirmed = false;
    await showWoundActionSheet(
      context: context,
      title: title,
      message: body,
      actions: [
        SheetAction(key: const Key('confirm'), label: action, destructive: true, onPressed: () => confirmed = true),
      ],
    );
    return confirmed;
  }

  String _sessionName(MySession s) => switch (s) {
    MySession(deviceId: final id?) when id == _thisDevice => 'This phone',
    MySession(client: 'admin-dashboard') => 'Admin dashboard',
    _ => 'Another phone',
  };

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const GlassAppBar(title: 'Account'),
      body: WoundBackdrop(
        child: BelowGlassAppBar(
          child: switch ((_profile, _error)) {
            (null, null) => Center(child: CircularProgressIndicator(color: t.tint)),
            (null, final error?) => _LoadError(message: accountMessage(error), onRetry: _load),
            (final profile?, _) => RefreshIndicator(
              onRefresh: _load,
              child: AbsorbPointer(
                absorbing: _busy,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  children: [
                    const SectionLabel('Profile'),
                    SurfaceCard(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                      child: Column(
                        children: [
                          KvRow(
                            label: 'Full name',
                            value: Text(profile.fullName, key: const Key('fullName')),
                          ),
                          const KvDivider(),
                          KvRow(
                            label: 'Username',
                            value: Text(profile.username, style: WoundText.mono.copyWith(color: t.label)),
                          ),
                          const KvDivider(),
                          KvRow(label: 'Role', value: Text(ProfileScreen.roleLabel(profile.role))),
                          const KvDivider(),
                          KvRow(label: 'Facility', value: Text(profile.facilityId)),
                          const KvDivider(),
                          KvRow(
                            label: 'Two-step sign-in',
                            value: StatusBadge(
                              profile.mfaEnabled ? 'On' : 'Off',
                              tone: profile.mfaEnabled ? StatusTone.success : StatusTone.neutral,
                              icon: profile.mfaEnabled ? Icons.verified_user_outlined : Icons.remove_moderator_outlined,
                            ),
                          ),
                          if (profile.lastSignInAt != null) ...[
                            const KvDivider(),
                            KvRow(
                              label: 'Last sign-in',
                              value: Text('${formatDate(profile.lastSignInAt!)}, ${formatTime(profile.lastSignInAt!)}'),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            key: const Key('editName'),
                            onPressed: _rename,
                            child: const Text('Edit name'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton(
                            key: const Key('changePassword'),
                            onPressed: _changePassword,
                            child: const Text('Change password'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Row(
                        children: [
                          const Expanded(child: SectionLabel('Your sessions')),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              '${_sessions!.length} active',
                              style: WoundText.footnote.copyWith(fontSize: 12.5, color: t.secondaryLabel),
                            ),
                          ),
                        ],
                      ),
                    ),
                    GroupedList(
                      inset: RowInset.tile,
                      children: [
                        for (final s in _sessions!)
                          _SessionRow(
                            key: Key('session-${s.sessionId}'),
                            name: _sessionName(s),
                            icon: s.client == 'admin-dashboard' ? Icons.computer_rounded : Icons.smartphone_rounded,
                            detail:
                                'Signed in ${formatDate(s.signedInAt)} · last used ${formatDate(s.lastUsedAt)}, '
                                '${formatTime(s.lastUsedAt)}',
                            onEnd: () => _end(s),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      key: const Key('signOutEverywhere'),
                      style: OutlinedButton.styleFrom(foregroundColor: t.destructive),
                      onPressed: _endAll,
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: const Text('Sign out everywhere'),
                    ),
                    const SizedBox(height: 16),
                    const InlineNotice(
                      text:
                          'Changing your password or signing out everywhere ends every session, including this one. '
                          'Assessments saved on this phone are kept and sync after you sign in again.',
                    ),
                  ],
                ),
              ),
            ),
          },
        ),
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({super.key, required this.name, required this.icon, required this.detail, required this.onEnd});

  final String name;
  final IconData icon;
  final String detail;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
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
                  name,
                  style: WoundText.subhead.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: t.label),
                ),
                const SizedBox(height: 2),
                Text(detail, style: WoundText.footnote.copyWith(color: t.secondaryLabel)),
              ],
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: t.destructive),
            onPressed: onEnd,
            child: const Text('End'),
          ),
        ],
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          StateCard.offline(title: 'Couldn\'t load your account', body: message),
          const SizedBox(height: 14),
          FilledButton(key: const Key('retry'), onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    ),
  );
}

/// Changes your own full name. Closes with the updated profile.
class _EditNameDialog extends StatefulWidget {
  const _EditNameDialog({required this.api, required this.current});

  final AccountApi api;
  final String current;

  @override
  State<_EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends State<_EditNameDialog> {
  late final _name = TextEditingController(text: widget.current);
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final problem = name.isEmpty
        ? 'Enter your full name.'
        : name.length > maxFullNameLength
        ? 'Your full name can be at most $maxFullNameLength characters.'
        : null;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final profile = await widget.api.rename(name);
      if (mounted) Navigator.pop(context, profile);
    } catch (e) {
      if (mounted) setState(() => _error = accountMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _SheetForm(
    title: 'Edit name',
    fields: [
      TextField(
        key: const Key('nameField'),
        controller: _name,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(labelText: 'Full name', errorText: _error),
        onSubmitted: (_) => _save(),
      ),
    ],
    actions: [
      FilledButton(key: const Key('saveName'), onPressed: _busy ? null : _save, child: const Text('Save')),
      const SizedBox(height: 10),
      OutlinedButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
    ],
  );
}

/// Changes your own password. Closes with true once the server has accepted it.
class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog({required this.api});

  final AccountApi api;

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  String? _currentError;
  String? _nextError;
  String? _confirmError;
  bool _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _currentError = _current.text.isEmpty ? 'Enter your current password.' : null;
      _nextError = _next.text.length < minPasswordLength ? 'At least $minPasswordLength characters.' : null;
      _confirmError = _confirm.text != _next.text ? 'The passwords don\'t match.' : null;
    });
    if (_currentError != null || _nextError != null || _confirmError != null) return;
    setState(() => _busy = true);
    try {
      await widget.api.changePassword(_current.text, _next.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      // A wrong current password belongs under that field. Anything else goes under the new one.
      if (mounted) {
        setState(() {
          if (e is ApiException && e.code == 'INVALID_CREDENTIALS') {
            _currentError = accountMessage(e);
          } else {
            _nextError = accountMessage(e);
          }
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(String label, TextEditingController c, String? error, Key key) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      key: key,
      controller: c,
      obscureText: true,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(labelText: label, errorText: error, errorMaxLines: 3),
    ),
  );

  @override
  Widget build(BuildContext context) => _SheetForm(
    title: 'Change password',
    fields: [
      _field('Current password', _current, _currentError, const Key('currentPassword')),
      _field('New password', _next, _nextError, const Key('newPassword')),
      _field('Confirm new password', _confirm, _confirmError, const Key('confirmPassword')),
      Text(
        'At least $minPasswordLength characters. You\'ll be signed out everywhere and sign in again '
        'with the new password.',
        style: WoundText.footnote.copyWith(color: context.tokens.secondaryLabel),
      ),
    ],
    actions: [
      FilledButton(key: const Key('savePassword'), onPressed: _busy ? null : _save, child: const Text('Change')),
      const SizedBox(height: 10),
      OutlinedButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
    ],
  );
}

/// A form in a sheet: the header with a close button, the fields, then the buttons stacked full width. It moves up
/// with the keyboard.
class _SheetForm extends StatelessWidget {
  const _SheetForm({required this.title, required this.fields, required this.actions});

  final String title;
  final List<Widget> fields;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetHeader(
              title: title,
              trailing: const SheetCloseButton(label: 'Cancel'),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [...fields, const SizedBox(height: 18), ...actions],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
