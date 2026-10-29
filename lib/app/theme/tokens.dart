import 'package:flutter/animation.dart';

/// Spacing scale (4pt grid). Every padding and gap in the app uses these.
abstract final class AppSpace {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
}

abstract final class AppRadius {
  static const double xs = 6;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 28;
}

abstract final class AppDurations {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration base = Duration(milliseconds: 240);
  static const Duration slow = Duration(milliseconds: 420);
  static const Curve curve = Curves.easeOutCubic;
}

/// Raw brand colours. Widgets should read semantic colours from
/// [AppPalette] instead so both themes stay consistent.
abstract final class BrandColors {
  static const navy = Color(0xFF0B1A33);
  static const navyLight = Color(0xFF16305C);
  static const electric = Color(0xFF1F5BFF);
  static const electricBright = Color(0xFF4C7DFF);
  static const cyan = Color(0xFF22D3EE);

  /// Hubergroup brand blue, sampled from the official logo.
  static const huberBlue = Color(0xFF002695);

  /// Very light blue tint used behind the mark on the splash.
  static const huberMist = Color(0xFFF1F4FB);
}
