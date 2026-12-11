import 'package:flutter/material.dart';

// Blue glass design (WoundAI-blue-glass-UI, DESIGN_SYSTEM.md). Values are the canvas's own; the CSS rule or
// design-system section each one comes from is noted beside it so the two can be compared.

/// Legacy light-mode palette, mapped onto the blue glass colours so screens that are not rebuilt yet already match.
/// Each screen moves to [WoundTokens] (through `context.tokens`) when it is redesigned. Do not use these in new code.
abstract final class WoundColors {
  static const accent = Color(0xFF2F5E9E); // clinical blue
  static const accentDark = Color(0xFF1E3F70); // deep blue
  static const accentSoft = Color(0xFFE3ECF8); // blue tint
  static const accent2 = Color(0xFF2F5E9E);
  static const bg = Color(0xFFEEF2F8); // page ground
  static const surface = Color(0xFFFFFFFF);
  static const surfaceAlt = Color(0xFFF3F5F8); // read-only inputs (`.inp[readonly]`)
  static const surfaceSunken = Color(0xFFE4E9F1);
  static const border = Color(0xFFEEF1F5); // divider
  static const borderStrong = Color(0xFFD7DEE8); // inputs, outline buttons
  static const text = Color(0xFF111827); // ink
  static const textSecondary = Color(0xFF5B6472);
  static const textTertiary = Color(0xFF5B6472); // the design has no lighter text colour that passes AA
  static const success = Color(0xFF16602A);
  static const successSoft = Color(0xFFE4F2E8);
  static const warning = Color(0xFF8A3B00);
  static const warningSoft = Color(0xFFFDEEDC);
  static const error = Color(0xFFA50D26);
  static const errorSoft = Color(0xFFFCE4E7);
  static const amber = Color(0xFFC9A64A); // second color region in the distribution bar
}

/// Corner radii (DESIGN_SYSTEM §5).
abstract final class WoundRadii {
  /// Category tile (30 px square).
  static const tile = 9.0;

  /// Thumbnails, image surface, progress steps.
  static const s = 16.0;

  /// Cards and grouped lists.
  static const m = 24.0;

  /// The New Assessment hero card.
  static const l = 28.0;

  /// Sheets (top corners only).
  static const sheet = 30.0;

  /// Centred dialogs.
  static const dialog = 28.0;

  /// Notices.
  static const notice = 18.0;

  /// Text fields and clinical choices.
  static const field = 16.0;

  /// Badges and citation chips.
  static const chip = 14.0;

  /// Buttons, segmented controls, search, tab bar.
  static const pill = 999.0;
}

/// Durations and curves. Button press scale 0.98; progress 0.4 s; spinners 1 s linear (§8). No overshoot.
abstract final class WoundMotion {
  static const short = Duration(milliseconds: 200);
  static const medium = Duration(milliseconds: 300);
  static const long = Duration(milliseconds: 420);
  static const spring = Cubic(0.32, 0.72, 0, 1);
  static const ease = Cubic(0.2, 0.8, 0.2, 1);
}

/// Legacy shadows for screens not rebuilt yet. New code reads `tokens.cardShadow`.
abstract final class WoundShadows {
  static const card = [BoxShadow(color: Color(0x731E3F70), blurRadius: 34, offset: Offset(0, 14), spreadRadius: -22)];
  static const raised = [BoxShadow(color: Color(0x8C2F5E9E), blurRadius: 34, offset: Offset(0, 18), spreadRadius: -20)];

  /// No glows in this style. Kept so un-rebuilt screens still compile.
  static const accent = card;
}

/// Inter character variants used everywhere: cv05 (lower-case l with tail), cv08 (upper-case I with serifs),
/// cv11 (single-storey a). Numbers add tabular figures so IDs and measurements line up.
abstract final class WoundFontFeatures {
  static const text = [FontFeature('cv05'), FontFeature('cv08'), FontFeature('cv11')];
  static const numbers = [FontFeature.tabularFigures(), FontFeature('cv05'), FontFeature('cv08')];
}

/// Sinhala and Tamil glyphs fall back to Noto when Inter has none. Android ships both Noto fonts, so they are not
/// bundled; the platform's fallback finds them.
const woundFontFallback = ['Noto Sans Sinhala', 'Noto Sans Tamil'];

/// The light behind the glass (§2): four soft colour spots on the page ground. The design blurs four circles by
/// 80 px; here each is a radial gradient, which looks the same and costs nothing to draw. The design's spots are
/// fainter at the centre here so secondary text written straight on the page keeps 4.5:1 (rule 16); the
/// theme test checks this against the strongest spot.
@immutable
class BackdropSpot {
  const BackdropSpot({required this.color, required this.diameter, required this.anchor, required this.offset});

  /// The colour at the centre, at its strongest.
  final Color color;
  final double diameter;

  /// Which corner of the page the spot is placed from, and how far from it (the design's left/top/right/bottom).
  final Alignment anchor;
  final Offset offset;
}

