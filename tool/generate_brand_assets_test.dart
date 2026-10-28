// Renders the CIT scanner mark into Android launcher-icon and splash PNGs.
//
// Run from the project root whenever the logo changes:
//   flutter test tool/generate_brand_assets_test.dart
//
// Uses the same vector as the in-app logo (lib/core/widgets/cit_logo.dart),
// so icon, native splash and Flutter splash always match.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/widgets/cit_logo.dart';

const _res = 'android/app/src/main/res';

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
      await _render('$_res/mipmap-$d/ic_launcher.png', (48 * f).round(), const CitLogoPainter());

      // Adaptive icon layers: 108 dp canvas, mark kept inside the 66 dp safe zone.
      await _render(
        '$_res/mipmap-$d/ic_launcher_foreground.png',
        (108 * f).round(),
        const CitLogoPainter(background: false, markScale: 0.6),
      );
      await _render(
        '$_res/mipmap-$d/ic_launcher_monochrome.png',
        (108 * f).round(),
        const CitLogoPainter(background: false, markScale: 0.6),
      );

      // Pre-Android 12 launch screen bitmap (centred on lime).
      await _render(
        '$_res/drawable-$d/splash_logo.png',
        (160 * f).round(),
        const CitLogoPainter(background: false, markScale: 0.9),
      );

      // Android 12+ splash icon: 288 dp canvas, mark inside the 192 dp circle.
      await _render(
        '$_res/drawable-$d/splash_icon.png',
        (288 * f).round(),
        const CitLogoPainter(background: false, markScale: 0.62),
      );
    }

    // High-resolution preview / store icon.
    await _render('assets/branding/app_icon_512.png', 512, const CitLogoPainter());
  });
}
