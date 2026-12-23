import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/app/theme/app_theme.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/core/widgets/posting.dart';
import 'package:mwm_app/features/goods_receipt_po/application/grpo_controller.dart';
import 'package:mwm_app/features/goods_receipt_po/presentation/po_receipt_page.dart';
import 'package:mwm_app/features/picking/application/picking_controller.dart';
import 'package:mwm_app/features/picking/presentation/picking_page.dart';
import 'package:mwm_app/features/stock_take/application/stock_take_controller.dart';
import 'package:mwm_app/features/stock_take/presentation/bin_count_page.dart';
import 'package:mwm_app/features/stock_transfer/application/transfer_from_request_controller.dart';
import 'package:mwm_app/features/stock_transfer/presentation/transfer_from_request_page.dart';
import 'package:mwm_app/l10n/app_localizations.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/item.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/scan_resolution.dart';
import 'package:mwm_app/shared/models/stock.dart';
import 'package:mwm_app/shared/repositories/document_repositories.dart';
import 'package:mwm_app/shared/repositories/inventory_repository.dart';
import 'package:mwm_app/shared/repositories/providers.dart';
import 'package:mwm_app/shared/repositories/settings_repository.dart';
import 'package:mwm_app/shared/state/settings_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _code = '41RS260-0101';
const _items = {
  _code: Item(
      code: _code, description: 'Offset ink 2.5 kg tin', group: '', uom: 'Kg', gtin: '', management: ItemManagement.batch),
};
const _customer = BusinessPartner(cardCode: 'C1', name: 'Customer', city: '');

