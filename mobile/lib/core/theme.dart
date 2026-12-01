import 'package:flutter/material.dart';

// Values come from the approved prototype (docs/design MobileApp, final v3 / v3.1 / v3.2 computed styles).
// CSS custom property names are noted next to each token so the two can be compared.

/// Legacy light-mode palette. Screens that have not been rebuilt yet still read these constants; each screen moves
/// to [WoundTokens] (through `context.tokens`) when it is redesigned. Do not use these in new code.
abstract final class WoundColors {
  static const accent = Color(0xFF0C6D5E);
  static const accentDark = Color(0xFF08584C);
  static const accentSoft = Color(0xFFDCEEEA);
  static const accent2 = Color(0xFF2C5FA0);
  static const bg = Color(0xFFF2F1ED);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceAlt = Color(0xFFF6F8F9);
  static const surfaceSunken = Color(0xFFE9EAEA);
  static const border = Color(0xFFDCDCDC);
  static const borderStrong = Color(0xFFC4C6C8);
  static const text = Color(0xFF0A0C0D);
  static const textSecondary = Color(0xFF55595E);
  static const textTertiary = Color(0xFF6E7378);
  static const success = Color(0xFF1E7B34);
  static const successSoft = Color(0xFFE4EFE6);
  static const warning = Color(0xFFB25000);
  static const warningSoft = Color(0xFFF6EBE0);
  static const error = Color(0xFFD70015);
  static const errorSoft = Color(0xFFFCEBEC);
  static const amber = Color(0xFFC9A64A); // second color region in the distribution bar
}

/// Corner radii from the prototype.
abstract final class WoundRadii {
  /// Category tile (30 px square).
  static const tile = 9.0;

  /// Steps, notices, quotes, figures, image surface.
  static const s = 12.0;

  /// Cards, grouped lists, tile cards, inputs.
  static const m = 14.0;

  /// Sign-in card, capture frame.
  static const l = 18.0;

  /// Sheets (top corners only).
  static const sheet = 22.0;

  /// Text fields.
  static const field = 14.0;

  /// Buttons, chips, segmented controls, search, tab bar.
  static const pill = 999.0;
}

/// Durations and curves (`--dur-*`, `--spring`, v3 `--bounce`). No overshoot anywhere.
abstract final class WoundMotion {
  static const short = Duration(milliseconds: 200);
  static const medium = Duration(milliseconds: 300);
  static const long = Duration(milliseconds: 420);
  static const spring = Cubic(0.32, 0.72, 0, 1);
  static const ease = Cubic(0.2, 0.8, 0.2, 1);
}

/// Legacy shadows for screens not rebuilt yet. New code reads `tokens.cardShadow`.
abstract final class WoundShadows {
  static const card = [
    BoxShadow(color: Color(0x0D000000), spreadRadius: 0.5),
    BoxShadow(color: Color(0x0A000000), blurRadius: 2, offset: Offset(0, 1)),
  ];
  static const raised = [
    BoxShadow(color: Color(0x0F000000), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x1F082823), blurRadius: 24, offset: Offset(0, 8)),
  ];

  /// The old teal glow is gone (no glows in the new style). Kept so un-rebuilt screens still compile.
  static const accent = card;
}

/// Inter character variants used everywhere: cv05 (lower-case l with tail), cv08 (upper-case I with serifs),
/// cv11 (single-storey a). Numbers add tabular figures so IDs and measurements line up.
abstract final class WoundFontFeatures {
  static const text = [FontFeature('cv05'), FontFeature('cv08'), FontFeature('cv11')];
  static const numbers = [FontFeature.tabularFigures(), FontFeature('cv05'), FontFeature('cv08')];
}

/// Sinhala and Tamil glyphs fall back to Noto when Inter has none. The Noto fonts are not bundled yet, so until they
/// are added to `pubspec.yaml` the platform's own fallback is used.
const woundFontFallback = ['Noto Sans Sinhala', 'Noto Sans Tamil'];

