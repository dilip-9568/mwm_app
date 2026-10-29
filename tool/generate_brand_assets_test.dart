// Renders the Hubergroup mark into Android and iOS launcher-icon and splash PNGs.
//
// Run from the project root whenever the logo changes:
//   flutter test tool/generate_brand_assets_test.dart
//
// Uses the same vector as the in-app logo (lib/core/widgets/brand_logo.dart),
// so icon, native splash and Flutter splash always match.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/widgets/brand_logo.dart';

const _res = 'android/app/src/main/res';
const _iosIcons = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';

/// density bucket → scale factor relative to mdpi.
const _densities = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0};

Future<void> _render(String path, int px, CustomPainter painter) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  painter.paint(canvas, Size(px.toDouble(), px.toDouble()));
  final image = await recorder.endRecording().toImage(px, px);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File(path)..createSync(recursive: true);
  file.writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('generate launcher icons and splash images', () async {
    for (final entry in _densities.entries) {
      final d = entry.key;
      final f = entry.value;

      // Legacy square icon (pre-adaptive launchers, Play listing preview).
      await _render('$_res/mipmap-$d/ic_launcher.png', (48 * f).round(), const BrandLogoPainter());

      // Adaptive icon layers: 108 dp canvas, petals' outer corners kept inside the 66 dp safe zone.
      await _render(
        '$_res/mipmap-$d/ic_launcher_foreground.png',
        (108 * f).round(),
        const BrandLogoPainter(background: false, markScale: 0.5),
      );
      await _render(
        '$_res/mipmap-$d/ic_launcher_monochrome.png',
        (108 * f).round(),
        const BrandLogoPainter(background: false, markScale: 0.5),
      );

      // Pre-Android 12 launch screen bitmap (centred on white); 134 dp mark like the Flutter splash.
      await _render(
        '$_res/drawable-$d/splash_logo.png',
        (160 * f).round(),
        const BrandLogoPainter(background: false, markScale: 0.84),
      );

      // Android 12+ splash icon: 288 dp canvas, mark inside the 192 dp circle.
      await _render(
        '$_res/drawable-$d/splash_icon.png',
        (288 * f).round(),
        const BrandLogoPainter(background: false, markScale: 0.465),
      );
    }

    // iOS app icons: full-bleed white square (iOS applies its own mask), sized from the file name.
    final iosName = RegExp(r'Icon-App-([\d.]+)x[\d.]+@(\d)x\.png$');
    for (final file in Directory(_iosIcons).listSync().whereType<File>()) {
      final m = iosName.firstMatch(file.path);
      if (m == null) continue;
      final px = (double.parse(m.group(1)!) * int.parse(m.group(2)!)).round();
      await _render(file.path, px, const BrandLogoPainter(rounded: false));
    }

    // High-resolution preview / store icon.
    await _render('assets/branding/app_icon_512.png', 512, const BrandLogoPainter());
  });
}