class _Inventory implements InventoryRepository {
  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async => ScanResolution(
        parsed: ParsedBarcode(
          raw: raw,
          normalized: raw,
          format: BarcodeFormat.plain,
          symbology: '',
          elements: [Gs1Element('10', raw), const Gs1Element('3101', '000025')],
        ),
        target: ScanTarget.item,
        item: _items[_code],
      );
  @override
  Future<double?> warehouseCost(String itemCode, String warehouseCode) async => 3;
  @override
  Future<double> available(String itemCode, LocationRef location, {String? batch, String? serial}) async => 1000;
  @override
  Future<List<StockRecord>> stockForItem(String itemCode) async => const [
        StockRecord(itemCode: _code, warehouseCode: 'MGS', binCode: 'MGS10802B', quantity: 100, batch: 'BATCH-NEW'),
        StockRecord(itemCode: _code, warehouseCode: 'MGS', binCode: 'MGS0101B', quantity: 50, batch: 'BATCH-TWO'),
      ];
  @override
  Future<Map<String, Item>> items(Iterable<String> codes) async => _items;
  @override
  Future<List<Warehouse>> warehouses() async =>
      const [Warehouse(code: 'MGS', name: 'MGS', city: '', country: '', defaultBin: 'MGS-REC')];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Picks implements PickListRepository {
  @override
  Future<PickList> pickList(int absEntry) async => PickList(
        absEntry: absEntry,
        salesOrderNum: 3,
        customer: _customer,
        shipTo: '',
        pickDate: DateTime(2026),
        warehouseCode: 'MGS',
        lines: const [
          PickLine(
            lineNum: 0,
            itemCode: _code,
            binCode: 'MGS10802B',
            requiredQty: 20,
            pickedQty: 8,
            pickedByBin: {'MGS10802B': 5, 'MGS0101B': 3},
            batchesByBin: {
              'MGS10802B': {'BATCH-ONE': 5},
              'MGS0101B': {'BATCH-TWO': 3},
            },
          ),
          // Never scanned, so it is not on the review page.
          PickLine(lineNum: 1, itemCode: 'NOT-SCANNED', binCode: 'MGS10802B', requiredQty: 4),
        ],
      );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Orders implements PurchaseOrderRepository {
  @override
  Future<PurchaseOrder> order(int docEntry) async => PurchaseOrder(
        docEntry: docEntry,
        docNum: 1,
        vendor: _customer,
        docDate: DateTime(2026),
        dueDate: DateTime(2026),
        warehouseCode: 'MGS',
        lines: const [PoLine(lineNum: 0, itemCode: _code, orderedQty: 20, warehouseCode: 'MGS')],
      );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Requests implements TransferRequestRepository {
  @override
  Future<TransferRequest> request(int docEntry) async => TransferRequest(
        docEntry: docEntry,
        docNum: 1,
        fromWarehouse: 'MGS',
        toWarehouse: 'FGS',
        docDate: DateTime(2026),
        dueDate: DateTime(2026),
        requester: '',
        lines: const [TransferRequestLine(lineNum: 0, itemCode: _code, quantity: 20)],
      );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Countings implements CountingRepository {
  @override
  Future<InventoryCounting> counting(int docEntry) async => InventoryCounting(
        docEntry: docEntry,
        docNum: 1,
        warehouseCode: 'MGS',
        title: 'Year end',
        countDate: DateTime(2026),
        lines: const [CountLine(lineNum: 1, itemCode: _code, binCode: 'MGS10802B', expectedQty: 10)],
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

/// The document screens list every scan as its own card, on a small handheld.
void main() {
  Future<ProviderContainer> pump(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        inventoryRepositoryProvider.overrideWithValue(_Inventory()),
        pickListRepositoryProvider.overrideWithValue(_Picks()),
        purchaseOrderRepositoryProvider.overrideWithValue(_Orders()),
        transferRequestRepositoryProvider.overrideWithValue(_Requests()),
        countingRepositoryProvider.overrideWithValue(_Countings()),
        barcodeParserProvider.overrideWithValue(const BarcodeParser()),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: page,
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));
    return ProviderScope.containerOf(tester.element(find.byWidget(page)));
  }

  Finder card(String key) => find.byKey(ValueKey(key));

  testWidgets('picking: − on one scanned card changes that card only', (tester) async {
    final container = await pump(tester, const PickingPage(absEntry: 3));
    PickingState state() => container.read(pickingControllerProvider(3)).requireValue;
    // 20 ordered, 8 saved before: only the 12 left are shown, without the
    // saved batches (old app), and each scan counts it down.
    String left() => tester.widget<Text>(card('left-0')).data!;
    expect(left(), '12');
    expect(find.textContaining('BATCH-ONE'), findsNothing);
    await container.read(pickingControllerProvider(3).notifier).handleScan('BATCH-NEW');
    await tester.pump();
    expect(left(), '9.5');
    await _settle(tester);
    // The new scan is scrolled into view. What SAP already holds is not
    // listed: it only counts on the pick line.
    final second = state().scans.single;
    expect(card('pick-${second.id}').hitTestable(), findsOneWidget);
    for (final p in state().picks.where((p) => p.saved)) {
      expect(card('pick-${p.id}'), findsNothing);
    }

    final minus = find.descendant(of: card('pick-${second.id}'), matching: find.byIcon(Icons.remove_rounded));
    final plus = find.descendant(of: card('pick-${second.id}'), matching: find.byIcon(Icons.add_rounded));
    await tester.tap(plus);
    await _settle(tester);
    await tester.tap(minus);
    await _settle(tester);

    expect([for (final p in state().picks) (p.bin, p.batch, p.quantity)],
        [('MGS10802B', 'BATCH-ONE', 5), ('MGS0101B', 'BATCH-TWO', 3), ('MGS10802B', 'BATCH-NEW', 2.5)]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('picking: the review lists only the scans, one row each', (tester) async {
    final container = await pump(tester, const PickingPage(absEntry: 3));
    final c = container.read(pickingControllerProvider(3).notifier);
    await c.handleScan('BATCH-NEW');
    await c.handleScan('BATCH-NEW');
    await _settle(tester);
    await tester.tap(find.byIcon(Icons.save_rounded).last);
    await _settle(tester);
    expect(find.byType(TransactionReviewPage), findsOneWidget);
    final lines = tester.widget<TransactionReviewPage>(find.byType(TransactionReviewPage)).lines;
    expect([for (final l in lines) (l.code, l.quantity)], [(_code, 2.5), (_code, 2.5)]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('GR from Order: two batches show as two cards, − changes one', (tester) async {
    final container = await pump(tester, const PoReceiptPage(docEntry: 7));
    final c = container.read(grpoControllerProvider(7).notifier);
    GrpoState state() => container.read(grpoControllerProvider(7)).requireValue;
    await c.handleScan('BATCH-ONE');
    await c.handleScan('BATCH-TWO');
    await _settle(tester);
    expect(card('row-${state().rows.last.id}').hitTestable(), findsOneWidget);
    final plus = find.descendant(of: card('row-${state().rows.last.id}'), matching: find.byIcon(Icons.add_rounded));
    await tester.tap(plus);
    await _settle(tester);
    expect([for (final r in state().rows) (r.draft.batch, r.draft.quantity)], [('BATCH-ONE', 2.5), ('BATCH-TWO', 5)]);

    final minus =
        find.descendant(of: card('row-${state().rows.last.id}'), matching: find.byIcon(Icons.remove_rounded));
    await tester.tap(minus);
    await _settle(tester);

    expect([for (final r in state().rows) (r.draft.batch, r.draft.quantity)], [('BATCH-ONE', 2.5), ('BATCH-TWO', 2.5)]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Transfer from Request: two batches show as two cards, − changes one', (tester) async {
    final container = await pump(tester, const TransferFromRequestPage(docEntry: 4));
    final c = container.read(transferFromRequestProvider(4).notifier);
    TfrState state() => container.read(transferFromRequestProvider(4)).requireValue;
    await c.handleScan('BATCH-NEW');
    await c.handleScan('BATCH-TWO');
    c.setDestination(const LocationRef('FGS', 'FGS1'));
    await _settle(tester);
    final last = card('row-${state().rows.last.id}');
    expect(last.hitTestable(), findsOneWidget);
    expect(find.descendant(of: last, matching: find.text('MGS0101B')), findsOneWidget);
    await tester.tap(find.descendant(of: last, matching: find.byIcon(Icons.add_rounded)));
    await _settle(tester);
    expect([for (final r in state().rows) (r.batch, r.quantity)], [('BATCH-NEW', 2.5), ('BATCH-TWO', 5)]);
    await tester.tap(find.descendant(of: last, matching: find.byIcon(Icons.remove_rounded)));
    await _settle(tester);
    expect([for (final r in state().rows) (r.batch, r.quantity)], [('BATCH-NEW', 2.5), ('BATCH-TWO', 2.5)]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Inventory Count: every scan shows as a card, − changes one', (tester) async {
    final container = await pump(tester, const BinCountPage(docEntry: 5, binCode: 'MGS10802B'));
    final c = container.read(binCountProvider((5, 'MGS10802B')).notifier);
    BinCountState state() => container.read(binCountProvider((5, 'MGS10802B'))).requireValue;
    await c.handleScan('BATCH-ONE');
    await c.handleScan('BATCH-TWO');
    await _settle(tester);
    final last = card('row-${state().rows.last.id}');
    expect(last.hitTestable(), findsOneWidget);
    await tester.tap(find.descendant(of: last, matching: find.byIcon(Icons.add_rounded)));
    await _settle(tester);
    expect([for (final r in state().rows) (r.batch, r.quantity)], [('BATCH-ONE', 2.5), ('BATCH-TWO', 5)]);
    await tester.tap(find.descendant(of: last, matching: find.byIcon(Icons.remove_rounded)));
    await _settle(tester);
    expect([for (final r in state().rows) (r.batch, r.quantity)], [('BATCH-ONE', 2.5), ('BATCH-TWO', 2.5)]);
    expect(tester.takeException(), isNull);
  });
}
