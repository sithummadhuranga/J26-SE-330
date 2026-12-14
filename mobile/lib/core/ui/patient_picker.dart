import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'buttons.dart';
import 'icons.dart';
import 'pressable.dart';
import 'segmented.dart';
import 'sheets.dart';
import 'states.dart';
import 'surfaces.dart';
import 'tiles.dart';

/// A patient as the picker shows it. Facility ID only, never a name (hard rule 8).
@immutable
class PickerPatient {
  const PickerPatient({required this.id, required this.ward, required this.site, this.lastSeen});

  final String id;
  final String ward;
  final String site;

  /// "today", "yesterday" or a short date, when the patient has an earlier assessment.
  final String? lastSeen;

  String get subtitle => '$ward · $site${lastSeen == null ? '' : ' · Seen $lastSeen'}';
}

/// Facility ID rules: digits only, at least 3, unique. Returns the message to show, or null when the ID is fine.
String? validateFacilityId(String id, Iterable<String> existingIds) {
  final v = id.trim();
  if (v.isEmpty) return 'Enter the patient’s facility ID.';
  if (!RegExp(r'^\d+$').hasMatch(v)) return 'Use digits only.';
  if (v.length < 3) return 'Facility IDs have at least 3 digits.';
  if (existingIds.contains(v)) return 'Patient $v already exists. Go back and search to select them.';
  return null;
}

/// Facility ID input: digits only, at most 8 (as the prototype).
final facilityIdFormatters = <TextInputFormatter>[
  FilteringTextInputFormatter.digitsOnly,
  LengthLimitingTextInputFormatter(8),
];

/// The "Choose patient" sheet body. Built for long daily lists: search by ID, ward or wound site; ward filter
/// chips; a "Recent" list; at most [limit] rows, then "Showing 25 of N".
///
/// Filtering here is local. In production the search runs on the server and results are cached for offline use;
/// pass the cached list as [patients].
class PatientPicker extends StatefulWidget {
  const PatientPicker({
    super.key,
    required this.patients,
    required this.onSelect,
    required this.onAddNew,
    this.recentIds = const [],
    this.selectedId,
    this.onBack,
    this.limit = 25,
  });

  final List<PickerPatient> patients;
  final ValueChanged<PickerPatient> onSelect;

  /// Opens the add-patient form. Gets the typed ID when the search was all digits and matched nobody.
  final ValueChanged<String?> onAddNew;

  /// Most recently assessed first. Up to four are shown when there is no search or filter.
  final List<String> recentIds;
  final String? selectedId;
  final VoidCallback? onBack;
  final int limit;

  @override
  State<PatientPicker> createState() => _PatientPickerState();
}

class _PatientPickerState extends State<PatientPicker> {
  final _search = TextEditingController();
  String? _ward; // null = all wards

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final q = _search.text.trim().toLowerCase();
    final wards = widget.patients.map((p) => p.ward).where((w) => w != 'No ward').toSet().toList()..sort();
    final byId = {for (final p in widget.patients) p.id: p};

    final filtered =
        widget.patients
            .where((p) => _ward == null || p.ward == _ward)
            .where((p) => q.isEmpty || '${p.id} ${p.ward} ${p.site}'.toLowerCase().contains(q))
            .toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    final shown = filtered.take(widget.limit).toList();
    final recent = q.isEmpty && _ward == null
        ? widget.recentIds.take(4).map((id) => byId[id]).whereType<PickerPatient>().toList()
        : const <PickerPatient>[];
    final listLabel = '${q.isNotEmpty ? 'Results' : _ward ?? 'All patients'} · ${filtered.length}';
    final typedId = RegExp(r'^\d+$').hasMatch(_search.text.trim()) && filtered.isEmpty ? _search.text.trim() : null;
    final addText = typedId != null ? 'Add patient $typedId' : 'Add new patient';

