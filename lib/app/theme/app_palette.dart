import 'package:flutter/material.dart';

import 'tokens.dart';

/// Semantic colour tokens for the CIT design system.
///
/// Exposed as a [ThemeExtension] so every widget can read
/// `context.palette.success` etc. and automatically follow light/dark mode.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.surfaceAlt,
    required this.surfaceSunken,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.danger,
    required this.dangerSoft,
    required this.info,
    required this.infoSoft,
    required this.heroStart,
    required this.heroEnd,
    required this.shadow,
  });

  final Color background;
  final Color surface;
  final Color surfaceAlt;
  final Color surfaceSunken;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color accent;
  final Color accentSoft;
  final Color onAccent;
  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color danger;
  final Color dangerSoft;
  final Color info;
  final Color infoSoft;
  final Color heroStart;
  final Color heroEnd;
  final Color shadow;

  static const light = AppPalette(
    background: Color(0xFFF4F6F9),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF0F3F7),
    surfaceSunken: Color(0xFFE9EDF3),
    border: Color(0xFFE2E6EC),
    borderStrong: Color(0xFFCCD3DD),
    textPrimary: BrandColors.navy,
    textSecondary: Color(0xFF526074),
    textTertiary: Color(0xFF8A95A8),
    accent: BrandColors.electric,
    accentSoft: Color(0xFFE7EEFF),
    onAccent: Colors.white,
    success: Color(0xFF0E9F55),
    successSoft: Color(0xFFE4F6EC),
    warning: Color(0xFFD27A06),
    warningSoft: Color(0xFFFDF2E1),
    danger: Color(0xFFE0393F),
    dangerSoft: Color(0xFFFDEBEC),
    info: Color(0xFF0B93D1),
    infoSoft: Color(0xFFE3F4FC),
    heroStart: BrandColors.navy,
    heroEnd: BrandColors.navyLight,
    shadow: Color(0x140B1A33),
  );

  static const dark = AppPalette(
    background: Color(0xFF070B14),
    surface: Color(0xFF0F1522),
    surfaceAlt: Color(0xFF151C2B),
    surfaceSunken: Color(0xFF0A0F1A),
    border: Color(0xFF1E2737),
    borderStrong: Color(0xFF2C3749),
    textPrimary: Color(0xFFE9EDF5),
    textSecondary: Color(0xFFA4AEC0),
    textTertiary: Color(0xFF6C788D),
    accent: BrandColors.electricBright,
    accentSoft: Color(0xFF16223F),
    onAccent: Colors.white,
    success: Color(0xFF2CC46F),
    successSoft: Color(0xFF0E271B),
    warning: Color(0xFFF2A325),
    warningSoft: Color(0xFF2B2010),
    danger: Color(0xFFF2575C),
    dangerSoft: Color(0xFF2D1416),
    info: Color(0xFF3DBDF5),
    infoSoft: Color(0xFF0C2533),
    heroStart: Color(0xFF0C1630),
    heroEnd: Color(0xFF132A55),
    shadow: Color(0x66000000),
  );

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppPalette(
      background: l(background, other.background),
      surface: l(surface, other.surface),
      surfaceAlt: l(surfaceAlt, other.surfaceAlt),
      surfaceSunken: l(surfaceSunken, other.surfaceSunken),
      border: l(border, other.border),
      borderStrong: l(borderStrong, other.borderStrong),
      textPrimary: l(textPrimary, other.textPrimary),
      textSecondary: l(textSecondary, other.textSecondary),
      textTertiary: l(textTertiary, other.textTertiary),
      accent: l(accent, other.accent),
      accentSoft: l(accentSoft, other.accentSoft),
      onAccent: l(onAccent, other.onAccent),
      success: l(success, other.success),
      successSoft: l(successSoft, other.successSoft),
      warning: l(warning, other.warning),
      warningSoft: l(warningSoft, other.warningSoft),
      danger: l(danger, other.danger),
      dangerSoft: l(dangerSoft, other.dangerSoft),
      info: l(info, other.info),
      infoSoft: l(infoSoft, other.infoSoft),
      heroStart: l(heroStart, other.heroStart),
      heroEnd: l(heroEnd, other.heroEnd),
      shadow: l(shadow, other.shadow),
    );
  }
}
