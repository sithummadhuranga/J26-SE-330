import 'package:flutter/material.dart';

import '../theme.dart';
import 'glass.dart';
import 'pressable.dart';

/// The category colours the prototype uses for icon tiles.
enum TileCategory {
  assessments(WoundTokens.categoryTeal),
  patients(WoundTokens.categoryBlue),
  sync(WoundTokens.categorySlate),
  mustard(WoundTokens.categoryMustard);

  const TileCategory(this.color);
  final Color color;
}

/// An icon in a solid rounded square with a white glyph (`.cat`, 30 px, radius 9).
class CategoryTile extends StatelessWidget {
  const CategoryTile({super.key, required this.icon, required this.category, this.size = 30});

  final IconData icon;
  final TileCategory category;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: category.color, borderRadius: BorderRadius.circular(WoundRadii.tile)),
      alignment: Alignment.center,
      child: Icon(icon, size: size * 0.6, color: Colors.white),
    ),
  );
}

/// A 32 px rounded square for list rows (`.tile`, radius 10), holding an icon in a given colour pair.
class RowTile extends StatelessWidget {
  const RowTile({super.key, required this.icon, required this.background, required this.foreground});

  final IconData icon;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(10)),
      alignment: Alignment.center,
      child: Icon(icon, size: 19, color: foreground),
    ),
  );
}

/// A patient avatar: the last two characters of the ID in deep blue on the blue tint (never a name, rule 10).
class PatientAvatar extends StatelessWidget {
  const PatientAvatar({super.key, required this.patientId});

  final String patientId;

  static Color colorFor(String id) {
    final n = int.tryParse(id) ?? 0;
    return WoundTokens.avatars[n % WoundTokens.avatars.length];
  }

  static String shortFor(String id) => id.length <= 2 ? id : id.substring(id.length - 2);

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: 32,
      child: DecoratedBox(
        decoration: BoxDecoration(color: context.tokens.tintFill, shape: BoxShape.circle),
        child: Center(
          child: MediaQuery.withNoTextScaling(
            child: Text(
              shortFor(patientId),
              style: WoundText.chip.copyWith(fontWeight: FontWeight.w700, color: context.tokens.onTintFill),
            ),
          ),
        ),
      ),
    ),
  );
}

/// One of the three Home summary tiles (`.tilecard`): category tile, a big count, a label.
class TileCard extends StatelessWidget {
  const TileCard({
    super.key,
    required this.icon,
    required this.category,
    required this.value,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final TileCategory category;
  final String value;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Pressable(
      onPressed: onPressed,
      semanticLabel: '$label: $value',
      excludeChildSemantics: true,
      child: OuterShadow(
        shadows: t.cardShadow,
        borderRadius: BorderRadius.circular(WoundRadii.m),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: t.card,
            borderRadius: BorderRadius.circular(WoundRadii.m),
            border: Border.all(color: t.cardRim),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CategoryTile(icon: icon, category: category),
              const SizedBox(height: 8),
              Text(value, style: WoundText.tileNumber.copyWith(color: t.label)),
              const SizedBox(height: 8),
              Text(label, style: WoundText.footnote.copyWith(color: t.secondaryLabel)),
            ],
          ),
        ),
      ),
    );
  }
}
