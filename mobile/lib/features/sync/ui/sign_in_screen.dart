import 'package:flutter/material.dart';

import '../../../app/app_services.dart';
import '../../../core/ui/ui.dart' hide SyncStatus;
import '../api/sync_api.dart';
import '../auth/browser_sign_in.dart';

/// The sign-in screen. It opens the identity service's sign-in page (ADR 0006), where the clinician types their
/// password and, if MFA is on, their authenticator code. The app never sees either of them.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.services, required this.onSignedIn, this.onCancel});

  final AppServices services;
  final VoidCallback onSignedIn;

  /// Set when signing in again on top of the app (see [again]). It adds a close button and tells the clinician
  /// their work is safe.
  final VoidCallback? onCancel;

  /// Shows the sign-in screen over the app after a session ends. The queue and the screens underneath stay as they are.
  static Future<void> again(BuildContext context, AppServices services) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (route) => SignInScreen(
        services: services,
        onCancel: () => Navigator.of(route).pop(),
        onSignedIn: () {
          Navigator.of(route).pop();
          services.scheduler.syncNow();
        },
      ),
    ),
  );

  static const offlineMessage = 'Cannot reach the server. Your saved assessments are safe; sign in when online.';
  static const failedMessage = 'Could not sign in. Please try again.';

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.services.signIn();
      widget.onSignedIn();
    } on SignInCancelled {
      // They closed the sign-in page, so there's nothing to report.
    } on TransportException {
      setState(() => _error = SignInScreen.offlineMessage);
    } on ApiException {
      setState(() => _error = SignInScreen.failedMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Scaffold(
      body: WoundBackdrop(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: ConstrainedBox(
                // The footer sits at the bottom of the screen when there is room, and after the content when not.
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 430),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: 60,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: widget.onCancel == null
                                ? null
                                : RoundIconButton(
                                    key: const Key('signInCancel'),
                                    icon: WoundIcons.close,
                                    semanticLabel: 'Close',
                                    glass: false,
                                    background: t.cell,
                                    onPressed: widget.onCancel,
                                  ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const _Hero(),
                        const SizedBox(height: 18),
                        if (widget.onCancel != null) ...[
                          const InlineNotice(
                            key: Key('signInAgainNote'),
                            text:
                                'Your session ended. Assessments saved on this phone are kept and sync once you sign in.',
                          ),
                          const SizedBox(height: 16),
                        ],
                        Text(
                          'You sign in on the hospital sign-in page, which opens in your browser. '
                          'If your account uses an authenticator app, you will be asked for the code there.',
                          key: const Key('signInHint'),
                          style: WoundText.body.copyWith(fontSize: 15, height: 1.55, color: t.mutedLabel),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 16),
                          Semantics(
                            liveRegion: true,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.error_outline_rounded, size: 18, color: t.error),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    _error!,
                                    key: const Key('signInError'),
                                    style: WoundText.subhead.copyWith(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: t.error,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        FilledButton(
                          key: const Key('signInButton'),
                          onPressed: _busy ? null : _submit,
                          child: _busy
                              ? SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: t.onPrimary),
                                )
                              : const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('Sign in'),
                                    SizedBox(width: 8),
                                    Icon(Icons.arrow_forward_rounded, size: 20),
                                  ],
                                ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(0, 28, 0, 26),
                          child: Text(
                            'Demo environment — prototype for research evaluation only.',
                            textAlign: TextAlign.center,
                            style: WoundText.footnote.copyWith(fontSize: 12.5, color: t.secondaryLabel),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The dusty-blue sign-in panel: the logo on a white tile, the wordmark, and the app's purpose as the title, with a
/// large faint logo in the corner.
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ClipRRect(
      borderRadius: BorderRadius.circular(34),
      child: ColoredBox(
        color: t.brand,
        child: Stack(
          children: [
            Positioned(
              right: -40,
              bottom: -50,
              child: Opacity(
                opacity: 0.16,
                child: BrandMark(size: 210, tile: t.primary, dot: t.primary),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 34, 24, 30),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
                    child: const BrandMark(size: 52),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    'WOUNDAI',
                    semanticsLabel: 'WoundAI',
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontWeight: FontWeight.w600,
                      fontSize: 17,
                      letterSpacing: 17 * 0.3,
                      color: t.onBrand,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    header: true,
                    child: Text(
                      'Clinical wound assessment support',
                      style: WoundText.largeTitle.copyWith(fontSize: 34, height: 1.08, color: t.onBrand),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The logo, "the last piece" (§1): a rounded ink tile with its top-right corner cut by a quarter circle, and a
/// dusty-blue dot sitting in the cut. The tile is the wound that is almost closed; the dot is the piece still apart.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 56, this.tile, this.dot});

  final double size;
  final Color? tile;
  final Color? dot;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: _LogoPainter(tile ?? context.tokens.primary, dot ?? context.tokens.brand),
    ),
  );
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.tile, this.dot);

  final Color tile;
  final Color dot;

  @override
  void paint(Canvas canvas, Size size) {
    // The design's 100 × 100 drawing: a 6..94 tile with 24 corners, less a circle of 44 centred on its top-right
    // corner (94, 6); the dot is a circle of 10 at (80, 20).
    canvas.scale(size.width / 100);
    final shape = Path.combine(
      PathOperation.difference,
      Path()..addRRect(RRect.fromLTRBR(6, 6, 94, 94, const Radius.circular(24))),
      Path()..addOval(Rect.fromCircle(center: const Offset(94, 6), radius: 44)),
    );
    canvas.drawPath(shape, Paint()..color = tile);
    canvas.drawCircle(const Offset(80, 20), 10, Paint()..color = dot);
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.tile != tile || old.dot != dot;
}
