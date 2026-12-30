import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mwm_app/app/theme/app_theme.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/core/widgets/document_card.dart';
import 'package:mwm_app/core/widgets/posting.dart';
import 'package:mwm_app/features/picking/application/pick_drafts.dart';
import 'package:mwm_app/features/picking/application/picking_controller.dart';
import 'package:mwm_app/features/picking/presentation/pick_list_page.dart';
import 'package:mwm_app/features/picking/presentation/picking_page.dart';
import 'package:mwm_app/l10n/app_localizations.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/item.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/stock.dart';
import 'package:mwm_app/shared/repositories/document_repositories.dart';
import 'package:mwm_app/shared/repositories/inventory_repository.dart';
import 'package:mwm_app/shared/repositories/providers.dart';
import 'package:mwm_app/shared/repositories/settings_repository.dart';
import 'package:mwm_app/shared/state/scan_drafts.dart';
import 'package:mwm_app/shared/state/settings_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _ink = '41RS260-0101', _can = '02HXX000R2-0518';
const _items = {
  _ink: Item(code: _ink, description: 'Offset ink 2.5 kg tin', group: '', uom: 'Kg', gtin: '', management: ItemManagement.batch),
  _can: Item(code: _can, description: 'Empty can', group: '', uom: 'Pcs', gtin: ''),
};

class _Inventory implements InventoryRepository {
  /// On hand per bin; a bin not listed holds plenty.
  final stock = <String, double>{};

