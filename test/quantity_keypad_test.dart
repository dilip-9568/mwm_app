import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/app/theme/app_theme.dart';
import 'package:mwm_app/core/widgets/quantity.dart';
import 'package:mwm_app/l10n/app_localizations.dart';

/// Opens the keypad, taps [keys] and confirms; returns what it gave back.
/// [buttonBar]: height of the Android bar with ◁ ○ □, drawn over the app.
Future<double?> _enter(
  WidgetTester tester,
  List<String> keys, {
  bool allowDecimal = true,
  Size physicalSize = const Size(1080, 2400),
  double devicePixelRatio = 2.5,
  double? max,
  double step = 1,
  double initial = 0,
  double buttonBar = 0,
}) async {
  tester.view.physicalSize = physicalSize;
  tester.view.devicePixelRatio = devicePixelRatio;
  final bars = FakeViewPadding(top: 24 * devicePixelRatio, bottom: buttonBar * devicePixelRatio);
  tester.view.padding = bars;
  tester.view.viewPadding = bars;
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
          onPressed: () async => result = await showQuantityKeypad(
            context,
            title: 'ITEM',
            subtitle: 'Item description',
            initial: initial,
            max: max,
            maxLabel: max == null ? null : 'Required 50',
            uom: 'Kg',
            allowDecimal: allowDecimal,
            step: step,
          ),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  for (final k in keys) {
    await tester.tap(k == '⌫' ? find.byIcon(Icons.backspace_outlined) : find.text(k).last);
    await tester.pump();
  }
  final confirm = find.text('Confirm quantity');
  final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
  final button = find.ancestor(of: confirm, matching: find.bySubtype<FilledButton>());
  expect(tester.getRect(button).bottom, lessThanOrEqualTo(screen.height - buttonBar),
      reason: 'confirm button must be on screen, above the Android buttons');
  await tester.tap(confirm);
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('+1 is one scanned pack: a 2.5 kg tin goes 2.5 → 5', (tester) async {
    expect(await _enter(tester, ['+1', '+1'], step: 2.5), 5);
  });

  testWidgets('+5 is five scanned packs of 2.5 kg', (tester) async {
    expect(await _enter(tester, ['+5'], step: 2.5), 12.5);
  });

  testWidgets('without a scanned pack the chips add 1, 5, 10 and 100', (tester) async {
    expect(await _enter(tester, ['+1', '+5']), 6);
  });

  testWidgets('a decimal quantity like 2.5 can be typed', (tester) async {
    expect(await _enter(tester, ['2', '.', '5']), 2.5);
  });

  testWidgets('⌫ takes one digit off the quantity shown, it does not clear it', (tester) async {
    expect(await _enter(tester, ['⌫'], initial: 25), 2);
  });

  testWidgets('⌫ on a decimal takes the point off with its last digit', (tester) async {
    expect(await _enter(tester, ['⌫'], initial: 2.5), 2);
  });

  testWidgets('a digit typed first still replaces the quantity shown', (tester) async {
    expect(await _enter(tester, ['7'], initial: 25), 7);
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

  testWidgets('confirm button stays on screen on a small handheld', (tester) async {
    // 480x800 px at 1.5x = 320x533 dp, like the A015 scanner.
    expect(
      await _enter(tester, ['5', '0'], physicalSize: const Size(480, 800), devicePixelRatio: 1.5, max: 50),
      50,
    );
  });

  for (final max in [null, 50.0]) {
    testWidgets('a Honeywell shows every key and the confirm button above its Android buttons, max $max',
        (tester) async {
      // 360x600 dp with a 48 dp button bar.
      expect(
        await _enter(tester, ['1', '0', '⌫', '.', '5'],
            physicalSize: const Size(720, 1200), devicePixelRatio: 2, buttonBar: 48, max: max),
        1.5,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final confirm = find.ancestor(of: find.text('Confirm quantity'), matching: find.bySubtype<FilledButton>());
      final zero = find.ancestor(of: find.text('0').last, matching: find.byType(InkWell)).first;
      expect(tester.getSize(zero).height, greaterThanOrEqualTo(40));
      expect(tester.getRect(zero).bottom, lessThanOrEqualTo(tester.getRect(confirm).top), reason: 'not cut off');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('confirm button stays above the Android buttons of a small handheld', (tester) async {
    expect(
      await _enter(tester, ['5', '+5'],
          physicalSize: const Size(480, 800), devicePixelRatio: 1.5, buttonBar: 48, max: 50),
      10,
    );
    expect(tester.takeException(), isNull);
  });
}