/// Every colour the redesigned screens use. Read it with `context.tokens`.
@immutable
class WoundTokens extends ThemeExtension<WoundTokens> {
  const WoundTokens({
    required this.label,
    required this.secondaryLabel,
    required this.tertiaryLabel,
    required this.mutedLabel,
    required this.separator,
    required this.outline,
    required this.background,
    required this.groupedBackground,
    required this.cell,
    required this.cellSecondary,
    required this.cellBorder,
    required this.card,
    required this.cardRim,
    required this.notice,
    required this.noticeRim,
    required this.fill,
    required this.fillStrong,
    required this.primary,
    required this.onPrimary,
    required this.brand,
    required this.onBrand,
    required this.tint,
    required this.onTint,
    required this.tintFill,
    required this.onTintFill,
    required this.destructive,
    required this.destructiveFill,
    required this.onDestructive,
    required this.error,
    required this.warning,
    required this.warningFill,
    required this.warningNotice,
    required this.warningNoticeRim,
    required this.success,
    required this.successFill,
    required this.info,
    required this.infoFill,
    required this.neutral,
    required this.neutralFill,
    required this.focus,
    required this.glass,
    required this.glassStrong,
    required this.bar,
    required this.dock,
    required this.onDock,
    required this.scrim,
    required this.band,
    required this.bandGridMinor,
    required this.bandGridMajor,
    required this.showGridPattern,
    required this.backdrop,
    required this.cardShadow,
    required this.raisedCardShadow,
    required this.glassShadow,
  });

  /// Main text (ink), secondary text and hints, decoration only (chevrons), and the muted body of notices and
  /// field labels (`.lbl`, `.note`).
  final Color label;
  final Color secondaryLabel;
  final Color tertiaryLabel;
  final Color mutedLabel;

  /// Hairlines inside cards (`.hr`) and the border of inputs and outline buttons (`.inp`, `.out`).
  final Color separator;
  final Color outline;

  /// Page ground. Both names are kept so the components written for the earlier theme still read.
  final Color background;
  final Color groupedBackground;

  /// Solid white: inputs, dialogs, anything that must not be see-through.
  final Color cell;
  final Color cellSecondary;

  /// A visible rim on solid cells under increased contrast; transparent otherwise.
  final Color cellBorder;

  /// Glass card (`.card`) and its rim; glass notice (`.note`) and its rim.
  final Color card;
  final Color cardRim;
  final Color notice;
  final Color noticeRim;

  /// Neutral fills: pressed rows, skeletons, tracks.
  final Color fill;
  final Color fillStrong;

  /// Ink: primary buttons, the selected segment and choice, the toast (`.pri`, `.sg.on`).
  final Color primary;
  final Color onPrimary;

  /// Dusty blue: the New Assessment hero, the camera button, the logo dot. Ink on it.
  final Color brand;
  final Color onBrand;

  /// Clinical blue: links, ghost buttons, focus, notice icons, progress (`.gh`).
  final Color tint;
  final Color onTint;

  /// Blue tint and the deep blue text on it: tint buttons, chips, avatars, the info badge (`.tint`, `.chip`, `.ba`).
  final Color tintFill;
  final Color onTintFill;

  /// Red: destructive actions only, inside a confirmation sheet (rule 14). Field errors use [error].
  final Color destructive;
  final Color destructiveFill;
  final Color onDestructive;
  final Color error;

  /// Orange text on its fill (badges); the orange glass notice and its rim (`.nw`).
  final Color warning;
  final Color warningFill;
  final Color warningNotice;
  final Color warningNoticeRim;

  /// Green: completed, synced.
  final Color success;
  final Color successFill;

  /// Blue information.
  final Color info;
  final Color infoFill;

  /// Grey badge (`.bn`): replaced by edit, IDs.
  final Color neutral;
  final Color neutralFill;

  final Color focus;

  /// Light glass for pills and round icon buttons (`.glass`, `.out`), and the stronger glass of sheets (`.sheet`).
  final Color glass;
  final Color glassStrong;

  /// The sticky app bar's glass.
  final Color bar;

  /// The dark glass tab bar and its unselected icons.
  final Color dock;
  final Color onDock;

  /// Dim behind sheets (`.ovl`).
  final Color scrim;

  /// Solid header band. The blue glass screens have no band; kept for the components that still draw one.
  final Color band;
  final Color bandGridMinor;
  final Color bandGridMajor;
  final bool showGridPattern;

  /// The colour spots behind the glass. Empty under increased contrast, where the page is plain.
  final List<BackdropSpot> backdrop;

  /// Card drop shadow; the hero and floating controls; the tab bar.
  final List<BoxShadow> cardShadow;
  final List<BoxShadow> raisedCardShadow;
  final List<BoxShadow> glassShadow;

  // Theme-independent colours.

  /// Text and icons on the band.
  static const onBand = Color(0xFFFFFFFF);

