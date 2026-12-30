import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/app/theme/app_theme.dart';
import 'package:mwm_app/core/widgets/feedback.dart';
import 'package:mwm_app/l10n/app_localizations.dart';
import 'package:mwm_app/shared/repositories/service_layer/service_layer_client.dart';

Future<void> _show(WidgetTester tester, Object? error) => tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: ErrorState(error: error)),
    ));

void main() {
  testWidgets('a missing SAP authorization says so in plain words', (tester) async {
    // SAP's reply to a user with No Authorisation on Pick List (SBODEMO, 2026-12-18).
    await _show(
      tester,
      const SapException('The logged-on user does not have permission to use this object.', code: -3000, status: 400),
    );

    expect(find.text('No permission in SAP'), findsOneWidget);
    expect(find.textContaining('Ask your SAP administrator'), findsOneWidget);
    // SAP's own text (which names unrelated objects) stays in the error log.
    expect(find.textContaining('does not have permission'), findsNothing);
    expect(find.text('Something went wrong'), findsNothing);
  });

  testWidgets('a refused action (-6006) is a missing authorization too', (tester) async {
    await _show(tester, const SapException('You are not permitted to perform this action', code: -6006, status: 400));

    expect(find.text('No permission in SAP'), findsOneWidget);
  });

  testWidgets('a refused saved query names the right that is missing', (tester) async {
    await _show(
        tester,
        QueryNotPermittedException(
            const SapException('You are not permitted to perform this action - Pick List', code: -6006, status: 403)));

    expect(find.text('No permission in SAP'), findsOneWidget);
    expect(find.textContaining('"Service Layer SQL Query"'), findsOneWidget);
    expect(find.textContaining('Pick List'), findsNothing);
  });

  test('a posting SAP refuses with -1 is a missing authorization of its own kind', () {
    // SAP's reply to a Goods Receipt by a user with Full Authorisation on it
    // that posts for manager (SBODEMO, 2026-12-21).
    const related = SapException('Failed to initialize object data', code: -1, status: 400);
    expect(related.notPermitted, isTrue);
    expect(related.relatedNotPermitted, isTrue);
    expect(const SapException('x', code: -6006, status: 403).relatedNotPermitted, isFalse);
    expect(const SapException('Other failure', code: -1, status: 400).notPermitted, isFalse);
    expect(const SapException('Quantity falls into negative inventory', code: -5002, status: 400).notPermitted, isFalse);
  });

  testWidgets('another SAP error shows SAP text', (tester) async {
    await _show(tester, const SapException('Invalid filter condition', code: 201, status: 400));

    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text('Invalid filter condition'), findsOneWidget);
  });

  testWidgets('other failures keep the generic message', (tester) async {
    await _show(tester, const SapException('Service Layer is not reachable'));

    expect(find.text('Something went wrong'), findsOneWidget);
    expect(find.text('The data could not be loaded. Please try again.'), findsOneWidget);
  });
}
