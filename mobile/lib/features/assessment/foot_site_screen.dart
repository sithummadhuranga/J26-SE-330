import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'clinical_labels.dart';
import 'foot_map.dart';

/// Choosing the ulcer site on a drawing of the foot. A tap highlights the region and names it in English and the second
/// language; Done returns its code. "Not recorded" and a plain list stay available, so the drawing is never the only way.
class FootSiteScreen extends StatefulWidget {
  const FootSiteScreen({super.key, this.initial, this.language = SecondLanguage.sinhala});

  final String? initial;
  final SecondLanguage language;

  /// Opens the screen; the chosen code, or null when closed without Done.
  static Future<String?> pick(BuildContext context, {String? initial, SecondLanguage language = SecondLanguage.sinhala}) =>
      Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => FootSiteScreen(initial: initial, language: language)),
      );

  @override
  State<FootSiteScreen> createState() => _FootSiteScreenState();
}

class _FootSiteScreenState extends State<FootSiteScreen> {
  late String? _selected = widget.initial == ClinicalLabels.notRecorded ? null : widget.initial;
  late FootView _view = _selected == null ? FootView.sole : FootMap.region(_selected!).view;

  @override
  Widget build(BuildContext context) {
    final chosen = _selected == null ? null : ClinicalLabels.site(_selected!);
    return Scaffold(
      appBar: AppBar(title: const Text('Ulcer site')),
      // The chosen site and Done stay in reach at the bottom, so the nurse sees the answer and finishes without scrolling.
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
          decoration: const BoxDecoration(
            color: WoundColors.surface,
            border: Border(top: BorderSide(color: WoundColors.borderStrong)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The choice in words: in the accent colour once chosen, so it reads as an answer and not a hint.
              AnimatedContainer(
                key: const Key('chosenSite'),
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: chosen == null ? WoundColors.surfaceAlt : WoundColors.accentSoft,
                  borderRadius: BorderRadius.circular(WoundRadii.m),
                  border: Border.all(color: chosen == null ? WoundColors.borderStrong : WoundColors.accent, width: 1.5),
                ),
                child: Row(
                  children: [
                    Icon(
                      chosen == null ? Icons.add_location_alt_outlined : Icons.location_on_rounded,
                      color: chosen == null ? WoundColors.textTertiary : WoundColors.accentDark,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: chosen == null
                          ? Text('No site chosen yet', style: Theme.of(context).textTheme.bodyMedium)
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(chosen.en, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: WoundColors.accentDark)),
                                Text(chosen.second(widget.language), style: const TextStyle(fontSize: 12.5, color: WoundColors.textSecondary)),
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
                      onPressed: () => Navigator.pop(context, ClinicalLabels.notRecorded),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Not recorded', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                          Text(
                            ClinicalLabels.answer(ClinicalLabels.notRecorded).second(widget.language),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('siteDone'),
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
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          SegmentedButton<FootView>(
            key: const Key('footView'),
            segments: const [
              ButtonSegment(value: FootView.sole, label: Text('Sole'), icon: Icon(Icons.do_not_step_rounded)),
              ButtonSegment(value: FootView.top, label: Text('Top, sides, toe tips'), icon: Icon(Icons.swap_vert_rounded)),
            ],
            selected: {_view},
            onSelectionChanged: (v) => setState(() => _view = v.first),
          ),
          const SizedBox(height: 12),
          // The drawing on its own card, with a hint that names the view and which way the foot faces.
          WoundCard(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(Icons.touch_app_outlined, size: 16, color: WoundColors.textTertiary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _view == FootView.sole
                            // No left or right: the site codes do not record which foot, so the hint must not name one.
                            ? 'Sole of the foot. Tap where the ulcer is.'
                            : 'Top, sides and toe tips. Tap where the ulcer is.',
                        style: const TextStyle(fontSize: 12, color: WoundColors.textSecondary),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                FootMapCanvas(view: _view, selected: _selected, onSelect: (code) => setState(() => _selected = code)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const SizedBox(height: 6),
          ExpansionTile(
            key: const Key('siteList'),
            tilePadding: EdgeInsets.zero,
            title: const Text('Choose from a list instead'),
            children: [
              RadioGroup<String>(
                groupValue: _selected,
                onChanged: (v) => setState(() {
                  _selected = v;
                  _view = FootMap.region(v!).view;
                }),
                child: Column(
                  children: [
                    for (final code in ClinicalLabels.sites.keys)
                      RadioListTile<String>(
                        key: Key('site-$code'),
                        dense: true,
                        value: code,
                        title: Text(ClinicalLabels.site(code).en),
                        subtitle: Text(ClinicalLabels.site(code).second(widget.language)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
