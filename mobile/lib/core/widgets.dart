import 'package:flutter/material.dart';

import 'theme.dart';

enum BadgeTone { success, warning, error, neutral, accent }

/// A round avatar showing initials, for a patient or a clinician.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar(this.text, {super.key, this.size = 44});

  final String text;
  final double size;

  /// Works out initials from a label. For example "AF bed 12" gives AF, "Demo Admin" gives DA
  /// and "admin.demo" gives AD.
  static String initialsOf(String s) {
    final parts = s.trim().split(RegExp(r'[\s.,_-]+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    final first = parts.first;
    if (parts.length == 1 || (first.length == 2 && first == first.toUpperCase())) {
      return first.substring(0, first.length.clamp(1, 2)).toUpperCase();
    }
    return (first[0] + parts[1][0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: const BoxDecoration(color: WoundColors.accentSoft, shape: BoxShape.circle),
    child: Text(
      initialsOf(text),
      style: TextStyle(color: WoundColors.accentDark, fontWeight: FontWeight.w800, fontSize: size * 0.33),
    ),
  );
}

/// Turns the contract's mm² into cm², which is what the prototype shows.
String formatArea(num areaMm2) => '${(areaMm2 / 100).toStringAsFixed(2)} cm²';

String formatDate(DateTime t) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final l = t.toLocal();
  return '${l.day} ${months[l.month - 1]} ${l.year}';
}

String formatTime(DateTime t) {
  final l = t.toLocal();
  final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
  return '$h:${l.minute.toString().padLeft(2, '0')} ${l.hour < 12 ? 'AM' : 'PM'}';
}

/// An image area that takes up at most [maxHeightFactor] of the screen, so the controls below stay visible.
class MediaFrame extends StatelessWidget {
  const MediaFrame({super.key, required this.aspectRatio, required this.child, this.maxHeightFactor = 0.45});

  final double aspectRatio;
  final double maxHeightFactor;
  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * maxHeightFactor),
      child: AspectRatio(aspectRatio: aspectRatio, child: child),
    ),
  );
}
