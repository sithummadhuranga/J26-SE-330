import 'package:flutter/material.dart';

import '../../core/ui/ui.dart';
import 'clinical_labels.dart';
import 'foot_map.dart';

/// Choosing the ulcer site on a drawing of the foot. A tap highlights the region and names it in the form language
/// (with the English term under it in Sinhala or Tamil); Done returns its code. "Not recorded" and a plain list stay
/// available, so the drawing is never the only way.
class FootSiteScreen extends StatefulWidget {
  const FootSiteScreen({super.key, this.initial, this.language = FormLanguage.english});

  final String? initial;
  final FormLanguage language;

  /// Opens the screen; the chosen code, or null when closed without Done.
  static Future<String?> pick(BuildContext context, {String? initial, FormLanguage language = FormLanguage.english}) =>
      Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => FootSiteScreen(initial: initial, language: language),
        ),
      );

  @override
  State<FootSiteScreen> createState() => _FootSiteScreenState();
}

class _FootSiteScreenState extends State<FootSiteScreen> {
  late String? _selected = widget.initial == ClinicalLabels.notRecorded ? null : widget.initial;
  late FootView _view = _selected == null ? FootView.sole : FootMap.region(_selected!).view;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final chosen = _selected == null ? null : ClinicalLabels.site(_selected!);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const GlassAppBar(title: 'Ulcer site'),
      // The chosen site and Done stay in reach at the bottom, so the nurse sees the answer and finishes without scrolling.
      bottomNavigationBar: PinnedGlassBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // The choice in words: deep blue on the tint once chosen, so it reads as an answer and not a hint.
            AnimatedContainer(
              key: const Key('chosenSite'),
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : WoundMotion.short,
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: chosen == null ? t.notice : t.tintFill,
                borderRadius: BorderRadius.circular(WoundRadii.notice),
                border: Border.all(color: chosen == null ? t.outline : t.tintFill),
              ),
              child: Row(
                children: [
                  Icon(
                    chosen == null ? Icons.add_location_alt_outlined : Icons.location_on_rounded,
                    color: chosen == null ? t.secondaryLabel : t.tint,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: chosen == null
                        ? Text(
                            'No site chosen yet',
                            style: WoundText.subhead.copyWith(fontSize: 15, color: t.secondaryLabel),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                chosen.main(widget.language),
                                style: WoundText.subhead.copyWith(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: t.onTintFill,
                                ),
                              ),
                              if (chosen.sub(widget.language) case final sub?)
                                Text(sub, style: WoundText.footnote.copyWith(color: t.mutedLabel)),
                            ],
                          ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('siteNotRecorded'),
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                    onPressed: () => Navigator.pop(context, ClinicalLabels.notRecorded),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          ClinicalLabels.answer(ClinicalLabels.notRecorded).main(widget.language),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: WoundText.headline.copyWith(fontSize: 14.5, color: t.label),
                        ),
                        if (ClinicalLabels.answer(ClinicalLabels.notRecorded).sub(widget.language) case final sub?)
                          Text(
                            sub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: WoundText.caption.copyWith(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: t.mutedLabel,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('siteDone'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                    onPressed: _selected == null ? null : () => Navigator.pop(context, _selected),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Done'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      body: WoundBackdrop(
        child: BelowGlassAppBar(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
            children: [
              SegmentedControl<FootView>(
                key: const Key('footView'),
                semanticLabel: 'Foot view',
                segments: const [Segment(FootView.sole, 'Sole'), Segment(FootView.top, 'Top, sides, toe tips')],
                selected: _view,
                onChanged: (v) => setState(() => _view = v),
              ),
              const SizedBox(height: 12),
              // The drawing on its own card, with a hint that names the view, and which side is which under it.
              SurfaceCard(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(Icons.touch_app_outlined, size: 16, color: t.secondaryLabel),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _view == FootView.sole
                                // No left or right: the site codes do not record which foot, so the hint must not name one.
                                ? 'Sole of the foot. Tap where the ulcer is.'
                                : 'Top, sides and toe tips. Tap where the ulcer is.',
                            style: WoundText.footnote.copyWith(color: t.secondaryLabel),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    FootMapCanvas(
                      view: _view,
                      selected: _selected,
                      onSelect: (code) => setState(() => _selected = code),
                    ),
                    const SizedBox(height: 4),
                    // The drawing is a right foot with the big toe on the left, so inner is left and outer right.
                    Padding(
                      key: const Key('footOrientation'),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: DefaultTextStyle(
                        style: WoundText.caption.copyWith(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: t.secondaryLabel,
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: Text('← Inner (big-toe side)')),
                            SizedBox(width: 12),
                            Expanded(child: Text('Outer side →', textAlign: TextAlign.end)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SurfaceCard(
                padding: EdgeInsets.zero,
                // The list rows draw their press feedback on their own Material, over the glass.
                child: Material(
                  type: MaterialType.transparency,
                  child: ExpansionTile(
                    key: const Key('siteList'),
                    tilePadding: const EdgeInsets.symmetric(horizontal: 18),
                    minTileHeight: 56,
                    leading: Icon(Icons.format_list_bulleted_rounded, color: t.tint),
                    iconColor: t.label,
                    collapsedIconColor: t.label,
                    title: Text(
                      'Choose from a list instead',
                      style: WoundText.subhead.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: t.label),
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                    children: [
                      RadioGroup<String>(
                        groupValue: _selected,
                        onChanged: (v) => setState(() {
                          _selected = v;
                          _view = FootMap.region(v!).view;
                        }),
                        child: Column(
                          children: [
                            for (final code in ClinicalLabels.sites.keys) ...[
                              RadioListTile<String>(
                                key: Key('site-$code'),
                                value: code,
                                minTileHeight: 58,
                                title: Text(
                                  ClinicalLabels.site(code).main(widget.language),
                                  style: WoundText.subhead.copyWith(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: t.label,
                                  ),
                                ),
                                subtitle: switch (ClinicalLabels.site(code).sub(widget.language)) {
                                  final sub? => Text(sub, style: WoundText.footnote.copyWith(color: t.secondaryLabel)),
                                  null => null,
                                },
                              ),
                              if (code != ClinicalLabels.sites.keys.last)
                                Container(
                                  height: 1,
                                  margin: const EdgeInsets.symmetric(horizontal: 14),
                                  color: t.separator,
                                ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
