import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import '../../app/app_services.dart';
import '../../core/ui/ui.dart' hide SyncStatus;
import '../../core/widgets.dart' show MediaFrame;
import 'assessment_draft.dart';
import 'photo_source.dart';
import 'review_screen.dart';

/// The capture step. It uses a sample capture until Member 1's camera module is plugged in.
class CaptureScreen extends StatelessWidget {
  const CaptureScreen({super.key, required this.services, required this.draft});

  final AppServices services;
  final AssessmentDraft draft;

  void _next(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ReviewScreen(services: services, draft: draft),
    ),
  );

  /// Gets a photo from the camera or the device and goes on to the review. A cancelled picker stays here; a camera that fails says why.
  Future<void> _take(BuildContext context, PhotoOrigin origin) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final capture = await services.photoSource.pick(origin);
      if (capture == null || !context.mounted) return;
      draft.capture = capture;
      _next(context);
    } on PhotoUnavailable catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    const soft = Color(0xC7FFFFFF); // white 78 %
    final reduce = MediaQuery.disableAnimationsOf(context);
    // Light status bar icons over the dark screen.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        // The camera screen stays dark in every theme, so the wound and the frame are easy to see.
        backgroundColor: const Color(0xFF03080B),
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.4),
              radius: 1.2,
              colors: [Color(0xFF1B2F33), Color(0xFF08131A), Color(0xFF03080B)],
              stops: [0, 0.6, 1],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                SizedBox(
                  height: 60,
                  child: NavigationToolbar(
                    leading: Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Center(
                        widthFactor: 1,
                        child: RoundIconButton(
                          icon: WoundIcons.chevronLeft,
                          semanticLabel: 'Back',
                          glass: false,
                          background: Colors.white.withValues(alpha: 0.12),
                          foreground: Colors.white,
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                      ),
                    ),
                    middle: Semantics(
                      header: true,
                      child: Text(
                        'Capture Image',
                        style: WoundText.headline.copyWith(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    children: [
                      MediaFrame(
                        aspectRatio: 3 / 4,
                        maxHeightFactor: 0.52,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(30),
                          child: DecoratedBox(
                            decoration: const BoxDecoration(
                              gradient: RadialGradient(
                                center: Alignment(0, -0.1),
                                colors: [Color(0xFF33454C), Color(0xFF122330), Color(0xFF050A0D)],
                              ),
                            ),
                            child: Stack(
                              children: [
                                const Positioned(
                                  top: 16,
                                  left: 0,
                                  right: 0,
                                  child: _Hint('Position the wound inside the frame'),
                                ),
                                Center(
                                  child: FractionallySizedBox(
                                    widthFactor: 0.68,
                                    heightFactor: 0.5,
                                    child: CustomPaint(painter: _CornersPainter()),
                                  ),
                                ),
                                const Positioned(
                                  bottom: 16,
                                  left: 0,
                                  right: 0,
                                  child: _Hint('Place the reference marker beside the wound'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Use consistent lighting and avoid shadows where possible.',
                        textAlign: TextAlign.center,
                        style: WoundText.notice.copyWith(color: soft),
                      ),
                      const SizedBox(height: 18),
                      // The shutter in the middle, Choose from device to its left; both sides share the leftover width, so
                      // large text wraps instead of pushing the row off the screen.
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Choose from device: a square glass button with its name under it.
                          Expanded(
                            child: Align(
                              alignment: Alignment.topRight,
                              child: SizedBox(
                                width: 96,
                                child: Pressable(
                                  onPressed: () => _take(context, PhotoOrigin.device),
                                  semanticLabel: 'Choose from device',
                                  excludeChildSemantics: true,
                                  borderRadius: BorderRadius.circular(18),
                                  child: Column(
                                    children: [
                                      const SizedBox(height: 14),
                                      Container(
                                        width: 52,
                                        height: 52,
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(18),
                                          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                                        ),
                                        child: const Icon(Icons.image_outlined, color: Colors.white),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'Choose from device',
                                        textAlign: TextAlign.center,
                                        style: WoundText.caption.copyWith(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: soft,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 18),
                          SizedBox(
                            width: 104,
                            child: Column(
                              children: [
                                // Screen readers announce this as a button, even though it just looks like a ring.
                                Semantics(
                                  button: true,
                                  label: 'Take picture',
                                  excludeSemantics: true,
                                  child: Pressable(
                                    key: const Key('shutter'),
                                    onPressed: () => _take(context, PhotoOrigin.camera),
                                    borderRadius: BorderRadius.circular(40),
                                    child: AnimatedContainer(
                                      duration: reduce ? Duration.zero : WoundMotion.short,
                                      width: 80,
                                      height: 80,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.white.withValues(alpha: 0.08),
                                        border: Border.all(color: _frame, width: 4),
                                      ),
                                      child: Container(
                                        width: 60,
                                        height: 60,
                                        decoration: const BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Colors.white,
                                          boxShadow: [BoxShadow(color: Color(0x40000000), spreadRadius: 3)],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Capture image',
                                  textAlign: TextAlign.center,
                                  style: WoundText.caption.copyWith(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: soft,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 18),
                          const Spacer(),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.info_outline_rounded, size: 18, color: soft),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              services.photoSource.isSample
                                  ? 'Prototype: the camera and reference-marker detection come with the calibration module. '
                                        'Capturing here uses a sample image so the rest of the assessment can be completed.'
                                  : 'Put the sticker flat beside the wound. The photo is checked on this phone and not uploaded: '
                                        'only the measurements are saved.',
                              style: WoundText.notice.copyWith(color: soft),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The frame colour on the dark camera view: light blue (the design's brackets and shutter ring).
const _frame = Color(0xFFA9C8F2);

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(18)),
      child: Text(
        text,
        style: WoundText.caption.copyWith(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.white),
      ),
    ),
  );
}

/// The four corner brackets (rounded, 30 long) and the level line across the middle.
class _CornersPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = _frame
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const l = 30.0, r = 8.0;
    for (final (x, y, dx, dy) in [
      (0.0, 0.0, 1.0, 1.0),
      (size.width, 0.0, -1.0, 1.0),
      (0.0, size.height, 1.0, -1.0),
      (size.width, size.height, -1.0, -1.0),
    ]) {
      final path = Path()
        ..moveTo(x, y + dy * l)
        ..lineTo(x, y + dy * r)
        ..quadraticBezierTo(x, y, x + dx * r, y)
        ..lineTo(x + dx * l, y);
      canvas.drawPath(path, p);
    }
    canvas.drawLine(
      Offset(8, size.height / 2),
      Offset(size.width - 8, size.height / 2),
      Paint()
        ..color = const Color(0x99A9C8F2)
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_CornersPainter old) => false;
}
