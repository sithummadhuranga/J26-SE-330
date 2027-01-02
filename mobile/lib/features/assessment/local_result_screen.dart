import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/ui/ui.dart' hide SyncStatus;
import '../../core/widgets.dart' show MediaFrame;
import '../measurement/demo/colour_bar.dart';
import 'assessment_view.dart';
import 'local_analysis.dart';

/// The result for a photo with no sticker: the outline, the colour regions and the skin type, with the area marked "Not measured".
/// It says plainly that nothing was corrected, saved or synced, so nobody mistakes it for a full assessment.
class LocalResultScreen extends StatelessWidget {
  const LocalResultScreen({super.key, required this.photoBytes, required this.analysis, required this.onDone});

  final Uint8List photoBytes;
  final LocalAnalysis analysis;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final skin = analysis.fitzpatrickClass;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const GlassAppBar(title: 'Result without a sticker'),
      body: WoundBackdrop(
        child: BelowGlassAppBar(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              // The photo on the neutral grey, never on glass (rule 13).
              MediaFrame(
                aspectRatio: 4 / 3,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: ColoredBox(
                    color: WoundTokens.imageSurface,
                    child: OutlinedPhoto(photo: photoBytes, outline: analysis.outline),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionLabel('Wound area'),
                    Text('Not measured', style: WoundText.metric.copyWith(fontSize: 30, height: 1.15, color: t.label)),
                    const SizedBox(height: 6),
                    Text(
                      'The area in mm² needs the sticker in the photo, because the sticker is the only scale.',
                      style: WoundText.subhead.copyWith(fontSize: 14, color: t.secondaryLabel),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionLabel('Color distribution'),
                    ColourBar(regions: analysis.colourRegions),
                    const SizedBox(height: 8),
                    Text(
                      'These colours are not colour-corrected: without the sticker there is no grey reference. Color clusters represent '
                      'image appearance and are not clinical tissue diagnoses.',
                      style: WoundText.footnote.copyWith(fontSize: 12.5, color: t.secondaryLabel),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SurfaceCard(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                child: KvRow(
                  label: 'Skin tone (estimate)',
                  value: Text(skin == null ? 'not estimated' : 'Fitzpatrick $skin'),
                ),
              ),
              const SizedBox(height: 14),
              const InlineNotice(
                text:
                    'This result is not saved and not synced, and no guideline advice is made from it: the advice needs an area. '
                    'Take the photo again with the sticker beside the wound to save a full assessment.',
              ),
              const SizedBox(height: 18),
              FilledButton(onPressed: onDone, child: const Text('Done')),
            ],
          ),
        ),
      ),
    );
  }
}
