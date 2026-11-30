import 'dart:convert';
import 'dart:io';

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

List<String> _routes(ProviderContainer c) {
  final bin = c.read(mockStoreProvider).countings[801]!.bins.first;
  return [
    '/home',
    '/home/activity',
    '/goods-receipt',
    '/goods-receipt-po',
    '/goods-receipt-po/512',
    '/picking',
    '/picking/8812',
    '/delivery',
    '/delivery/8810',
    '/goods-issue',
    '/stock-transfer',
    '/transfer-request',
    '/transfer-request/new',
    '/transfer-from-request',
    '/transfer-from-request/701',
    '/stock-take',
    '/stock-take/801',
    '/stock-take/801/bin/$bin',
    '/barcode-info',
    '/stock-info',
    '/stock-info/BRG-2001',
    '/label-print',
    '/settings',
  ];
}

void main() {
  for (final lang in ['en', 'de', 'hu']) {
    testWidgets('every screen renders on a 360 dp device ($lang)', (tester) async {
      final c = await _boot(tester, language: lang, theme: lang == 'de' ? ThemeMode.dark : ThemeMode.light);
      final router = c.read(routerProvider);
      expect(router.routerDelegate.currentConfiguration.uri.path, '/home');
      for (final route in _routes(c)) {
        router.go(route);
        await _settle(tester);
        expect(tester.takeException(), isNull, reason: 'Exception while rendering $route');
      }
    });
  }

  testWidgets('dashboard menu fits on screen without scrolling', (tester) async {
    await _boot(tester, language: 'en');
    final lastTile = find.ancestor(of: find.text('Label Printing'), matching: find.byType(AppCard));
    expect(lastTile, findsOneWidget);
    expect(tester.getRect(lastTile).bottom, lessThanOrEqualTo(760));
    // Header shows the device's battery and network.
    expect(find.text('82%'), findsOneWidget);
    expect(find.byIcon(Icons.wifi_rounded), findsOneWidget);
  });

  testWidgets('dashboard handles large system font', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final c = await _boot(tester, language: 'de');
    final router = c.read(routerProvider);
    for (final route in ['/home', '/goods-receipt', '/picking/8812', '/stock-info']) {
      router.go(route);
      await _settle(tester);
      expect(tester.takeException(), isNull, reason: 'Exception at 1.3× text in $route');
    }
    router.go('/home');
    await _settle(tester);
    // At 1.3× text the tiles hit their minimum size, so the last row scrolls.
    await tester.ensureVisible(find.text('Bestandsdaten'));
    await tester.pump();
    await tester.tap(find.text('Bestandsdaten'));
    await _settle(tester);
    // The dashboard has no AppBar, so this title proves Stock Info opened.
    expect(find.descendant(of: find.byType(AppBar), matching: find.text('Bestandsdaten')), findsOneWidget);
  });

  testWidgets('demo scanning drives workflows', (tester) async {
    final c = await _boot(tester, language: 'en');
    final router = c.read(routerProvider);
    final scanButton = find.byTooltip('Simulate a scan with the next demo barcode (F2)');

    for (final route in ['/stock-transfer', '/goods-receipt', '/picking/8812', '/goods-receipt-po/512', '/delivery/8810', '/barcode-info']) {
      router.go(route);
      await _settle(tester);
      for (var i = 0; i < 4; i++) {
        await tester.tap(scanButton);
        await _settle(tester);
        // Info-mode and barcode sheets may open; close any modal before the next scan.
        if (find.byType(BottomSheet).evaluate().isNotEmpty) {
          Navigator.of(tester.element(find.byType(BottomSheet))).pop();
          await _settle(tester);
        }
      }
      expect(tester.takeException(), isNull, reason: 'Exception while scanning in $route');
    }

    router.go('/stock-transfer');
    await _settle(tester);
    await tester.tap(scanButton);
    await _settle(tester);
    await tester.tap(scanButton);
    await _settle(tester);
    await tester.tap(scanButton);
    await _settle(tester);
    expect(find.textContaining('BRG-2001'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('scan-action-save')));
    await _settle(tester);
    expect(find.text('Post document'), findsOneWidget);
    await tester.tap(find.text('Post document'));
    await _settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Post'));
    await tester.pump(const Duration(seconds: 2));
    await _settle(tester);
    // Posting returns straight to the dashboard with a toast naming the document.
    expect(find.textContaining('Posted successfully'), findsOneWidget);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/home');
    expect(tester.takeException(), isNull);
  });

  testWidgets('app-bar scanner icon arms one info scan; header lock releases the bin', (tester) async {
    final c = await _boot(tester, language: 'en');
    c.read(routerProvider).go('/goods-receipt');
    await _settle(tester);
    final scanner = c.read(scannerServiceProvider);
    final provider = txSessionProvider(TxKind.goodsReceipt);

    // Armed: the bin scan only opens barcode info and sets nothing.
    await tester.tap(find.byType(ScanIndicator));
    await _settle(tester);
    scanner.submit('01-RECV');
    await _settle(tester);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(c.read(provider).to, isNull);
    Navigator.of(tester.element(find.byType(BottomSheet))).pop();
    await _settle(tester);

    // Disarmed again: the same scan now locks the bin into ⊕.
    scanner.submit('01-RECV');
    await _settle(tester);
    expect(c.read(provider).to?.binCode, '01-RECV');
    expect(c.read(provider).locked, isTrue);

    await tester.tap(find.byTooltip('Unlock location'));
    await _settle(tester);
    expect(c.read(provider).locked, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bottom bar: Save · Remove all · Remove selected row, as in the legacy app', (tester) async {
    final c = await _boot(tester, language: 'en');
    c.read(routerProvider).go('/goods-receipt');
    await _settle(tester);
    final provider = txSessionProvider(TxKind.goodsReceipt);
    final save = find.byKey(const ValueKey('scan-action-save'));
    final removeAll = find.byKey(const ValueKey('scan-action-remove-all'));
    final removeOne = find.byKey(const ValueKey('scan-action-remove-selected'));
    FilledButton button(Finder f) => tester.widget<FilledButton>(find.descendant(of: f, matching: find.byType(FilledButton)));

    // Empty list: all three are greyed out.
    expect(button(save).onPressed, isNull);
    expect(button(removeAll).onPressed, isNull);
    expect(button(removeOne).onPressed, isNull);

    final scanButton = find.byTooltip('Simulate a scan with the next demo barcode (F2)');
    for (var i = 0; i < 3; i++) {
      await tester.tap(scanButton);
      await _settle(tester);
    }
    final before = c.read(provider).lines.length;
    expect(before, greaterThan(1));
    expect(c.read(provider).selectedId, isNotNull);
    expect(button(save).onPressed, isNotNull);

    // Remove selected row asks first, then removes just that row.
    await tester.tap(removeOne);
    await _settle(tester);
    expect(find.text('Remove selected row?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await _settle(tester);
    expect(c.read(provider).lines.length, before - 1);

    // Remove all asks first, then clears the screen.
    await tester.tap(removeAll);
    await _settle(tester);
    expect(find.text('Remove all rows?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove all'));
    await _settle(tester);
    expect(c.read(provider).lines, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