  /// Category tiles (white glyph).
  static const categoryTeal = Color(0xFF0C6D5E);
  static const categoryBlue = Color(0xFF2C5FA0);
  static const categoryMustard = Color(0xFF8A6400);
  static const categoryClay = Color(0xFF9A4B32);
  static const categorySlate = Color(0xFF4A5A6A);
  static const avatars = [categoryTeal, categoryBlue, categoryMustard, categoryClay, categorySlate];

  /// Neutral grey behind every wound image and thumbnail, in every theme. Never glass, never brand colour (rule 13).
  static const imageSurface = Color(0xFF767676);

  /// Default tissue colours, used only when an assessment has no measured colour of its own.
  static const granulation = Color(0xFFA8323A);
  static const slough = Color(0xFFC9A64A);
  static const necrotic = Color(0xFF2B1D17);

  /// Capture screen (always dark).
  static const captureReady = Color(0xFF32D74B);
  static const onCaptureReady = Color(0xFF002B0C);
  static const captureWaiting = Color(0xFFFFB340);
  static const onCaptureWaiting = Color(0xFF2B1700);

  /// Press feedback: scale 0.98 (§8), a slight dim.
  static const pressedOpacity = 0.72;
  static const pressedScale = 0.98;

  /// Hairline width for card rims.
  static const hairline = 0.5;

  static const light = WoundTokens(
    label: Color(0xFF111827),
    secondaryLabel: Color(0xFF5B6472),
    tertiaryLabel: Color(0xFF6B7380),
    mutedLabel: Color(0xFF374151),
    separator: Color(0xFFEEF1F5),
    outline: Color(0xFFD7DEE8),
    background: Color(0xFFEEF2F8),
    groupedBackground: Color(0xFFEEF2F8),
    cell: Color(0xFFFFFFFF),
    cellSecondary: Color(0xFFF3F5F8),
    cellBorder: Color(0x00FFFFFF),
    card: Color(0xA8FFFFFF), // white 66 %
    cardRim: Color(0xD9FFFFFF), // white 85 %
    notice: Color(0x8CFFFFFF), // white 55 %
    noticeRim: Color(0xCCFFFFFF), // white 80 %
    fill: Color(0x141E3F70),
    fillStrong: Color(0x291E3F70),
    primary: Color(0xFF111827),
    onPrimary: Color(0xFFFFFFFF),
    brand: Color(0xFF7FA2D4),
    onBrand: Color(0xFF111827),
    tint: Color(0xFF2F5E9E),
    onTint: Color(0xFFFFFFFF),
    tintFill: Color(0xFFE3ECF8),
    onTintFill: Color(0xFF1E3F70),
    destructive: Color(0xFFC8102E),
    destructiveFill: Color(0xFFFCE4E7),
    onDestructive: Color(0xFFFFFFFF),
    error: Color(0xFFB00020),
    warning: Color(0xFF8A3B00),
    warningFill: Color(0xFFFDEEDC),
    warningNotice: Color(0xD1FFF1E3), // rgba(255,241,227,.82)
    warningNoticeRim: Color(0x99F3B877), // rgba(243,184,119,.6)
    success: Color(0xFF16602A),
    successFill: Color(0xFFE4F2E8),
    info: Color(0xFF2F5E9E),
    infoFill: Color(0xFFE3ECF8),
    neutral: Color(0xFF374151),
    neutralFill: Color(0xFFEDEFF2),
    focus: Color(0xFF2F5E9E),
    glass: Color(0xB8FFFFFF), // white 72 %
    glassStrong: Color(0xDBF6F8FC), // rgba(246,248,252,.86)
    bar: Color(0x8CEEF2F8), // rgba(238,242,248,.55)
    dock: Color(0xD6111827), // ink 84 %
    onDock: Color(0xFFC9D1DC),
    scrim: Color(0x52111827), // rgba(17,24,39,.32)
    band: Color(0xFF1E3F70),
    bandGridMinor: Color(0x0BFFFFFF),
    bandGridMajor: Color(0x17FFFFFF),
    showGridPattern: true,
    backdrop: [
      BackdropSpot(color: Color(0x387FA2D4), diameter: 420, anchor: Alignment.topLeft, offset: Offset(-170, -60)),
      BackdropSpot(color: Color(0x4DC4B5FD), diameter: 360, anchor: Alignment.topRight, offset: Offset(-170, 300)),
      BackdropSpot(color: Color(0x42A9C8F2), diameter: 380, anchor: Alignment.bottomLeft, offset: Offset(-120, -120)),
      BackdropSpot(color: Color(0x59FFD6BA), diameter: 260, anchor: Alignment.bottomRight, offset: Offset(-80, 160)),
    ],
    cardShadow: [BoxShadow(color: Color(0x731E3F70), blurRadius: 34, offset: Offset(0, 14), spreadRadius: -22)],
    raisedCardShadow: [BoxShadow(color: Color(0xCC2F5E9E), blurRadius: 28, offset: Offset(0, 14), spreadRadius: -12)],
    glassShadow: [BoxShadow(color: Color(0x99111827), blurRadius: 32, offset: Offset(0, 16), spreadRadius: -14)],
  );