/// Every colour the redesigned screens use. Read it with `context.tokens`.
@immutable
class WoundTokens extends ThemeExtension<WoundTokens> {
  const WoundTokens({
    required this.label,
    required this.secondaryLabel,
    required this.tertiaryLabel,
    required this.separator,
    required this.background,
    required this.groupedBackground,
    required this.cell,
    required this.cellSecondary,
    required this.cellBorder,
    required this.fill,
    required this.fillStrong,
    required this.tint,
    required this.onTint,
    required this.tintFill,
    required this.destructive,
    required this.destructiveFill,
    required this.onDestructive,
    required this.warning,
    required this.warningFill,
    required this.success,
    required this.successFill,
    required this.info,
    required this.infoFill,
    required this.focus,
    required this.glass,
    required this.glassStrong,
    required this.scrim,
    required this.band,
    required this.bandGridMinor,
    required this.bandGridMajor,
    required this.showGridPattern,
    required this.cardShadow,
    required this.raisedCardShadow,
    required this.glassShadow,
  });

  /// `--label`, `--label-2`, `--label-3`. Tertiary is for chevrons and decoration only.
  final Color label;
  final Color secondaryLabel;
  final Color tertiaryLabel;

  /// `--separator`: drawn as a 0.5 px hairline.
  final Color separator;

  /// `--bg`, `--grouped`, `--cell`, `--cell-2`.
  final Color background;
  final Color groupedBackground;
  final Color cell;
  final Color cellSecondary;

  /// `--cell-border`: transparent normally, a visible 1 px rim under increased contrast.
  final Color cellBorder;

  /// `--fill`, `--fill-2`: segmented controls, chips, inputs, tracks.
  final Color fill;
  final Color fillStrong;

  final Color tint;
  final Color onTint;
  final Color tintFill;

  /// Red: destructive actions only (hard rule 5).
  final Color destructive;
  final Color destructiveFill;
  final Color onDestructive;

  /// Orange: warnings. Green: success. Blue: information.
  final Color warning;
  final Color warningFill;
  final Color success;
  final Color successFill;
  final Color info;
  final Color infoFill;

  /// Keyboard and switch-access focus ring.
  final Color focus;

  /// Floating bars and sheets (`--glass`, `--glass-strong`). Content never sits on glass.
  final Color glass;
  final Color glassStrong;

  /// Dim behind sheets (`--dim`).
  final Color scrim;

  /// Solid header band and its measuring-grid lines (`--band`, `--band-grid-a`, `--band-grid-b`).
  final Color band;
  final Color bandGridMinor;
  final Color bandGridMajor;

  /// Increased contrast removes the grid pattern.
  final bool showGridPattern;

  /// `--elev-2` for cards and groups; the Home "New assessment" card; floating glass controls.
  final List<BoxShadow> cardShadow;
  final List<BoxShadow> raisedCardShadow;
  final List<BoxShadow> glassShadow;

  // Theme-independent colours.

  /// Text and icons on the band.
  static const onBand = Color(0xFFFFFFFF);

  /// Category tiles (white glyph). `--cat-*`.
  static const categoryTeal = Color(0xFF0C6D5E);
  static const categoryBlue = Color(0xFF2C5FA0);
  static const categoryMustard = Color(0xFF8A6400);
  static const categoryClay = Color(0xFF9A4B32);
  static const categorySlate = Color(0xFF4A5A6A);

  /// Patient avatar backgrounds, picked by a stable hash of the facility ID.
  static const avatars = [categoryTeal, categoryBlue, categoryMustard, categoryClay, categorySlate];

  /// Neutral grey behind every wound image, in every theme (hard rule 2).
  static const imageSurface = Color(0xFF767676);

  /// Default tissue colours, used only when an assessment has no measured colour of its own. The tissue mix bar
  /// shows the wound's own colours whenever the measurement pipeline provides them.
  static const granulation = Color(0xFFA8323A);
  static const slough = Color(0xFFC9A64A);
  static const necrotic = Color(0xFF2B1D17);

  /// Capture screen (always dark): brackets, shutter ring and check chips once passed / while waiting.
  static const captureReady = Color(0xFF32D74B);
  static const onCaptureReady = Color(0xFF002B0C);
  static const captureWaiting = Color(0xFFFFB340);
  static const onCaptureWaiting = Color(0xFF2B1700);

  /// Press feedback (v3 `.press:active`): dim and shrink slightly, no bounce.
  static const pressedOpacity = 0.72;
  static const pressedScale = 0.98;

  /// Hairline width for separators and card rims.
  static const hairline = 0.5;

