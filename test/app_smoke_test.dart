import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/app/app.dart';
import 'package:mwm_app/core/device/device_status.dart';
import 'package:mwm_app/shared/repositories/settings_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('first launch goes from splash to server setup, then login', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        // Platform plugins do not run in widget tests.
        batteryStatusProvider.overrideWith((ref) => Stream.value(const BatteryStatus(82))),
        networkKindProvider.overrideWith((ref) => Stream.value(NetworkKind.wifi)),
      ],
      child: const CitMwmApp(),
    ));

    expect(find.text('Hubergroup'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Server setup'), findsOneWidget);

    await tester.tap(find.text('Save and continue'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Use demo access'), findsOneWidget);

    await tester.tap(find.text('Use demo access'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 10));
    expect(find.text('MAIN MENU'), findsOneWidget);
    expect(find.byType(Scaffold), findsWidgets);
  });
}