  /// Not switched on yet (main.dart): the design has no dark version. Kept readable so the components can be
  /// checked in it.
  static const dark = WoundTokens(
    label: Color(0xFFF5F7F8),
    secondaryLabel: Color(0xFFA9AEB3),
    tertiaryLabel: Color(0xFF8B9095),
    mutedLabel: Color(0xFFD1D5DB),
    separator: Color(0x52788086),
    outline: Color(0x66788086),
    background: Color(0xFF000000),
    groupedBackground: Color(0xFF050809),
    cell: Color(0xFF121618),
    cellSecondary: Color(0xFF1A1F22),
    cellBorder: Color(0x00FFFFFF),
    card: Color(0xE0121618),
    cardRim: Color(0x1FFFFFFF),
    notice: Color(0xD91A1F22),
    noticeRim: Color(0x1FFFFFFF),
    fill: Color(0x29828C94),
    fillStrong: Color(0x47828C94),
    primary: Color(0xFFF3F4F6),
    onPrimary: Color(0xFF111827),
    brand: Color(0xFF7FA2D4),
    onBrand: Color(0xFF111827),
    tint: Color(0xFF8DB3E8),
    onTint: Color(0xFF0B1A2E),
    tintFill: Color(0x298DB3E8),
    onTintFill: Color(0xFFCFE0F7),
    destructive: Color(0xFFFF6961),
    destructiveFill: Color(0x29FF6961),
    onDestructive: Color(0xFF2A0002),
    error: Color(0xFFFF8A84),
    warning: Color(0xFFFFB340),
    warningFill: Color(0x26FFB340),
    warningNotice: Color(0x33FFB340),
    warningNoticeRim: Color(0x66FFB340),
    success: Color(0xFF32D74B),
    successFill: Color(0x2632D74B),
    info: Color(0xFF64AEFF),
    infoFill: Color(0x2664AEFF),
    neutral: Color(0xFFD1D5DB),
    neutralFill: Color(0x29828C94),
    focus: Color(0xFF8DB3E8),
    glass: Color(0xD11C1E20),
    glassStrong: Color(0xF01C1E20),
    bar: Color(0xD1050809),
    dock: Color(0xE01C1E20),
    onDock: Color(0xFFA9AEB3),
    scrim: Color(0x8C000000),
    band: Color(0xFF1E3F70),
    bandGridMinor: Color(0x0BFFFFFF),
    bandGridMajor: Color(0x17FFFFFF),
    showGridPattern: true,
    backdrop: [],
    cardShadow: [BoxShadow(color: Color(0x12FFFFFF), spreadRadius: 0.5)],
    raisedCardShadow: [BoxShadow(color: Color(0x12FFFFFF), spreadRadius: 0.5)],
    glassShadow: [BoxShadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 2))],
  );

  /// Increased contrast: darker secondary text, firmer separators, every glass surface opaque with a visible rim,
  /// no colour spots behind the page and no grid pattern.
  static final lightHighContrast = light.copyWith(
    secondaryLabel: const Color(0xFF3F4753),
    tertiaryLabel: const Color(0xFF4B5563),
    mutedLabel: const Color(0xFF1F2937),
    separator: const Color(0x99282C30),
    outline: const Color(0xFF6B7380),
    cellBorder: const Color(0x73282C30),
    card: const Color(0xFFFFFFFF),
    cardRim: const Color(0x73282C30),
    notice: const Color(0xFFFFFFFF),
    noticeRim: const Color(0x73282C30),
    fill: const Color(0x2E1E3F70),
    fillStrong: const Color(0x521E3F70),
    tint: const Color(0xFF1E3F70),
    destructive: const Color(0xFFA50D26),
    error: const Color(0xFF8E001A),
    warning: const Color(0xFF6E2F00),
    warningNotice: const Color(0xFFFFF1E3),
    warningNoticeRim: const Color(0xFF8A3B00),
    success: const Color(0xFF0F4A20),
    info: const Color(0xFF1E3F70),
    focus: const Color(0xFF1E3F70),
    glass: const Color(0xFFFFFFFF),
    glassStrong: const Color(0xFFFFFFFF),
    bar: const Color(0xFFEEF2F8),
    dock: const Color(0xFF111827),
    onDock: const Color(0xFFFFFFFF),
    showGridPattern: false,
    backdrop: const [],
  );

  static final darkHighContrast = dark.copyWith(
    secondaryLabel: const Color(0xFFD8DCDF),
    tertiaryLabel: const Color(0xFFB5BABE),
    separator: const Color(0x99C8CED2),
    outline: const Color(0xFFB5BABE),
    cellBorder: const Color(0x80C8CED2),
    card: const Color(0xFF121618),
    cardRim: const Color(0x80C8CED2),
    notice: const Color(0xFF1A1F22),
    noticeRim: const Color(0x80C8CED2),
    fill: const Color(0x66828C94),
    fillStrong: const Color(0x8C828C94),
    tint: const Color(0xFFB5D0F5),
    onTint: const Color(0xFF001A33),
    destructive: const Color(0xFFFF8A84),
    warning: const Color(0xFFFFC766),
    success: const Color(0xFF5BE07D),
    info: const Color(0xFF93C6FF),
    focus: const Color(0xFFB5D0F5),
    glass: const Color(0xFF0B0E10),
    glassStrong: const Color(0xFF0B0E10),
    bar: const Color(0xFF050809),
    dock: const Color(0xFF0B0E10),
    onDock: const Color(0xFFFFFFFF),
    showGridPattern: false,
  );

  @override
  WoundTokens copyWith({
    Color? label,
    Color? secondaryLabel,
    Color? tertiaryLabel,
    Color? mutedLabel,
    Color? separator,
    Color? outline,
    Color? background,
    Color? groupedBackground,
    Color? cell,
    Color? cellSecondary,
    Color? cellBorder,
    Color? card,
    Color? cardRim,
    Color? notice,
    Color? noticeRim,
    Color? fill,
    Color? fillStrong,
    Color? primary,
    Color? onPrimary,
    Color? brand,
    Color? onBrand,
    Color? tint,
    Color? onTint,
    Color? tintFill,
    Color? onTintFill,
    Color? destructive,
    Color? destructiveFill,
    Color? onDestructive,
    Color? error,
    Color? warning,
    Color? warningFill,
    Color? warningNotice,
    Color? warningNoticeRim,
    Color? success,
    Color? successFill,
    Color? info,
    Color? infoFill,
    Color? neutral,
    Color? neutralFill,
    Color? focus,
    Color? glass,
    Color? glassStrong,
    Color? bar,
    Color? dock,
    Color? onDock,
    Color? scrim,
    Color? band,
    Color? bandGridMinor,
    Color? bandGridMajor,
    bool? showGridPattern,
    List<BackdropSpot>? backdrop,
    List<BoxShadow>? cardShadow,
    List<BoxShadow>? raisedCardShadow,
    List<BoxShadow>? glassShadow,
  }) => WoundTokens(
    label: label ?? this.label,
    secondaryLabel: secondaryLabel ?? this.secondaryLabel,
    tertiaryLabel: tertiaryLabel ?? this.tertiaryLabel,
    mutedLabel: mutedLabel ?? this.mutedLabel,
    separator: separator ?? this.separator,
    outline: outline ?? this.outline,
    background: background ?? this.background,
    groupedBackground: groupedBackground ?? this.groupedBackground,
    cell: cell ?? this.cell,
    cellSecondary: cellSecondary ?? this.cellSecondary,
    cellBorder: cellBorder ?? this.cellBorder,
    card: card ?? this.card,
    cardRim: cardRim ?? this.cardRim,
    notice: notice ?? this.notice,
    noticeRim: noticeRim ?? this.noticeRim,
    fill: fill ?? this.fill,
    fillStrong: fillStrong ?? this.fillStrong,
    primary: primary ?? this.primary,
    onPrimary: onPrimary ?? this.onPrimary,
    brand: brand ?? this.brand,
    onBrand: onBrand ?? this.onBrand,
    tint: tint ?? this.tint,
    onTint: onTint ?? this.onTint,
    tintFill: tintFill ?? this.tintFill,
    onTintFill: onTintFill ?? this.onTintFill,
    destructive: destructive ?? this.destructive,
    destructiveFill: destructiveFill ?? this.destructiveFill,
    onDestructive: onDestructive ?? this.onDestructive,
    error: error ?? this.error,
    warning: warning ?? this.warning,
    warningFill: warningFill ?? this.warningFill,
    warningNotice: warningNotice ?? this.warningNotice,
    warningNoticeRim: warningNoticeRim ?? this.warningNoticeRim,
    success: success ?? this.success,
    successFill: successFill ?? this.successFill,
    info: info ?? this.info,
    infoFill: infoFill ?? this.infoFill,
    neutral: neutral ?? this.neutral,
    neutralFill: neutralFill ?? this.neutralFill,
    focus: focus ?? this.focus,
    glass: glass ?? this.glass,
    glassStrong: glassStrong ?? this.glassStrong,
    bar: bar ?? this.bar,
    dock: dock ?? this.dock,
    onDock: onDock ?? this.onDock,
    scrim: scrim ?? this.scrim,
    band: band ?? this.band,
    bandGridMinor: bandGridMinor ?? this.bandGridMinor,
    bandGridMajor: bandGridMajor ?? this.bandGridMajor,
    showGridPattern: showGridPattern ?? this.showGridPattern,
    backdrop: backdrop ?? this.backdrop,
    cardShadow: cardShadow ?? this.cardShadow,
    raisedCardShadow: raisedCardShadow ?? this.raisedCardShadow,
    glassShadow: glassShadow ?? this.glassShadow,
  );

  @override
  WoundTokens lerp(covariant WoundTokens? other, double t) {
    // At the ends of a theme animation the result is one of the two themes, unchanged.
    if (other == null || t <= 0) return this;
    if (t >= 1) return other;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    List<BoxShadow> s(List<BoxShadow> a, List<BoxShadow> b) => BoxShadow.lerpList(a, b, t) ?? b;
    return WoundTokens(
      label: c(label, other.label),
      secondaryLabel: c(secondaryLabel, other.secondaryLabel),
      tertiaryLabel: c(tertiaryLabel, other.tertiaryLabel),
      mutedLabel: c(mutedLabel, other.mutedLabel),
      separator: c(separator, other.separator),
      outline: c(outline, other.outline),
      background: c(background, other.background),
      groupedBackground: c(groupedBackground, other.groupedBackground),
      cell: c(cell, other.cell),
      cellSecondary: c(cellSecondary, other.cellSecondary),
      cellBorder: c(cellBorder, other.cellBorder),
      card: c(card, other.card),
      cardRim: c(cardRim, other.cardRim),
      notice: c(notice, other.notice),
      noticeRim: c(noticeRim, other.noticeRim),
      fill: c(fill, other.fill),
      fillStrong: c(fillStrong, other.fillStrong),
      primary: c(primary, other.primary),
      onPrimary: c(onPrimary, other.onPrimary),
      brand: c(brand, other.brand),
      onBrand: c(onBrand, other.onBrand),
      tint: c(tint, other.tint),
      onTint: c(onTint, other.onTint),
      tintFill: c(tintFill, other.tintFill),
      onTintFill: c(onTintFill, other.onTintFill),
      destructive: c(destructive, other.destructive),
      destructiveFill: c(destructiveFill, other.destructiveFill),
      onDestructive: c(onDestructive, other.onDestructive),
      error: c(error, other.error),
      warning: c(warning, other.warning),
      warningFill: c(warningFill, other.warningFill),
      warningNotice: c(warningNotice, other.warningNotice),
      warningNoticeRim: c(warningNoticeRim, other.warningNoticeRim),
      success: c(success, other.success),
      successFill: c(successFill, other.successFill),
      info: c(info, other.info),
      infoFill: c(infoFill, other.infoFill),
      neutral: c(neutral, other.neutral),
      neutralFill: c(neutralFill, other.neutralFill),
      focus: c(focus, other.focus),
      glass: c(glass, other.glass),
      glassStrong: c(glassStrong, other.glassStrong),
      bar: c(bar, other.bar),
      dock: c(dock, other.dock),
      onDock: c(onDock, other.onDock),
      scrim: c(scrim, other.scrim),
      band: c(band, other.band),
      bandGridMinor: c(bandGridMinor, other.bandGridMinor),
      bandGridMajor: c(bandGridMajor, other.bandGridMajor),
      showGridPattern: t < 0.5 ? showGridPattern : other.showGridPattern,
      backdrop: t < 0.5 ? backdrop : other.backdrop,
      cardShadow: s(cardShadow, other.cardShadow),
      raisedCardShadow: s(raisedCardShadow, other.raisedCardShadow),
      glassShadow: s(glassShadow, other.glassShadow),
    );
  }
}

