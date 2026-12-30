import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mwm_app/app/theme/app_theme.dart';
import 'package:mwm_app/core/widgets/document_card.dart';
import 'package:mwm_app/core/widgets/posting.dart';
import 'package:mwm_app/features/goods_receipt_po/application/grpo_controller.dart';
import 'package:mwm_app/features/goods_receipt_po/presentation/po_list_page.dart';
import 'package:mwm_app/features/goods_receipt_po/presentation/po_receipt_page.dart';
import 'package:mwm_app/features/stock_transfer/application/transfer_from_request_controller.dart';
import 'package:mwm_app/features/stock_transfer/presentation/transfer_from_request_list_page.dart';
import 'package:mwm_app/features/stock_transfer/presentation/transfer_from_request_page.dart';
import 'package:mwm_app/l10n/app_localizations.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/stock.dart';
import 'package:mwm_app/shared/state/scan_drafts.dart';
import 'package:mwm_app/shared/transaction/doc_draft.dart';
import 'package:mwm_app/shared/validation/validators.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/paused_docs.dart';

/// The scan indicator animates forever, so time is stepped instead.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const _bin = LocationRef('FGS', 'FGS1');
final _at = DateTime(2026, 12, 27, 12, 31);

/// 3 of K in batch X1 and 2 of P, scanned into FGS1 of document [n].
DocDraft<ReceiptRow> _receipt(int n, UnansweredPost<ReceiptRow>? unanswered) => DocDraft(
      docEntry: n,
      docNum: 500 + n,
      title: 'Farbenwerk Nr. $n',
      changedAt: _at,
      rows: _receiptRows,
      items: const {0: 'K', 1: 'P'},
      destination: _bin,
      unanswered: unanswered,
    );
const _receiptRows = [
  ReceiptRow(id: 1, lineNum: 0, draft: ReceiptLineDraft(quantity: 3, batch: 'X1'), to: _bin),
  ReceiptRow(id: 2, lineNum: 1, draft: ReceiptLineDraft(quantity: 2), to: _bin),
];

DocDraft<TransferRow> _transfer(int n, UnansweredPost<TransferRow>? unanswered) => DocDraft(
      docEntry: n,
      docNum: n,
      title: 'MGS → FGS',
      changedAt: _at,
      rows: _transferRows,
      items: const {0: 'K', 1: 'P'},
      destination: _bin,
      unanswered: unanswered,
    );
const _transferRows = [
  TransferRow(id: 1, lineNum: 0, quantity: 3, fromBin: 'MGS1', to: _bin, batch: 'X1'),
  TransferRow(id: 2, lineNum: 1, quantity: 2, fromBin: 'MGS1', to: _bin),
];

typedef _Module = ({
  String name,
  Widget list,
  Widget Function(int docEntry) page,

  /// Puts scans on the device, sent without an answer when [sent].
  Future<void> Function(ProviderContainer c, int docEntry, {bool sent}) keep,
  Map<int, DocDraft> Function(ProviderContainer c) drafts,
  int Function(ProviderContainer c) rows,
  /// The number a document is listed by.
  int Function(int docEntry) num,
  String openLabel,

  /// As named in a question.
  String place,
});

final _modules = <_Module>[
  (
    name: 'GR from Order',
    list: const PoListPage(),
    page: (n) => PoReceiptPage(docEntry: n),
    keep: (c, n, {sent = false}) => c.read(receiptDraftsProvider.notifier).put(c.read(scanDraftOwnerProvider),
        _receipt(n, sent ? const UnansweredPost(open: {0: 10, 1: 5}, rows: _receiptRows) : null)),
    drafts: (c) => c.read(receiptDraftsProvider),
    rows: (c) => c.read(grpoControllerProvider(7)).requireValue.rows.length,
    num: (n) => 500 + n,
    openLabel: 'Open order',
    place: 'FGS1 · X1',
  ),
  (
    name: 'Stock Transfer from Picklist',
    list: const TransferFromRequestListPage(),
    page: (n) => TransferFromRequestPage(absEntry: n),
    keep: (c, n, {sent = false}) => c.read(transferDraftsProvider.notifier).put(c.read(scanDraftOwnerProvider),
        _transfer(n, sent ? const UnansweredPost(open: {0: 10, 1: 5}, rows: _transferRows) : null)),
    drafts: (c) => c.read(transferDraftsProvider),
    rows: (c) => c.read(transferFromRequestProvider(7)).requireValue.rows.length,
    num: (n) => n,
    openLabel: 'Open pick list',
    place: 'MGS1 → FGS1 · X1',
  ),
];

