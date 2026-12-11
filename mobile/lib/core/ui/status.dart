import 'package:flutter/material.dart';

import '../theme.dart';

/// The tone pairs of a [StatusBadge] (§2): green, orange, blue, grey, red.
enum StatusTone { success, warning, accent, neutral, error }

/// A status badge (`.bd`): 28 tall pill, icon and word, never colour alone (rule 15).
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.text, {super.key, this.tone = StatusTone.neutral, this.icon});

  final String text;
  final StatusTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (bg, fg) = switch (tone) {
      StatusTone.success => (t.successFill, t.success),
      StatusTone.warning => (t.warningFill, t.warning),
      StatusTone.accent => (t.tintFill, t.onTintFill),
      StatusTone.neutral => (t.neutralFill, t.neutral),
      StatusTone.error => (t.destructiveFill, t.destructive),
    };
    return Container(
      constraints: const BoxConstraints(minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(WoundRadii.chip)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 14, color: fg), const SizedBox(width: 6)],
          Flexible(
            child: Text(
              text,
              style: WoundText.chip.copyWith(color: fg),
              softWrap: false,
              overflow: TextOverflow.fade,
            ),
          ),
        ],
      ),
    );
  }
}

/// Where one step of a process stands.
enum StepStatus { pending, active, done, attention }

/// One row of the progress steps (§6, Analyzing): a 34 px circle (done: green tint and a check; active: blue tint
/// and a spinner; pending: grey and a clock; attention: orange and an alert), the label, and the status in words in
/// the step's colour. A connector line runs down to the next step unless [last].
class ProgressStep extends StatelessWidget {
  const ProgressStep({
    super.key,
    required this.label,
    required this.status,
    required this.statusText,
    this.last = false,
    this.statusKey,
  });

  final String label;
  final StepStatus status;

  /// "Pending", "Processing…", "Completed", "Needs attention — …".
  final String statusText;
  final bool last;
  final Key? statusKey;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (Color bg, Color fg, Widget glyph) = switch (status) {
      StepStatus.pending => (
        t.neutralFill,
        t.secondaryLabel,
        Icon(Icons.schedule_rounded, size: 17, color: t.secondaryLabel),
      ),
      StepStatus.active => (
        t.tintFill,
        t.tint,
        SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2, color: t.tint)),
      ),
      StepStatus.done => (t.successFill, t.success, Icon(Icons.check_rounded, size: 18, color: t.success)),
      StepStatus.attention => (t.warningFill, t.warning, Icon(Icons.priority_high_rounded, size: 18, color: t.warning)),
    };
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
                child: Center(child: glyph),
              ),
              if (!last) Expanded(child: Container(width: 2, color: t.outline)),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 5, bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: WoundText.subhead.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: t.label),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    statusText,
                    key: statusKey,
                    style: WoundText.footnote.copyWith(fontWeight: FontWeight.w600, color: fg),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