extension WoundTokensContext on BuildContext {
  /// The light tokens when the theme has none (a bare MaterialApp in a test), so a widget never fails on a missing
  /// theme.
  WoundTokens get tokens => Theme.of(this).extension<WoundTokens>() ?? WoundTokens.light;
}

TextStyle _inter(
  double size,
  FontWeight weight, {
  required double height,
  double letterSpacing = 0,
  List<FontFeature> features = WoundFontFeatures.text,
}) => TextStyle(
  fontFamily: 'Inter',
  fontFamilyFallback: woundFontFallback,
  fontFeatures: features,
  fontSize: size,
  fontWeight: weight,
  height: height,
  letterSpacing: letterSpacing,
);

TextStyle _outfit(double size, FontWeight weight, {required double height, double letterSpacing = 0}) => TextStyle(
  fontFamily: 'Outfit',
  fontFamilyFallback: const ['Inter', ...woundFontFallback],
  fontFeatures: WoundFontFeatures.numbers,
  fontSize: size,
  fontWeight: weight,
  height: height,
  letterSpacing: letterSpacing,
);

/// The type scale (§3). Outfit for screen and sheet titles and big numbers; Inter for everything else; JetBrains Mono
/// for IDs. Sizes are at 100 % text size; Flutter scales them with the system setting. Colours come from the theme
/// at use time.
abstract final class WoundText {
  /// Screen title (`h1`): Outfit 32/1.1, −0.02 em.
  static final largeTitle = _outfit(32, FontWeight.w700, height: 1.1, letterSpacing: -0.64);

