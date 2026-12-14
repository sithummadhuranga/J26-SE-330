import 'package:flutter/material.dart';

import '../theme.dart';

/// The large title at the top of Home, Patients, History and Profile (blue glass). There is no band any more: the
/// header sits on the page's colour spots, with a small upper-case line above in clinical blue (Home: the date),
/// the title in Outfit 32, and one secondary line under it. [trailing] sits on the right of the top line (the
/// connection pill, or a round Add button).
///
/// Place it as the first child of a scrolling column with 16 px side padding. The name is kept from the earlier
/// design so existing code keeps compiling.
class BandHeader extends StatelessWidget {
  const BandHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.trailing,
    @Deprecated('There is no band to extend; ignored.') this.extendBelow = 0,
  });

  /// Large title, Outfit 32.
  final String title;

  /// Small upper-case line above the title.
  final String? eyebrow;

  /// One line under the title.
  final String? subtitle;

  final Widget? trailing;

  final double extendBelow;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (eyebrow != null) ...[
                    Text(eyebrow!.toUpperCase(), style: WoundText.eyebrow.copyWith(color: t.tint)),
                    const SizedBox(height: 6),
                  ],
                  Text(title, style: WoundText.largeTitle.copyWith(color: t.label)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 6),
                    Text(subtitle!, style: WoundText.subhead.copyWith(fontSize: 15, color: t.secondaryLabel)),
                  ],
                ],
              ),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ],
      ),
    );
  }
}