/// The overviews and scan pages of the two documents that can be paused.
void main() {
  for (final m in _modules) {
    group(m.name, () {
      late Sap sap;
      late ProviderContainer container;
      late AppLocalizations l;
      setUp(() => sap = Sap());

      /// The overview, with scans kept of [kept]. The test font is far wider
      /// than a real one, so only [small] is the size of a small handheld.
      Future<void> pump(WidgetTester tester, List<int> kept,
          {bool sent = false, bool small = false, double height = 1280, Locale locale = const Locale('en')}) async {
        tester.view.physicalSize = Size(small ? 720 : 1000, height);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        container = ProviderContainer(overrides: sap.overrides(await SharedPreferences.getInstance()));
        addTearDown(container.dispose);
        for (final n in kept) {
          await m.keep(container, n, sent: sent);
        }
        l = await AppLocalizations.delegate.load(locale);
        final base = m.list is PoListPage ? '/goods-receipt-po' : '/transfer-from-request';
        final router = GoRouter(initialLocation: base, routes: [
          GoRoute(
            path: base,
            builder: (_, _) => m.list,
            routes: [GoRoute(path: ':id', builder: (_, s) => m.page(int.parse(s.pathParameters['id']!)))],
          ),
        ]);
        addTearDown(router.dispose);
        await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.light(),
            locale: locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            routerConfig: router,
          ),
        ));
        await _settle(tester);
      }

      Future<void> tap(WidgetTester tester, Finder what) async {
        await tester.ensureVisible(what);
        await tester.tap(what);
        await _settle(tester);
      }

      Future<void> open(WidgetTester tester, int docNum) => tap(
          tester, find.byWidgetPredicate((w) => w is DocumentCard && w.docNum == docNum));

      List<int> listed(WidgetTester tester) =>
          [for (final c in tester.widgetList<DocumentCard>(find.byType(DocumentCard))) c.docNum];

      /// F3, then Post and its confirmation.
      Future<void> post(WidgetTester tester) async {
        await tap(tester, find.text('F3'));
        expect(find.byType(TransactionReviewPage), findsOneWidget);
        await tap(tester, find.text(l.postDocument));
        await tap(tester, find.text(l.post));
      }

      testWidgets('the overview marks paused documents and filters them', (tester) async {
        await pump(tester, [7]);
        expect(listed(tester), [m.num(7), m.num(8)]);
        expect(find.text('Paused · 2'), findsOneWidget);
        await tap(tester, find.text('Paused'));
        expect(listed(tester), [m.num(7)]);

        await tester.enterText(find.byType(TextField), 'nothing like it');
        await _settle(tester);
        expect(listed(tester), isEmpty);
        expect(find.text('Nothing paused'), findsOneWidget);
      });

      testWidgets('the last document scrolls clear of the Android buttons', (tester) async {
        // 48 dp of ◁ ○ □ over the app, as on a Honeywell.
        tester.view.padding = tester.view.viewPadding = const FakeViewPadding(bottom: 96);
        sap.listed = [for (var n = 1; n <= 12; n++) n];
        await pump(tester, [], height: 1200);
        await tester.fling(find.byType(DocumentCard).first, const Offset(0, -5000), 5000);
        await _settle(tester);
        expect(listed(tester).last, m.num(12));
        expect(tester.getRect(find.byType(DocumentCard).last).bottom, lessThanOrEqualTo(600 - 48));
      });

      testWidgets('resuming brings the scans back; Back says they are kept', (tester) async {
        await pump(tester, [7], height: 2400);
        await open(tester, m.num(7));
        expect(find.text('2 scans from Dec 27, 2026 · 12:31 restored'), findsOneWidget);
        expect(find.byKey(const ValueKey('row-1')), findsOneWidget);
        expect(find.byKey(const ValueKey('row-2')), findsOneWidget);
        await tester.pageBack();
        await _settle(tester);
        expect(find.text('Paused: 2 scans are kept on this device'), findsOneWidget);
        expect(listed(tester), [m.num(7), m.num(8)]);
        expect(m.drafts(container)[7]!.rows, hasLength(2));
      });

      testWidgets('Back without scans says nothing', (tester) async {
        await pump(tester, []);
        await open(tester, m.num(7));
        await tester.pageBack();
        await _settle(tester);
        expect(find.byType(SnackBar), findsNothing);
        expect(m.drafts(container), isEmpty);
      });

      testWidgets('posting ends the pause and goes back to the overview', (tester) async {
        await pump(tester, [7], height: 2400);
        await open(tester, m.num(7));
        await post(tester);
        expect(sap.posted, hasLength(1));
        expect(listed(tester), [m.num(7), m.num(8)]);
        expect(find.textContaining('4711'), findsOneWidget);
        expect(find.textContaining('Paused'), findsOneWidget, reason: 'only the filter');
        expect(m.drafts(container), isEmpty);
      });

      testWidgets('a document SAP saved without answering is not posted twice', (tester) async {
        await pump(tester, [7], height: 2400);
        await open(tester, m.num(7));
        sap.reply = Reply.savedSilently;
        await post(tester);
        expect(find.text(l.noAnswerTitle), findsOneWidget);
        await tap(tester, find.text('OK'));
        // Pressed again on the same review.
        sap.reply = Reply.ok;
        await tap(tester, find.text(l.postDocument));
        await tap(tester, find.text(l.post));
        expect(sap.posted, hasLength(1));
        expect(find.text(l.alreadyInSap), findsOneWidget);
        expect(listed(tester), [m.num(7), m.num(8)]);
        expect(m.drafts(container), isEmpty);
      });

      testWidgets('scans on a line SAP changed are named, then dropped', (tester) async {
        sap.items[0] = 'S';
        await pump(tester, [7]);
        await open(tester, m.num(7));
        expect(find.text(l.docScansGoneTitle), findsOneWidget);
        expect(find.text(m.place), findsOneWidget);
        // Neither Back nor a tap beside it closes it.
        await tester.binding.handlePopRoute();
        await tester.tapAt(const Offset(5, 5));
        await _settle(tester);
        expect(find.text(l.docScansGoneTitle), findsOneWidget);
        await tap(tester, find.text('OK'));
        expect(find.text(l.docScansGoneTitle), findsNothing);
        expect(m.drafts(container)[7]!.rows, hasLength(1));
      });

      for (final (label, left) in [('In SAP: remove them here', 0), ('Not in SAP: keep them', 2)]) {
        testWidgets('scans SAP may already hold are asked about: "$label"', (tester) async {
          sap.open[0] = 4;
          await pump(tester, [7], sent: true);
          await open(tester, m.num(7));
          expect(find.text(l.scansUnsureTitle), findsOneWidget);
          expect(find.text('K\nOpen in SAP now: 4 of 10'), findsOneWidget);
          await tap(tester, find.text(label));
          expect(find.text(l.scansUnsureTitle), findsNothing);
          expect(m.rows(container), left);
          expect(m.drafts(container)[7]?.rows.length ?? 0, left);
        });
      }

      testWidgets('found out while posting, they are asked about back on the scan page', (tester) async {
        await pump(tester, [7], height: 2400);
        await open(tester, m.num(7));
        sap.reply = Reply.savedSilently;
        await post(tester);
        await tap(tester, find.text('OK'));
        sap
          ..reply = Reply.ok
          ..open[0] = 4;
        await tap(tester, find.text(l.postDocument));
        await tap(tester, find.text(l.post));
        expect(find.text(unansweredChanged), findsOneWidget);
        expect(find.text(l.scansUnsureTitle), findsNothing);
        await tap(tester, find.text('OK'));
        expect(find.byType(TransactionReviewPage), findsOneWidget);
        await tester.pageBack();
        await _settle(tester);
        expect(find.text(l.scansUnsureTitle), findsOneWidget);
        await tap(tester, find.text(l.scansAreInSap));
        expect(m.rows(container), 0);
        expect(sap.posted, hasLength(1));
      });

      testWidgets('one SAP closed can still be opened, or its scans deleted', (tester) async {
        sap.listed = [8];
        await pump(tester, [7]);
        expect(listed(tester), [m.num(7), m.num(8)]);
        expect(find.text('Not open in SAP'), findsOneWidget);
        await open(tester, m.num(7));
        expect(find.text(m.place), findsOneWidget);
        // Closed without an answer, nothing happens.
        await tester.binding.handlePopRoute();
        await _settle(tester);
        expect(listed(tester), [m.num(7), m.num(8)]);

        await open(tester, m.num(7));
        await tap(tester, find.text(m.openLabel));
        expect(m.rows(container), 2);
        await tester.pageBack();
        await _settle(tester);
        await open(tester, m.num(7));
        await tap(tester, find.text('Delete scans'));
        expect(listed(tester), [m.num(8)]);
        expect(m.drafts(container), isEmpty);
      });

      for (final locale in AppLocalizations.supportedLocales) {
        testWidgets('everything fits a small handheld in ${locale.languageCode}', (tester) async {
          sap.listed = [7];
          // Lowered in SAP.
          sap.open.addAll({0: 1, 1: 1});
          sap.ordered.addAll({0: 1, 1: 1});
          sap.stock['K'] = const [StockRecord(itemCode: 'K', warehouseCode: 'MGS', binCode: 'MGS1', quantity: 1, batch: 'X1')];
          sap.stock['P'] = const [];
          await pump(tester, [7, 9], sent: true, small: true, locale: locale);
          expect(find.text(l.statusNotOpenInSap), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tap(tester, find.text(l.statusPaused));
          expect(tester.takeException(), isNull);

          await open(tester, m.num(9));
          expect(find.text(l.deleteScans), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.binding.handlePopRoute();
          await _settle(tester);

          // Unsure of all, and then too much on both lines.
          await open(tester, m.num(7));
          expect(find.text(l.scansUnsureTitle), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tap(tester, find.text(l.scansNotInSap));
          await tester.dragUntilVisible(
            find.byKey(const ValueKey('row-2')),
            find.byWidgetPredicate((w) => w is ListView && w.controller != null),
            const Offset(0, -100),
          );
          await _settle(tester);
          expect(find.text(l.pickOverLine('1 Pcs')), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.binding.handlePopRoute();
          await _settle(tester);
          expect(find.text(l.pausedToast(2)), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    });
  }
}