  /// Sheet and dialog title (`.sheet h2`): 21 bold.
  static final title2 = _outfit(21, FontWeight.w700, height: 1.25);

  /// Section title, empty-state title, hero card title.
  static final title3 = _outfit(19, FontWeight.w600, height: 1.25);
  static final heroTitle = _outfit(21, FontWeight.w600, height: 1.2);

  /// Buttons (`.btn`): 16 SemiBold.
  static final headline = _inter(16, FontWeight.w600, height: 1.3);

  /// Body (`.root`): 15.5/1.5.
  static final body = _inter(15.5, FontWeight.w400, height: 1.5);

  /// Inputs and anything typed: 16, so iOS does not zoom.
  static final callout = _inter(16, FontWeight.w400, height: 1.4);

  /// Key–value rows (`.kv`): 14.5.
  static final subhead = _inter(14.5, FontWeight.w400, height: 1.45);

  /// Notices and field labels (`.note`, `.lbl`): 13.5.
  static final notice = _inter(13.5, FontWeight.w400, height: 1.5);
  static final fieldLabel = _inter(13.5, FontWeight.w600, height: 1.4);

  /// Hints and sub-text (`.hint`): 13.
  static final footnote = _inter(13, FontWeight.w400, height: 1.4);
  static final caption = _inter(12, FontWeight.w400, height: 1.35);

