import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mwm_app/app/theme/app_theme.dart';
import 'package:mwm_app/core/scanner/scan_feedback.dart';
import 'package:mwm_app/core/widgets/posting.dart';
import 'package:mwm_app/l10n/app_localizations.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/repositories/document_repositories.dart';
import 'package:mwm_app/shared/repositories/service_layer/service_layer_client.dart';

final _userProvider = Provider<String>((_) => 'manager');

/// Stands in for a workflow page (picking, delivery, ...): the review is
/// filled from this page's `ref`.
class _WorkflowPage extends ConsumerStatefulWidget {
  const _WorkflowPage({this.returnTo, this.partial = false});
  final String? returnTo;
  final bool partial;

  @override
  ConsumerState<_WorkflowPage> createState() => _WorkflowPageState();
}

class _WorkflowPageState extends ConsumerState<_WorkflowPage> {
  Future<void> _review() => showTransactionReview(
        context,
        TransactionReviewPage(
          title: 'Picking',
          object: SapObject.pickList,
          issues: const [],
          lines: const [],
          facts: [ReviewFact('Picker', ref.read(_userProvider), icon: Icons.person_outline_rounded)],
          postLabel: 'Save pick',
          returnTo: widget.returnTo,
          onPost: () async {
            // Longer than the confirmation dialog's exit animation, as a real
            // post is. Only then is the review itself the route on top, which
            // the navigation animates out (and rebuilds) instead of dropping.
            await Future<void>.delayed(const Duration(seconds: 1));
            return PostingResult(
              object: SapObject.pickList,
              docNum: 7,
              postedAt: DateTime(2026),
              lineCount: 1,
              quantity: 1,
              partial: widget.partial,
            );
          },
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(children: [const Text('workflow'), TextButton(onPressed: _review, child: const Text('review'))]),
      );
}

Future<void> _postFromReview(WidgetTester tester, {String? returnTo, bool partial = false}) async {
  final router = GoRouter(
    initialLocation: '/home',
    routes: [
      GoRoute(
        path: '/home',
        builder: (context, _) =>
            Scaffold(body: TextButton(onPressed: () => context.push('/list'), child: const Text('dashboard'))),
      ),
      GoRoute(
        path: '/list',
        builder: (context, _) =>
            Scaffold(appBar: AppBar(), body: TextButton(onPressed: () => context.push('/list/1'), child: const Text('document'))),
        routes: [GoRoute(path: ':id', builder: (_, _) => _WorkflowPage(returnTo: returnTo, partial: partial))],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(ProviderScope(
    overrides: [scanFeedbackProvider.overrideWithValue(const ScanFeedback(haptics: false, sound: false))],
    child: MaterialApp.router(
      theme: AppTheme.light(),
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      routerConfig: router,
    ),
  ));
  await tester.pumpAndSettle();

  await tester.tap(find.text('dashboard'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('document'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('review'));
  await tester.pumpAndSettle();
  expect(find.text('manager'), findsOneWidget);

  await tester.tap(find.text('Save pick'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Save pick').last); // confirmation dialog
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500)); // dialog closed, still posting
  await tester.pump(const Duration(seconds: 1)); // posted
  await tester.pumpAndSettle();

  expect(tester.takeException(), isNull);
  expect(find.byType(TransactionReviewPage), findsNothing);
}

void main() {
  testWidgets('posting with returnTo goes back to the list, keeping the dashboard below it', (tester) async {
    await _postFromReview(tester, returnTo: '/list');
    expect(find.text('document'), findsOneWidget);
    expect(find.text('workflow'), findsNothing);

    // The list was not rebuilt as the only page: back still reaches the dashboard.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('dashboard'), findsOneWidget);
  });

  testWidgets('posting without returnTo closes the review back to the workflow page', (tester) async {
    await _postFromReview(tester);
    expect(find.text('workflow'), findsOneWidget);
  });

  testWidgets('the saved pick list number is shown for a few seconds', (tester) async {
    await _postFromReview(tester, returnTo: '/list');
    expect(find.text('Pick list No 7 successfully saved'), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Pick list No 7 successfully saved'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Pick list No 7 successfully saved'), findsNothing);
  });

  testWidgets('a pick saved with lines still open says it was saved as partial', (tester) async {
    await _postFromReview(tester, returnTo: '/list', partial: true);
    expect(find.text('Pick list No 7 partially saved successfully'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  group('a posting that fails', () {
    /// Posts from the review, which ends with [error].
    Future<void> review(WidgetTester tester, Object error) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [scanFeedbackProvider.overrideWithValue(const ScanFeedback(haptics: false, sound: false))],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showTransactionReview(
                context,
                TransactionReviewPage(
                  title: 'Goods Receipt',
                  object: SapObject.goodsReceipt,
                  issues: const [],
                  lines: const [],
                  postLabel: 'Save',
                  onPost: () async => throw error,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save').last);
      await tester.pumpAndSettle();
    }

    const lost = SapException('Service Layer is not reachable', failure: 'proxy-502');
    for (final (name, error, title, text) in [
      ('not saved', UnansweredException(lost, SavedInSap.no), 'Not saved in SAP', 'is not in SAP'),
      ('looked up next time', UnansweredException(lost, SavedInSap.checkedNext), 'No answer from SAP', 'looks in SAP first'),
      ('not known', UnansweredException(lost, SavedInSap.unknown), 'No answer from SAP', 'Look in SAP before'),
      ('no answer in Picking', lost, 'No answer from SAP', 'looks in SAP first'),
      (
        'refused at the second try',
        const SapException('Batch is locked', code: -4, status: 400, failure: 'proxy-502'),
        'No answer from SAP',
        'Batch is locked',
      ),
      (
        'refused the stock it needs, not the document',
        QueryNotPermittedException(const SapException('You are not permitted - Pick List', code: -6006, status: 403)),
        'No permission in SAP',
        '"Service Layer SQL Query"',
      ),
      (
        'refused',
        const SapException('Batch is locked', code: -4, status: 400),
        'SAP Business One rejected the posting',
        'Batch is locked',
      ),
    ]) {
      testWidgets('$name: stays open and says so', (tester) async {
        await review(tester, error);
        expect(find.text(title), findsOneWidget);
        expect(find.textContaining(text), findsOneWidget);

        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(find.byType(TransactionReviewPage), findsOneWidget);
      });
    }

    testWidgets('saved before: names the document and closes, as the list has changed', (tester) async {
      await review(tester, PostedBeforeException(
              PostingResult(
                object: SapObject.goodsReceipt,
                docNum: 1041,
                postedAt: DateTime(2026),
                lineCount: 1,
                quantity: 1,
              ),
              const []));
      expect(find.text('The last posting is in SAP'), findsOneWidget);
      expect(find.textContaining('Goods Receipt No 1041'), findsOneWidget);

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.byType(TransactionReviewPage), findsNothing);
    });
  });
}
