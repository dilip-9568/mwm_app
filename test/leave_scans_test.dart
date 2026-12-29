import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/app/theme/app_theme.dart';
import 'package:mwm_app/core/scanner/scan_notice.dart';
import 'package:mwm_app/l10n/app_localizations.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/transaction/tx_session_controller.dart';
import 'package:mwm_app/shared/transaction/tx_session_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/paused_docs.dart';

/// The scan indicator animates forever, so time is stepped instead.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The pages without a document in SAP keep nothing once they are left.
void main() {
  late Sap sap;
  late AppLocalizations l;
  late ProviderContainer container;

  /// [kind]'s page, opened from another one, with K scanned [scans] times.
  Future<void> open(WidgetTester tester, TxKind kind,
      {int scans = 2, double width = 720, Locale locale = const Locale('en')}) async {
    tester.view.physicalSize = Size(width, 1280);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    sap = Sap();
    container = ProviderContainer(overrides: sap.overrides(await SharedPreferences.getInstance()));
    addTearDown(container.dispose);
    l = await AppLocalizations.delegate.load(locale);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TxSessionPage(kind: kind))),
            child: const Text('Menu'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Menu'));
    await _settle(tester);
    final c = container.read(txSessionProvider(kind).notifier);
    if (kind.usesSource) await c.handleScan('MGS1');
    if (kind.usesTarget) await c.handleScan('FGS1');
    for (var i = 0; i < scans; i++) {
      expect(await c.handleScan('K/X1'), ScanTone.success);
    }
    await _settle(tester);
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await _settle(tester);
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await _settle(tester);
  }

  for (final kind in TxKind.values) {
    testWidgets('${kind.name}: leaving with scans asks first', (tester) async {
      await open(tester, kind);
      await back(tester);
      expect(find.text('Leave without saving?'), findsOneWidget);
      expect(find.text('2 scanned lines are not in SAP yet. They will be lost if you leave now.'), findsOneWidget);

      // Neither answer that keeps the page loses a scan.
      await tap(tester, 'Cancel');
      expect(find.byType(TxSessionPage), findsOneWidget);
      await back(tester);
      await back(tester);
      expect(find.text('Leave without saving?'), findsNothing);
      expect(container.read(txSessionProvider(kind)).lines, hasLength(2));

      // The arrow in the title bar asks the same.
      await tester.tap(find.byType(BackButton));
      await _settle(tester);
      await tap(tester, 'Leave');
      expect(find.byType(TxSessionPage), findsNothing);
      expect(find.text('Menu'), findsOneWidget);
    });

    testWidgets('${kind.name}: leaving without scans does not ask', (tester) async {
      await open(tester, kind, scans: 0);
      await back(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(TxSessionPage), findsNothing);
    });

    if (kind == TxKind.transferRequest) continue; // Posting it leaves the page.
    testWidgets('${kind.name}: once posted, leaving does not ask', (tester) async {
      // The review's form is too wide for a handheld in the test font.
      await open(tester, kind, width: 1000);
      await tap(tester, 'F3');
      await tester.ensureVisible(find.text(l.postDocument));
      await tap(tester, l.postDocument);
      await tap(tester, l.post);
      expect(sap.posted, hasLength(1));
      expect(find.byType(TxSessionPage), findsOneWidget);
      await back(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(TxSessionPage), findsNothing);
    });
  }

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('the question fits a small handheld in ${locale.languageCode}', (tester) async {
      await open(tester, TxKind.goodsIssue, scans: 1, locale: locale);
      await back(tester);
      expect(find.text(l.leaveScansTitle), findsOneWidget);
      expect(find.text(l.leaveScansMessage(1)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
