import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/app/theme/app_theme.dart';
import 'package:mwm_app/core/widgets/quantity.dart';
import 'package:mwm_app/l10n/app_localizations.dart';

/// Opens the keypad, taps [keys] and confirms; returns what it gave back.
Future<double?> _enter(WidgetTester tester, List<String> keys, {bool allowDecimal = true}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);

  double? result;
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    locale: const Locale('en'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async => result = await showQuantityKeypad(context, title: 'ITEM', allowDecimal: allowDecimal),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  for (final k in keys) {
    await tester.tap(find.text(k).last);
    await tester.pump();
  }
  await tester.tap(find.text('Confirm quantity'));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('a decimal quantity like 2.5 can be typed', (tester) async {
    expect(await _enter(tester, ['2', '.', '5']), 2.5);
  });

  testWidgets('decimals stop at three places', (tester) async {
    expect(await _enter(tester, ['1', '.', '2', '3', '4', '5']), 1.234);
  });

  testWidgets('serial-managed items get no decimal key', (tester) async {
    expect(await _enter(tester, ['3', '5'], allowDecimal: false), 35);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('.'), findsNothing);
  });
}