  /// Small upper-case line above a title (Home: the date, in clinical blue). Apply `toUpperCase()` to the text.
  static final eyebrow = _inter(12, FontWeight.w700, height: 1.35, letterSpacing: 0.96);

  /// Upper-case section label (`.sec`): 12 Bold, +0.08 em, secondary colour.
  static final sectionLabel = _inter(12, FontWeight.w700, height: 1.35, letterSpacing: 0.96);

  /// Tab bar labels. These do not scale with text size; the semantics label carries the name.
  static final tab = _inter(12, FontWeight.w600, height: 1.2);

  /// The wound area on the summary: Outfit 46, unit 24.
  static final metric = _outfit(46, FontWeight.w600, height: 1);
  static final metricUnit = _outfit(24, FontWeight.w600, height: 1);

  /// Counts on Home tile cards.
  static final tileNumber = _outfit(24, FontWeight.w600, height: 1);

  /// Wound area in list rows.
  static final areaChip = _inter(15, FontWeight.w700, height: 1.3, features: WoundFontFeatures.numbers);

  /// Badges (`.bd`): 12.5 SemiBold.
  static final chip = _inter(12.5, FontWeight.w600, height: 1.3, features: WoundFontFeatures.numbers);

  /// IDs (`WA-…`, `p-…`): JetBrains Mono 500.
  static const mono = TextStyle(fontFamily: 'JetBrains Mono', fontSize: 13, fontWeight: FontWeight.w500, height: 1.35);

  /// Any other number: dates, percentages.
  static TextStyle numeric(TextStyle base) => base.copyWith(fontFeatures: WoundFontFeatures.numbers);
}

/// Lists stop at their ends instead of stretching, so a page that fits on screen stays still when dragged.
class WoundScrollBehavior extends MaterialScrollBehavior {
  const WoundScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => const ClampingScrollPhysics();

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) => child;
}

ThemeData woundTheme() => _build(Brightness.light, WoundTokens.light);
ThemeData woundDarkTheme() => _build(Brightness.dark, WoundTokens.dark);
ThemeData woundHighContrastTheme() => _build(Brightness.light, WoundTokens.lightHighContrast);
ThemeData woundHighContrastDarkTheme() => _build(Brightness.dark, WoundTokens.darkHighContrast);