  static const light = WoundTokens(
    label: Color(0xFF0A0C0D),
    secondaryLabel: Color(0xFF55595E),
    tertiaryLabel: Color(0xFF6E7378),
    separator: Color(0x383C4043),
    background: Color(0xFFFFFFFF),
    groupedBackground: Color(0xFFF2F1ED),
    cell: Color(0xFFFFFFFF),
    cellSecondary: Color(0xFFF6F8F9),
    cellBorder: Color(0x00FFFFFF),
    fill: Color(0x1F767C82),
    fillStrong: Color(0x38767C82),
    tint: Color(0xFF0C6D5E),
    onTint: Color(0xFFFFFFFF),
    tintFill: Color(0x1F0C6D5E),
    destructive: Color(0xFFD70015),
    destructiveFill: Color(0x14D70015),
    onDestructive: Color(0xFFFFFFFF),
    warning: Color(0xFFB25000),
    warningFill: Color(0x1FB25000),
    success: Color(0xFF1E7B34),
    successFill: Color(0x1F1E7B34),
    info: Color(0xFF0040DD),
    infoFill: Color(0x1A0040DD),
    focus: Color(0xFF0C6D5E),
    glass: Color(0xD1F9F9FA),
    glassStrong: Color(0xF0F9F9FA),
    scrim: Color(0x52080C10),
    band: Color(0xFF0C6D5E),
    bandGridMinor: Color(0x0BFFFFFF),
    bandGridMajor: Color(0x17FFFFFF),
    showGridPattern: true,
    cardShadow: [
      BoxShadow(color: Color(0x0D000000), spreadRadius: 0.5),
      BoxShadow(color: Color(0x0A000000), blurRadius: 2, offset: Offset(0, 1)),
    ],
    raisedCardShadow: [
      BoxShadow(color: Color(0x0F000000), blurRadius: 2, offset: Offset(0, 1)),
      BoxShadow(color: Color(0x1F082823), blurRadius: 24, offset: Offset(0, 8)),
    ],
    glassShadow: [
      BoxShadow(color: Color(0x1F000000), spreadRadius: 0.5),
      BoxShadow(color: Color(0x0F000000), blurRadius: 8, offset: Offset(0, 2)),
    ],
  );

