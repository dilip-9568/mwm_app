import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:mwm_app/core/mock_data/demo_barcodes.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/app/app.dart';
import 'package:mwm_app/app/router.dart';
import 'package:mwm_app/core/device/device_status.dart';
import 'package:mwm_app/core/mock_data/seed_data.dart';
import 'package:mwm_app/core/scanner/scanner_service.dart';
import 'package:mwm_app/core/widgets/scan/scan_indicator.dart';
import 'package:mwm_app/core/widgets/surfaces.dart';
import 'package:mwm_app/shared/models/app_settings.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/models/user.dart';
import 'package:mwm_app/shared/repositories/providers.dart';
import 'package:mwm_app/shared/repositories/settings_repository.dart';
import 'package:mwm_app/shared/state/session_controller.dart';
import 'package:mwm_app/shared/transaction/tx_session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

bool _fontsLoaded = false;

/// Loads the bundled Inter font so text is measured like on a device
/// (the default test font renders every glyph as a full square).
Future<void> _loadFonts() async {
  if (_fontsLoaded) return;
  final loader = FontLoader('Inter');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final bytes = File('assets/fonts/Inter-$w.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
  _fontsLoaded = true;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<ProviderContainer> _boot(WidgetTester tester, {required String language, ThemeMode theme = ThemeMode.light}) async {
  await tester.runAsync(_loadFonts);
  // Small handheld: 360 × 760 dp.
  tester.view.physicalSize = const Size(1080, 2280);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({
    'cit_mwm.settings.v1': jsonEncode(AppSettings(configured: true, languageCode: language, themeMode: theme).toJson()),
  });
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    // Platform plugins do not run in widget tests.
    batteryStatusProvider.overrideWith((ref) => Stream.value(const BatteryStatus(82))),
    networkKindProvider.overrideWith((ref) => Stream.value(NetworkKind.wifi)),
  ]);
  addTearDown(container.dispose);
  container
      .read(sessionProvider.notifier)
      .start(Session(user: seedUsers.first.profile, company: seedCompanies.first, startedAt: DateTime.now()));
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const CitMwmApp()));
  await tester.pump(const Duration(seconds: 3));
  await _settle(tester);
  return container;
}

Future<void> _shot(WidgetTester tester, String name) async {
  await expectLater(find.byType(CitMwmApp), matchesGoldenFile('zz_shots/$name.png'));
}

void main() {
  testWidgets('screens', (tester) async {
    final c = await _boot(tester, language: 'en');
    final router = c.read(routerProvider);
    final scanner = c.read(scannerServiceProvider);
    router.go('/goods-receipt');
    await _settle(tester);
    scanner.submit(c.read(demoBarcodesProvider).gs1Ident('41UGB5000M-0132', container: 'L', batch: '150923-01', qty: 2.5).code);
    await _settle(tester);
    scanner.submit('MGS9099');
    await _settle(tester);
    scanner.submit('01-RECV');
    await _settle(tester);
    scanner.submit(c.read(demoBarcodesProvider).gs1Ident('41UGB5100M-0133', container: 'L', batch: '110923-04', qty: 2.5).code);
    await _settle(tester);
    scanner.submit(c.read(demoBarcodesProvider).gs1('BRG-2001', count: 4).code);
    await _settle(tester);
    await _shot(tester, 'gr');
    for (final (r, n) in [('/picking/8815', 'pick'), ('/goods-receipt-po/519', 'grpo'), ('/transfer-from-request/704', 'tfr'), ('/delivery/8810', 'delivery')]) {
      router.go(r);
      await _settle(tester);
      await _shot(tester, n);
    }
  });
}