ThemeData _build(Brightness brightness, WoundTokens t) {
  final colors = ColorScheme(
    brightness: brightness,
    primary: t.primary,
    onPrimary: t.onPrimary,
    primaryContainer: t.tintFill,
    onPrimaryContainer: t.onTintFill,
    secondary: t.tint,
    onSecondary: t.onTint,
    secondaryContainer: t.primary,
    onSecondaryContainer: t.onPrimary,
    surface: t.cell,
    onSurface: t.label,
    onSurfaceVariant: t.secondaryLabel,
    surfaceContainerLowest: t.groupedBackground,
    surfaceContainerHighest: Color.alphaBlend(t.fill, t.cell),
    outline: t.outline,
    outlineVariant: t.separator,
    error: t.error,
    onError: t.onDestructive,
    scrim: t.scrim,
  );

  // Disabled buttons are the whole button at 40 % opacity over the page (§6).
  Color disabled(Color c) => Color.alphaBlend(c.withValues(alpha: 0.4), t.groupedBackground);
  final button = WoundText.headline;
  // Full width by default, so screens not yet rebuilt keep their layout. Main buttons are 54 tall (rule 17).
  const buttonSize = Size.fromHeight(54);
  const pill = StadiumBorder();

  OutlineInputBorder field(Color c, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(WoundRadii.field),
    borderSide: BorderSide(color: c, width: width),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: colors,
    fontFamily: 'Inter',
    fontFamilyFallback: woundFontFallback,
    scaffoldBackgroundColor: t.groupedBackground,
    canvasColor: t.groupedBackground,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    focusColor: t.fill,
    extensions: [t],
    textTheme: TextTheme(
      displaySmall: WoundText.largeTitle.copyWith(color: t.label),
      headlineSmall: WoundText.title2.copyWith(color: t.label),
      titleLarge: WoundText.title2.copyWith(color: t.label),
      titleMedium: WoundText.headline.copyWith(color: t.label),
      titleSmall: WoundText.subhead.copyWith(color: t.label, fontWeight: FontWeight.w600),
      bodyLarge: WoundText.body.copyWith(color: t.label),
      bodyMedium: WoundText.subhead.copyWith(color: t.label),
      bodySmall: WoundText.footnote.copyWith(color: t.secondaryLabel),
      labelLarge: WoundText.headline.copyWith(color: t.label),
      labelMedium: WoundText.fieldLabel.copyWith(color: t.mutedLabel),
      labelSmall: WoundText.caption.copyWith(color: t.secondaryLabel),
    ),
    iconTheme: IconThemeData(color: t.label, size: 24),
    appBarTheme: AppBarTheme(
      backgroundColor: t.groupedBackground,
      foregroundColor: t.label,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: WoundText.headline.copyWith(fontSize: 17, color: t.label),
    ),
    cardTheme: CardThemeData(
      color: t.card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(WoundRadii.m),
        side: BorderSide(color: t.cardRim),
      ),
    ),
    // Inputs stay solid white (§4), with a 1 px border; the focus ring is clinical blue.
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: t.cell,
      constraints: const BoxConstraints(minHeight: 52),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      hintStyle: WoundText.callout.copyWith(color: t.secondaryLabel),
      border: field(t.outline),
      enabledBorder: field(t.outline),
      disabledBorder: field(t.outline),
      focusedBorder: field(t.tint, 1.5),
      errorBorder: field(t.error, 1.5),
      focusedErrorBorder: field(t.error, 1.5),
      errorStyle: WoundText.footnote.copyWith(color: t.error, fontWeight: FontWeight.w600),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: t.primary,
        foregroundColor: t.onPrimary,
        disabledBackgroundColor: disabled(t.primary),
        disabledForegroundColor: disabled(t.onPrimary),
        minimumSize: buttonSize,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        textStyle: button,
        shape: pill,
        elevation: 0,
        splashFactory: NoSplash.splashFactory,
      ),
    ),
    // The outline button (`.out`): light glass with a border, ink text.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: t.label,
        backgroundColor: t.glass,
        disabledForegroundColor: disabled(t.label),
        minimumSize: buttonSize,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        side: BorderSide(color: t.outline),
        textStyle: button,
        shape: pill,
        splashFactory: NoSplash.splashFactory,
      ),
    ),
    // The ghost button (`.gh`): clinical blue text, 44 tall.
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: t.tint,
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textStyle: button,
        shape: pill,
        splashFactory: NoSplash.splashFactory,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(44, 44), foregroundColor: t.label),
    ),
    // The segmented control (`.seg`): a light glass track, the selected segment in ink.
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? t.primary : t.notice,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? t.onPrimary : t.mutedLabel,
        ),
        side: WidgetStatePropertyAll(BorderSide(color: t.noticeRim)),
        minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
        textStyle: WidgetStatePropertyAll(WoundText.subhead.copyWith(fontSize: 14, fontWeight: FontWeight.w600)),
        shape: const WidgetStatePropertyAll(pill),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.tint : t.fillStrong),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.tint : t.secondaryLabel),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.tint : Colors.transparent),
    ),
    expansionTileTheme: const ExpansionTileThemeData(shape: Border(), collapsedShape: Border()),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: t.glassStrong,
      surfaceTintColor: Colors.transparent,
      indicatorColor: t.primary,
      indicatorShape: pill,
      height: 64,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => WoundText.tab.copyWith(color: s.contains(WidgetState.selected) ? t.label : t.secondaryLabel),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(size: 24, color: s.contains(WidgetState.selected) ? t.onPrimary : t.secondaryLabel),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: t.glassStrong,
      surfaceTintColor: Colors.transparent,
      modalBarrierColor: t.scrim,
      showDragHandle: true,
      dragHandleColor: const Color(0xFFD1D7E0),
      dragHandleSize: const Size(40, 5),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(WoundRadii.sheet))),
    ),
    // Centred dialogs stay solid white (§4).
    dialogTheme: DialogThemeData(
      backgroundColor: t.cell,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(WoundRadii.dialog)),
      titleTextStyle: WoundText.title2.copyWith(color: t.label),
      contentTextStyle: WoundText.body.copyWith(fontSize: 15, color: t.mutedLabel),
    ),
    // The toast (`.toast`): an ink pill with white text.
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: t.primary,
      contentTextStyle: WoundText.subhead.copyWith(fontSize: 14, fontWeight: FontWeight.w500, color: t.onPrimary),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    dividerTheme: DividerThemeData(color: t.separator, space: 1, thickness: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: t.tint, linearTrackColor: t.fillStrong),
    listTileTheme: ListTileThemeData(
      tileColor: Colors.transparent,
      iconColor: t.secondaryLabel,
      textColor: t.label,
      minTileHeight: 48,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
    ),
  );
}
