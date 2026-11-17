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
    required this.cardBorder,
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

  /// Outline of cards. In dark mode a faint light edge replaces the grey
  /// outline so cards read by shade, not by box lines.
  final Color cardBorder;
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
    cardBorder: Color(0xFFE2E6EC),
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

  // Soft slate-grey dark mode: neutral greys instead of blue-black, lifted in
  // clear tonal steps (background < surface < surfaceAlt < surfaceSunken).
  // "Sunken" is the lightest tone here so progress tracks, disabled buttons
  // and switch tracks stay visible on cards.
  static const dark = AppPalette(
    background: Color(0xFF111418),
    surface: Color(0xFF1E232B),
    surfaceAlt: Color(0xFF262C36),
    surfaceSunken: Color(0xFF2F3641),
    border: Color(0xFF2E3540),
    borderStrong: Color(0xFF414A57),
    cardBorder: Color(0x12FFFFFF),
    textPrimary: Color(0xFFEDF0F4),
    textSecondary: Color(0xFFB0B7C2),
    textTertiary: Color(0xFF858E9B),
    accent: BrandColors.electricBright,
    accentSoft: Color(0xFF253252),
    onAccent: Colors.white,
    success: Color(0xFF3DCF7E),
    successSoft: Color(0xFF1A3328),
    warning: Color(0xFFF4AB33),
    warningSoft: Color(0xFF3A2F1A),
    danger: Color(0xFFF4686E),
    dangerSoft: Color(0xFF3D2225),
    info: Color(0xFF52C6F7),
    infoSoft: Color(0xFF183544),
    heroStart: Color(0xFF1F2632),
    heroEnd: Color(0xFF283550),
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
      cardBorder: l(cardBorder, other.cardBorder),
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