    Widget row(PickerPatient p) => ListRow(
      title: 'Patient ${p.id}',
      subtitle: p.subtitle,
      titleStyle: WoundText.numeric(WoundText.body).copyWith(color: t.label, fontWeight: FontWeight.w600),
      leading: PatientAvatar(patientId: p.id),
      trailing: p.id == widget.selectedId ? Icon(WoundIcons.check, size: 18, color: t.tint) : null,
      selected: p.id == widget.selectedId,
      semanticLabel: 'Patient ${p.id}, ${p.subtitle}',
      onPressed: () => widget.onSelect(p),
    );

    return Column(
      children: [
        SheetHeader(
          title: 'Choose patient',
          leading: widget.onBack == null
              ? null
              : SheetCloseButton(back: true, label: 'Back to new assessment', onPressed: widget.onBack),
          trailing: RoundIconButton(
            icon: WoundIcons.plus,
            semanticLabel: 'Add new patient',
            glass: false,
            background: t.tintFill,
            foreground: t.tint,
            onPressed: () => widget.onAddNew(typedId),
          ),
        ),
        Expanded(
          child: ListView(
            // No side padding: the ward chips run edge to edge; everything else gets 16 px.
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 20),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      textField: true,
                      label: 'Search patients',
                      child: TextField(
                        controller: _search,
                        textInputAction: TextInputAction.search,
                        autocorrect: false,
                        style: WoundText.body.copyWith(color: t.label),
                        decoration: InputDecoration(
                          hintText: 'Search ID, ward or wound site',
                          prefixIcon: Icon(WoundIcons.search, size: 18, color: t.secondaryLabel),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(WoundRadii.pill),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(WoundRadii.pill),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(WoundRadii.pill),
                            borderSide: BorderSide(color: t.tint, width: 2),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_search.text.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    WoundButton(
                      label: 'Clear',
                      variant: ButtonVariant.plain,
                      size: ButtonSize.medium,
                      onPressed: _search.clear,
                    ),
                  ],
                ],
              ),
              ),
              const SizedBox(height: 14),
              FilterChipRow<String?>(
                semanticLabel: 'Filter by ward',
                options: [const Segment<String?>(null, 'All wards'), for (final w in wards) Segment<String?>(w, w)],
                selected: _ward,
                onChanged: (w) => setState(() => _ward = w),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
              _AddRow(text: addText, onPressed: () => widget.onAddNew(typedId)),
              if (recent.isNotEmpty) ...[
                const SizedBox(height: 14),
                const SectionLabel('Recent'),
                GroupedList(inset: RowInset.tile, children: [for (final p in recent) row(p)]),
              ],
              if (shown.isNotEmpty) ...[
                const SizedBox(height: 14),
                SectionLabel(listLabel),
                GroupedList(inset: RowInset.tile, children: [for (final p in shown) row(p)]),
                if (filtered.length > widget.limit)
                  SectionFooter(
                    'Showing ${widget.limit} of ${filtered.length}. Search by ID or filter by ward to narrow it down.',
                  ),
              ],
              if (filtered.isEmpty && q.isNotEmpty) ...[
                const SizedBox(height: 14),
                StateCard.empty(
                  flat: true,
                  icon: WoundIcons.search,
                  title: 'No patient matches “${_search.text.trim()}”',
                  body: 'Check the ID or ward, or add them as a new patient.',
                  actionLabel: addText,
                  onAction: () => widget.onAddNew(typedId),
                ),
              ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AddRow extends StatelessWidget {
  const _AddRow({required this.text, required this.onPressed});

  final String text;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Pressable(
      onPressed: onPressed,
      semanticLabel: '$text. Create a record and select it.',
      excludeChildSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: t.fill, borderRadius: BorderRadius.circular(WoundRadii.m)),
        child: Row(
          children: [
            RowTile(icon: WoundIcons.plus, background: t.tintFill, foreground: t.tint),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text, style: WoundText.body.copyWith(color: t.tint, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text('Create a record and select it', style: WoundText.footnote.copyWith(color: t.secondaryLabel)),
                ],
              ),
            ),
            Icon(WoundIcons.chevronRight, size: 18, color: t.tertiaryLabel),
          ],
        ),
      ),
    );
  }
}