  @override
  Future<Map<String, Item>> items(Iterable<String> codes) async => _items;
  @override
  Future<List<StockRecord>> itemStockAt(String itemCode, LocationRef location) async => [
        StockRecord(
          itemCode: itemCode,
          warehouseCode: 'MGS',
          binCode: location.binCode!,
          quantity: stock[location.binCode] ?? 1000,
          batch: itemCode == _ink ? '6900000006' : null,
        ),
      ];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Picks implements PickListRepository {
  /// Open pick lists in SAP.
  var open = [3, 4];

  /// What line 0 holds in SAP.
  double inSap = 0;

  /// What the sales order needs of line 0.
  double required = 20;
  String item = _ink;

  /// The transfer request pick list 4 was released from.
  int? request;

  @override
  Future<List<PickList>> openPickLists() async => [for (final n in open) await pickList(n)];
  bool _ofRequest(int absEntry) => request != null && absEntry == 4;
  @override
  Future<PickList> pickList(int absEntry) async => PickList(
        absEntry: absEntry,
        salesOrderNum: _ofRequest(absEntry) ? 0 : 100 + absEntry,
        transferRequestNum: _ofRequest(absEntry) ? request : null,
        toWarehouse: _ofRequest(absEntry) ? 'FGS' : '',
        customer: _ofRequest(absEntry)
            ? const BusinessPartner(cardCode: '', name: '', city: '')
            : BusinessPartner(cardCode: 'C$absEntry', name: 'Druckerei Nr. $absEntry', city: ''),
        shipTo: _ofRequest(absEntry) ? '' : 'Feldkirchener Str. 15',
        pickDate: DateTime(2026),
        warehouseCode: 'MGS',
        lines: [
          PickLine(
            lineNum: 0,
            itemCode: item,
            binCode: 'MGS9099',
            defaultBin: 'MGS9099',
            requiredQty: required,
            pickedQty: inSap,
            pickedByBin: {if (inSap > 0) 'MGS9099': inSap},
            batchesByBin: {
              if (inSap > 0) 'MGS9099': {'6900000006': inSap},
            },
          ),
          const PickLine(lineNum: 1, itemCode: _can, binCode: 'MGS9099', defaultBin: 'MGS9099', requiredQty: 10),
        ],
      );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The scan indicator animates forever, so time is stepped instead.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late _Picks picks;
  late _Inventory inventory;
  late ProviderContainer container;
  late AppLocalizations l;
  setUp(() {
    picks = _Picks();
    inventory = _Inventory();
  });

  Map<int, PickDraft> drafts() => container.read(pickDraftsProvider);
  PickingState state() => container.read(pickingControllerProvider(3)).requireValue;

  /// 2 of ink and 5 cans scanned on pick list [n].
  PickDraft paused(int n, {PickAttempts? unanswered}) => PickDraft(
        absEntry: n,
        customer: 'Druckerei Nr. $n',
        changedAt: DateTime(2026, 12, 27, 12, 31),
        scans: const [
          Pick(id: 1, lineNum: 0, bin: 'MGS10802B', quantity: 2, batch: '6900000006', step: 2),
          Pick(id: 2, lineNum: 1, bin: 'MGS0101B', quantity: 5),
        ],
        items: const {0: _ink, 1: _can},
        unanswered: unanswered,
      );

  /// The pick list overview on a small handheld, with [kept] on the device.
  Future<void> pump(WidgetTester tester, List<PickDraft> kept,
      {double height = 1280, Locale locale = const Locale('en')}) async {
    tester.view.physicalSize = Size(720, height);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      inventoryRepositoryProvider.overrideWithValue(inventory),
      pickListRepositoryProvider.overrideWithValue(picks),
      barcodeParserProvider.overrideWithValue(const BarcodeParser()),
    ]);
    addTearDown(container.dispose);
    for (final d in kept) {
      await container.read(pickDraftsProvider.notifier).put(container.read(scanDraftOwnerProvider), d);
    }
    l = await AppLocalizations.delegate.load(locale);
    final router = GoRouter(initialLocation: '/picking', routes: [
      GoRoute(
        path: '/picking',
        builder: (_, _) => const PickListPage(),
        routes: [
          GoRoute(path: ':id', builder: (_, s) => PickingPage(absEntry: int.parse(s.pathParameters['id']!))),
        ],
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

  Future<void> openList(WidgetTester tester, int n) async {
    await tester.tap(find.text('Druckerei Nr. $n'));
    await _settle(tester);
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await _settle(tester);
  }

  List<int> listed(WidgetTester tester) =>
      [for (final c in tester.widgetList<DocumentCard>(find.byType(DocumentCard))) c.docNum];

  testWidgets('the overview marks paused lists and filters them', (tester) async {
    await pump(tester, [paused(3)]);
    expect(listed(tester), [3, 4]);
    expect(find.text('Paused · 2'), findsOneWidget);

    await tap(tester, 'Paused');
    expect(listed(tester), [3]);
    await container.read(pickDraftsProvider.notifier).remove(container.read(scanDraftOwnerProvider), 3);
    await _settle(tester);
    expect(listed(tester), isEmpty);
    expect(find.text('No paused pick lists'), findsOneWidget);
  });

  testWidgets('resuming brings the scans back; Back says they are kept', (tester) async {
    await pump(tester, [paused(3)], height: 2400);
    await openList(tester, 3);
    expect(find.text('2 scans from Dec 27, 2026 · 12:31 restored'), findsOneWidget);
    expect(find.text('MGS10802B'), findsOneWidget);
    expect(find.text('MGS0101B'), findsOneWidget);

    await container.read(pickingControllerProvider(3).notifier).setPickQty(state().scans.first.id, 4);
    await tester.pageBack();
    await _settle(tester);
    expect(find.text('Paused: 2 scans are kept on this device'), findsOneWidget);
    expect(find.byType(PickListPage), findsOneWidget);
    expect(drafts()[3]!.scans.first.quantity, 4);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Back without scans says nothing', (tester) async {
    await pump(tester, []);
    await openList(tester, 3);
    await tester.pageBack();
    await _settle(tester);
    expect(find.byType(SnackBar), findsNothing);
    expect(drafts(), isEmpty);
  });

  testWidgets('scans on a line SAP changed are named, then dropped', (tester) async {
    await pump(tester, [paused(3)]);
    picks.item = 'OTHER';
    await openList(tester, 3);
    expect(find.text(l.scansGoneTitle), findsOneWidget);
    expect(find.text(_ink), findsOneWidget);
    expect(find.text('MGS10802B · 6900000006'), findsOneWidget);
    // Neither Back nor a tap beside it closes it.
    await tester.binding.handlePopRoute();
    await tester.tapAt(const Offset(5, 5));
    await _settle(tester);
    expect(find.text(l.scansGoneTitle), findsOneWidget);
    expect(drafts()[3]!.scans, hasLength(2));

    await tap(tester, 'OK');
    expect(find.text(l.scansGoneTitle), findsNothing);
    expect(state().gone, isEmpty);
    expect(drafts()[3]!.scans.single.bin, 'MGS0101B');
  });

  group('scans SAP may already hold', () {
    /// Their save got no answer, and SAP holds something else since.
    final unsure = paused(3, unanswered: const PickAttempts(held: {0: []}, sent: [
      {
        0: [(bin: 'MGS10802B', quantity: 2, batch: '6900000006', serial: null)],
      },
    ]));

    testWidgets('are asked about: they are in SAP', (tester) async {
      picks.inSap = 7;
      await pump(tester, [unsure]);
      await openList(tester, 3);
      expect(find.text(l.scansUnsureTitle), findsOneWidget);
      expect(find.text('$_ink\nSAP now: 7 of 20'), findsOneWidget);
      await tap(tester, l.scansAreInSap);
      expect(find.text(l.scansUnsureTitle), findsNothing);
      expect([for (final p in state().scans) p.lineNum], [1]);
      expect(drafts()[3]!.unanswered, isNull);
    });

    testWidgets('are asked about: they are not', (tester) async {
      picks.inSap = 7;
      await pump(tester, [unsure]);
      await openList(tester, 3);
      await tap(tester, l.scansNotInSap);
      expect(state().scans, hasLength(2));
      expect(state().pickedOf(0), 9);
      expect(drafts()[3]!.unanswered, isNull);
    });
  });

  testWidgets('a paused list SAP closed can still be opened, or its scans deleted', (tester) async {
    picks.open = [4];
    await pump(tester, [paused(3)]);
    expect(listed(tester), [3, 4]);
    expect(find.text('Not open in SAP'), findsOneWidget);
    await openList(tester, 3);
    expect(find.text('MGS10802B · 6900000006'), findsOneWidget);
    // Closed without an answer, nothing happens.
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(listed(tester), [3, 4]);

    await openList(tester, 3);
    await tap(tester, 'Open pick list');
    expect(find.byType(PickingPage), findsOneWidget);
    expect(state().scans, hasLength(2));
    await tester.pageBack();
    await _settle(tester);

    await openList(tester, 3);
    await tap(tester, 'Delete scans');
    expect(listed(tester), [4]);
    expect(drafts(), isEmpty);
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('a line with too much picked in SAP is named in ${locale.languageCode}', (tester) async {
      picks
        ..open = [3]
        ..inSap = 18
        ..required = 12.5;
      await pump(tester, [paused(3)], locale: locale);
      expect(find.text(l.overPickedTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
      await openList(tester, 3);
      expect(find.text(l.overPickedTitle), findsOneWidget);
      expect(find.textContaining('• ${l.overPickedLine(_ink, '18', '12.5')}'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a list from a transfer request names it and its warehouses in ${locale.languageCode}', (tester) async {
      picks.request = 9005;
      await pump(tester, [paused(4)], locale: locale);
      expect(find.text('MGS → FGS'), findsOneWidget);
      expect(find.text(l.transferRequestRef(9005)), findsOneWidget);
      // The other list still names its customer and sales order.
      expect(find.text('Druckerei Nr. 3'), findsOneWidget);
      expect(find.text('${l.salesOrderRef(103)} · Feldkirchener Str. 15'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tap(tester, 'MGS → FGS');
      expect(find.text('MGS → FGS'), findsOneWidget);
      expect(find.textContaining(l.transferRequestRef(9005)), findsOneWidget);
      expect(find.textContaining('OWTQ 9005'), findsOneWidget);
      expect(find.textContaining('ORDR'), findsNothing);

      await tester.tap(find.byIcon(Icons.save_rounded).last);
      await _settle(tester);
      final facts = tester.widget<TransactionReviewPage>(find.byType(TransactionReviewPage)).facts;
      expect([for (final f in facts.take(3)) (f.label, f.value)],
          [(l.from, 'MGS'), (l.to, 'FGS'), (l.baseDocument, 'OWTQ 9005')]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('everything fits a small handheld in ${locale.languageCode}', (tester) async {
      picks.open = [3];
      await pump(tester, [
        paused(3, unanswered: const PickAttempts(held: {0: []}, sent: [{}])),
        paused(5),
      ], locale: locale);
      expect(tester.takeException(), isNull);

      // The dialog of a list no longer open.
      await openList(tester, 5);
      expect(find.text(l.deleteScans), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await _settle(tester);

      // Too much on line 0, and nothing left in the bin of line 1.
      picks.inSap = 19;
      inventory.stock['MGS0101B'] = 0;
      await openList(tester, 3);
      expect(find.text(l.scansUnsureTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text(l.scansNotInSap));
      await tap(tester, l.scansNotInSap);
      expect(find.text(l.noticeScansMisfit(2, 2)), findsOneWidget);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await _settle(tester);
      expect(find.text(l.pickNotInBin), findsOneWidget);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 150));
      await _settle(tester);
      expect(find.text(l.pickOverLine('1 Kg')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.text(l.pausedToast(2)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