  static const dark = WoundTokens(
    label: Color(0xFFF5F7F8),
    secondaryLabel: Color(0xFFA9AEB3),
    tertiaryLabel: Color(0xFF8B9095),
    separator: Color(0x52788086),
    background: Color(0xFF000000),
    groupedBackground: Color(0xFF050809),
    cell: Color(0xFF121618),
    cellSecondary: Color(0xFF1A1F22),
    cellBorder: Color(0x00FFFFFF),
    fill: Color(0x29828C94),
    fillStrong: Color(0x47828C94),
    tint: Color(0xFF4DBBA6),
    onTint: Color(0xFF002A22),
    tintFill: Color(0x294DBBA6),
    destructive: Color(0xFFFF6961),
    destructiveFill: Color(0x29FF6961),
    onDestructive: Color(0xFF2A0002),
    warning: Color(0xFFFFB340),
    warningFill: Color(0x26FFB340),
    success: Color(0xFF32D74B),
    successFill: Color(0x2632D74B),
    info: Color(0xFF64AEFF),
    infoFill: Color(0x2664AEFF),
    focus: Color(0xFF4DBBA6),
    glass: Color(0xD11C1E20),
    glassStrong: Color(0xF01C1E20),
    scrim: Color(0x8C000000),
    band: Color(0xFF0F3B35),
    bandGridMinor: Color(0x0BFFFFFF),
    bandGridMajor: Color(0x17FFFFFF),
    showGridPattern: true,
    cardShadow: [BoxShadow(color: Color(0x12FFFFFF), spreadRadius: 0.5)],
    raisedCardShadow: [BoxShadow(color: Color(0x12FFFFFF), spreadRadius: 0.5)],
    glassShadow: [
      BoxShadow(color: Color(0x1FFFFFFF), spreadRadius: 0.5),
      BoxShadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 2)),
    ],
  );

  /// Increased contrast (`[data-contrast="more"]`): darker secondary text, firmer separators, opaque glass with a
  /// contrasting rim, a visible cell border and no grid pattern.
  static final lightHighContrast = light.copyWith(
    secondaryLabel: const Color(0xFF2E3236),
    tertiaryLabel: const Color(0xFF45494D),
    separator: const Color(0x99282C30),
    cellBorder: const Color(0x73282C30),
    fill: const Color(0x42767C82),
    fillStrong: const Color(0x66767C82),
    tint: const Color(0xFF08584C),
    destructive: const Color(0xFFAD0011),
    warning: const Color(0xFF8F3E00),
    success: const Color(0xFF156128),
    info: const Color(0xFF0030B0),
    focus: const Color(0xFF08584C),
    glass: const Color(0xFFFFFFFF),
    glassStrong: const Color(0xFFFFFFFF),
    showGridPattern: false,
  );

  static final darkHighContrast = dark.copyWith(
    secondaryLabel: const Color(0xFFD8DCDF),
    tertiaryLabel: const Color(0xFFB5BABE),
    separator: const Color(0x99C8CED2),
    cellBorder: const Color(0x80C8CED2),
    fill: const Color(0x66828C94),
    fillStrong: const Color(0x8C828C94),
    tint: const Color(0xFF7BE6D2),
    onTint: const Color(0xFF001A15),
    destructive: const Color(0xFFFF8A84),
    warning: const Color(0xFFFFC766),
    success: const Color(0xFF5BE07D),
    info: const Color(0xFF93C6FF),
    focus: const Color(0xFF7BE6D2),
    glass: const Color(0xFF0B0E10),
    glassStrong: const Color(0xFF0B0E10),
    showGridPattern: false,
  );

  @override
  WoundTokens copyWith({
    Color? label,
    Color? secondaryLabel,
    Color? tertiaryLabel,
    Color? separator,
    Color? background,
    Color? groupedBackground,
    Color? cell,
    Color? cellSecondary,
    Color? cellBorder,
    Color? fill,
    Color? fillStrong,
    Color? tint,
    Color? onTint,
    Color? tintFill,
    Color? destructive,
    Color? destructiveFill,
    Color? onDestructive,
    Color? warning,
    Color? warningFill,
    Color? success,
    Color? successFill,
    Color? info,
    Color? infoFill,
    Color? focus,
    Color? glass,
    Color? glassStrong,
    Color? scrim,
    Color? band,
    Color? bandGridMinor,
    Color? bandGridMajor,
    bool? showGridPattern,
    List<BoxShadow>? cardShadow,
    List<BoxShadow>? raisedCardShadow,
    List<BoxShadow>? glassShadow,
  }) => WoundTokens(
    label: label ?? this.label,
    secondaryLabel: secondaryLabel ?? this.secondaryLabel,
    tertiaryLabel: tertiaryLabel ?? this.tertiaryLabel,
    separator: separator ?? this.separator,
    background: background ?? this.background,
    groupedBackground: groupedBackground ?? this.groupedBackground,
    cell: cell ?? this.cell,
    cellSecondary: cellSecondary ?? this.cellSecondary,
    cellBorder: cellBorder ?? this.cellBorder,
    fill: fill ?? this.fill,
    fillStrong: fillStrong ?? this.fillStrong,
    tint: tint ?? this.tint,
    onTint: onTint ?? this.onTint,
    tintFill: tintFill ?? this.tintFill,
    destructive: destructive ?? this.destructive,
    destructiveFill: destructiveFill ?? this.destructiveFill,
    onDestructive: onDestructive ?? this.onDestructive,
    warning: warning ?? this.warning,
    warningFill: warningFill ?? this.warningFill,
    success: success ?? this.success,
    successFill: successFill ?? this.successFill,
    info: info ?? this.info,
    infoFill: infoFill ?? this.infoFill,
    focus: focus ?? this.focus,
    glass: glass ?? this.glass,
    glassStrong: glassStrong ?? this.glassStrong,
    scrim: scrim ?? this.scrim,
    band: band ?? this.band,
    bandGridMinor: bandGridMinor ?? this.bandGridMinor,
    bandGridMajor: bandGridMajor ?? this.bandGridMajor,
    showGridPattern: showGridPattern ?? this.showGridPattern,
    cardShadow: cardShadow ?? this.cardShadow,
    raisedCardShadow: raisedCardShadow ?? this.raisedCardShadow,
    glassShadow: glassShadow ?? this.glassShadow,
  );

  @override
  WoundTokens lerp(covariant WoundTokens? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    List<BoxShadow> s(List<BoxShadow> a, List<BoxShadow> b) => BoxShadow.lerpList(a, b, t) ?? b;
    return WoundTokens(
      label: c(label, other.label),
      secondaryLabel: c(secondaryLabel, other.secondaryLabel),
      tertiaryLabel: c(tertiaryLabel, other.tertiaryLabel),
      separator: c(separator, other.separator),
      background: c(background, other.background),
      groupedBackground: c(groupedBackground, other.groupedBackground),
      cell: c(cell, other.cell),
      cellSecondary: c(cellSecondary, other.cellSecondary),
      cellBorder: c(cellBorder, other.cellBorder),
      fill: c(fill, other.fill),
      fillStrong: c(fillStrong, other.fillStrong),
      tint: c(tint, other.tint),
      onTint: c(onTint, other.onTint),
      tintFill: c(tintFill, other.tintFill),
      destructive: c(destructive, other.destructive),
      destructiveFill: c(destructiveFill, other.destructiveFill),
      onDestructive: c(onDestructive, other.onDestructive),
      warning: c(warning, other.warning),
      warningFill: c(warningFill, other.warningFill),
      success: c(success, other.success),
      successFill: c(successFill, other.successFill),
      info: c(info, other.info),
      infoFill: c(infoFill, other.infoFill),
      focus: c(focus, other.focus),
      glass: c(glass, other.glass),
      glassStrong: c(glassStrong, other.glassStrong),
      scrim: c(scrim, other.scrim),
      band: c(band, other.band),
      bandGridMinor: c(bandGridMinor, other.bandGridMinor),
      bandGridMajor: c(bandGridMajor, other.bandGridMajor),
      showGridPattern: t < 0.5 ? showGridPattern : other.showGridPattern,
      cardShadow: s(cardShadow, other.cardShadow),
      raisedCardShadow: s(raisedCardShadow, other.raisedCardShadow),
      glassShadow: s(glassShadow, other.glassShadow),
    );
  }
}

extension WoundTokensContext on BuildContext {
  WoundTokens get tokens => Theme.of(this).extension<WoundTokens>()!;
}

TextStyle _inter(
  double size,
  FontWeight weight, {
  required double height,
  double letterSpacing = -0.1, // the app's -0.006em at 17 px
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

/// The prototype's iOS-style type scale (`.t-*`, `.large-t`, `.eyebrow`, `.sec-label`, `.metric`). Sizes are at
/// 100 % text size; Flutter scales them with the system setting. Colours come from the theme at use time.
abstract final class WoundText {
  static final largeTitle = _inter(34, FontWeight.w700, height: 1.12, letterSpacing: -0.68);
  static final title2 = _inter(22, FontWeight.w600, height: 1.273);
  static final title3 = _inter(20, FontWeight.w600, height: 1.25, letterSpacing: -0.2);
  static final headline = _inter(17, FontWeight.w600, height: 1.294);
  static final body = _inter(17, FontWeight.w400, height: 1.294);
  static final callout = _inter(16, FontWeight.w400, height: 1.3125);
  static final subhead = _inter(15, FontWeight.w400, height: 1.333);
  static final footnote = _inter(13, FontWeight.w400, height: 1.385);
  static final caption = _inter(12, FontWeight.w400, height: 1.333);

  /// Upper-case small label above a section on the band or in cards. Apply `toUpperCase()` to the text.
  static final eyebrow = _inter(12, FontWeight.w600, height: 1.333, letterSpacing: 0.96);

  /// Upper-case grouped-list section header, in secondary label colour.
  static final sectionLabel = _inter(13, FontWeight.w600, height: 1.385, letterSpacing: 0.52);

  /// Tab bar labels. These do not scale with text size (HIG); a long press shows the large content viewer.
  static final tab = _inter(10, FontWeight.w600, height: 1.2, letterSpacing: 0);

  /// The headline wound area on Summary.
  static final metric = _inter(
    64,
    FontWeight.w700,
    height: 0.95,
    letterSpacing: -1.92,
    features: WoundFontFeatures.numbers,
  );
  static final metricUnit = _inter(22, FontWeight.w600, height: 1, letterSpacing: 0);

  /// Counts on Home tile cards.
  static final tileNumber = _inter(24, FontWeight.w600, height: 1, features: WoundFontFeatures.numbers);

  /// Wound area in list rows.
  static final areaChip = _inter(17, FontWeight.w700, height: 1.294, features: WoundFontFeatures.numbers);

  /// Change chip ("↓ 13%"), sync status, small numeric labels.
  static final chip = _inter(12, FontWeight.w600, height: 1.333, letterSpacing: 0, features: WoundFontFeatures.numbers);

  /// Any other number: IDs, dates, percentages.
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
    primary: t.tint,
    onPrimary: t.onTint,
    primaryContainer: Color.alphaBlend(t.tintFill, t.cell),
    onPrimaryContainer: t.tint,
    secondary: WoundTokens.categoryBlue,
    onSecondary: Colors.white,
    surface: t.cell,
    onSurface: t.label,
    onSurfaceVariant: t.secondaryLabel,
    surfaceContainerLowest: t.groupedBackground,
    surfaceContainerHighest: Color.alphaBlend(t.fill, t.cell),
    outline: t.separator,
    outlineVariant: t.separator,
    error: t.destructive,
    onError: t.onDestructive,
    scrim: t.scrim,
  );

  // `.btn:disabled` is the whole button at 38 % opacity over the page.
  Color disabled(Color c) => Color.alphaBlend(c.withValues(alpha: 0.38), t.groupedBackground);
  final button = WoundText.headline;
  // Full width by default, like the old theme, so screens not yet rebuilt keep their layout.
  const buttonSize = Size.fromHeight(52);
  const pill = StadiumBorder();

  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(WoundRadii.field),
    borderSide: const BorderSide(color: Colors.transparent, width: 1.5),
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
      titleLarge: WoundText.title3.copyWith(color: t.label),
      titleMedium: WoundText.headline.copyWith(color: t.label),
      titleSmall: WoundText.subhead.copyWith(color: t.label, fontWeight: FontWeight.w600),
      bodyLarge: WoundText.body.copyWith(color: t.label),
      bodyMedium: WoundText.subhead.copyWith(color: t.label),
      bodySmall: WoundText.footnote.copyWith(color: t.secondaryLabel),
      labelLarge: WoundText.headline.copyWith(color: t.label),
      labelMedium: WoundText.footnote.copyWith(color: t.secondaryLabel, fontWeight: FontWeight.w500),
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
      titleTextStyle: WoundText.headline.copyWith(color: t.label),
    ),
    cardTheme: CardThemeData(
      color: t.cell,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(WoundRadii.m),
        side: BorderSide(color: t.cellBorder, width: t.cellBorder.a == 0 ? 0 : 1),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: t.fill,
      constraints: const BoxConstraints(minHeight: 48),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      hintStyle: WoundText.body.copyWith(color: t.secondaryLabel),
      border: field,
      enabledBorder: field,
      focusedBorder: field.copyWith(borderSide: BorderSide(color: t.tint, width: 1.5)),
      errorBorder: field.copyWith(borderSide: BorderSide(color: t.destructive, width: 1.5)),
      focusedErrorBorder: field.copyWith(borderSide: BorderSide(color: t.destructive, width: 1.5)),
      errorStyle: WoundText.footnote.copyWith(color: t.destructive),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: t.tint,
        foregroundColor: t.onTint,
        disabledBackgroundColor: disabled(t.tint),
        disabledForegroundColor: disabled(t.onTint),
        minimumSize: buttonSize,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        textStyle: button,
        shape: pill,
        elevation: 0,
        splashFactory: NoSplash.splashFactory,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      // The prototype has no outlined buttons; the "gray" fill style stands in for secondary actions.
      style: OutlinedButton.styleFrom(
        foregroundColor: t.label,
        backgroundColor: t.fill,
        disabledForegroundColor: disabled(t.label),
        minimumSize: buttonSize,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        side: BorderSide.none,
        textStyle: button,
        shape: pill,
        splashFactory: NoSplash.splashFactory,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: t.tint,
        minimumSize: const Size(44, 44),
        textStyle: button,
        shape: pill,
        splashFactory: NoSplash.splashFactory,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(44, 44), foregroundColor: t.label),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.tint : t.fillStrong),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: t.glass,
      surfaceTintColor: Colors.transparent,
      indicatorColor: t.fill,
      indicatorShape: pill,
      height: 64,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => WoundText.tab.copyWith(color: s.contains(WidgetState.selected) ? t.tint : t.label),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(size: 25, color: s.contains(WidgetState.selected) ? t.tint : t.label),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: t.glassStrong,
      surfaceTintColor: Colors.transparent,
      modalBarrierColor: t.scrim,
      showDragHandle: true,
      dragHandleColor: t.fillStrong,
      dragHandleSize: const Size(38, 5),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(WoundRadii.sheet)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: t.label,
      contentTextStyle: WoundText.subhead.copyWith(color: t.cell),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(WoundRadii.m)),
    ),
    dividerTheme: DividerThemeData(color: t.separator, space: WoundTokens.hairline, thickness: WoundTokens.hairline),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: t.tint, linearTrackColor: t.fillStrong),
    listTileTheme: ListTileThemeData(
      tileColor: t.cell,
      iconColor: t.secondaryLabel,
      textColor: t.label,
      minTileHeight: 48,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
    ),
  );
}
