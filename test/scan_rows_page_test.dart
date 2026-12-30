import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/app/theme/app_theme.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/core/scanner/scanner_service.dart';
import 'package:mwm_app/core/widgets/item_line_tile.dart';
import 'package:mwm_app/core/widgets/location.dart';
import 'package:mwm_app/core/widgets/posting.dart';
import 'package:mwm_app/features/delivery/application/delivery_controller.dart';
import 'package:mwm_app/features/delivery/presentation/delivery_page.dart';
import 'package:mwm_app/features/goods_issue/presentation/goods_issue_page.dart';
import 'package:mwm_app/features/goods_receipt/presentation/goods_receipt_page.dart';
import 'package:mwm_app/features/goods_receipt_po/application/grpo_controller.dart';
import 'package:mwm_app/features/goods_receipt_po/presentation/po_receipt_page.dart';
import 'package:mwm_app/features/picking/application/picking_controller.dart';
import 'package:mwm_app/features/picking/presentation/picking_page.dart';
import 'package:mwm_app/features/stock_take/application/stock_take_controller.dart';
import 'package:mwm_app/features/stock_take/presentation/bin_count_page.dart';
import 'package:mwm_app/features/stock_transfer/application/transfer_from_request_controller.dart';
import 'package:mwm_app/features/stock_transfer/presentation/stock_transfer_page.dart';
import 'package:mwm_app/features/stock_transfer/presentation/transfer_from_request_page.dart';
import 'package:mwm_app/l10n/app_localizations.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/item.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/scan_resolution.dart';
import 'package:mwm_app/shared/models/stock.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/repositories/document_repositories.dart';
import 'package:mwm_app/shared/repositories/inventory_repository.dart';
import 'package:mwm_app/shared/repositories/providers.dart';
import 'package:mwm_app/shared/repositories/service_layer/service_layer_client.dart';
import 'package:mwm_app/shared/repositories/settings_repository.dart';
import 'package:mwm_app/shared/state/session_controller.dart';
import 'package:mwm_app/shared/state/settings_controller.dart';
import 'package:mwm_app/shared/transaction/tx_session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/signed_in.dart';

const _code = '41RS260-0101';
const _items = {
  _code: Item(
      code: _code, description: 'Offset ink 2.5 kg tin', group: '', uom: 'Kg', gtin: '', management: ItemManagement.batch),
};
const _serialItem = Item(
    code: 'SER', description: 'Serial item', group: '', uom: 'Each', gtin: '', management: ItemManagement.serial);
const _countPage = BinCountPage(docEntry: 5, binCode: 'MGS10802B', binScanned: true);
const _customer = BusinessPartner(cardCode: 'C1', name: 'Customer', city: '');

class _Inventory implements InventoryRepository {
  _Inventory({this.stock = 1000, this.refused = false, this.inBin = 100});

  /// What [stockForItem] finds of BATCH-NEW.
  final double inBin;

  /// SAP does not let the user run the saved queries stock is read with.
  final bool refused;
  void _check() {
    if (refused) {
      throw QueryNotPermittedException(
          const SapException('You are not permitted to perform this action - Pick List', code: -6006, status: 403));
    }
  }

  /// On hand of every item, batch and bin; null: SAP can't be reached.
  double? stock;

  /// Codes starting with "MGS" are bins, any other is a tin of that batch.
  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async => raw.startsWith('MGS')
      ? ScanResolution(
          parsed: ParsedBarcode(raw: raw, normalized: raw, format: BarcodeFormat.plain, symbology: ''),
          target: ScanTarget.bin,
          bin: BinLocation(code: raw, warehouseCode: 'MGS', zone: ''),
        )
      : ScanResolution(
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
  Future<double> available(String itemCode, LocationRef location, {String? batch, String? serial}) async {
    _check();
    return stock ?? (throw const SapException('no connection'));
  }

  /// [stock] of the batch BATCH-NEW and 10 of BATCH-TWO.
  @override
  Future<List<StockRecord>> itemStockAt(String itemCode, LocationRef location) async {
    final onHand = await available(itemCode, location);
    StockRecord of(String? batch, double quantity) => StockRecord(
        itemCode: itemCode, warehouseCode: 'MGS', binCode: location.binCode!, quantity: quantity, batch: batch);
    return itemCode == _code ? [of('BATCH-NEW', onHand), of('BATCH-TWO', 10)] : [of(null, onHand)];
  }
  @override
  Future<List<StockRecord>> stockForItem(String itemCode) async {
    _check();
    return [
      StockRecord(itemCode: _code, warehouseCode: 'MGS', binCode: 'MGS10802B', quantity: inBin, batch: 'BATCH-NEW'),
      const StockRecord(itemCode: _code, warehouseCode: 'MGS', binCode: 'MGS0101B', quantity: 50, batch: 'BATCH-TWO'),
    ];
  }

  @override
  Future<List<BinLocation>> bins(String warehouseCode) async => const [
        BinLocation(code: 'MGS10802B', warehouseCode: 'MGS', zone: ''),
        BinLocation(code: 'MGS0101B', warehouseCode: 'MGS', zone: ''),
      ];
  @override
  Future<Map<String, Item>> items(Iterable<String> codes) async => {..._items, 'SER': _serialItem};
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
        lines: absEntry != 3 ? const [_picked] : const [
          PickLine(
            lineNum: 0,
            itemCode: _code,
            binCode: 'MGS10802B', defaultBin: 'MGS10802B',
            requiredQty: 20,
            pickedQty: 8,
            pickedByBin: {'MGS10802B': 5, 'MGS0101B': 3},
            batches: ['BATCH-ONE', 'BATCH-TWO'],
            batchesByBin: {
              'MGS10802B': {'BATCH-ONE': 5},
              'MGS0101B': {'BATCH-TWO': 3},
            },
          ),
          // Never scanned, so it is not on the review page.
          PickLine(lineNum: 1, itemCode: 'NOT-SCANNED', binCode: 'MGS10802B', defaultBin: 'MGS10802B', requiredQty: 4),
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
        lines: const [PoLine(lineNum: 0, itemCode: _code, orderedQty: 30, receivedQty: 10, warehouseCode: 'MGS')],
      );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Pick lists 4 and 7: picked for request 1, from two bins.
const _picked = PickLine(
  lineNum: 0,
  itemCode: _code,
  binCode: 'MGS10802B',
  requiredQty: 20,
  pickedQty: 20,
  pickedByBin: {'MGS10802B': 15, 'MGS0101B': 5},
  batchesByBin: {
    'MGS10802B': {'BATCH-NEW': 15},
    'MGS0101B': {'BATCH-TWO': 5},
  },
  request: RequestRow(docNum: 1, toWarehouse: 'FGS', quantity: 20, openQty: 20),
);

class _Countings implements CountingRepository {
  _Countings({this.lines = const [CountLine(lineNum: 1, itemCode: _code, binCode: 'MGS10802B', expectedQty: 10)]});
  final List<CountLine> lines;

  @override
  Future<void> saveBinCount(int docEntry, String binCode, List<CountInput> counts, {bool retry = false}) async =>
      throw const SapException('SAP did not store the new count');
  @override
  Future<InventoryCounting> counting(int docEntry) async => InventoryCounting(
        docEntry: docEntry,
        docNum: 1,
        warehouseCode: 'MGS',
        title: 'Year end',
        countDate: DateTime(2026),
        lines: lines,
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
  Future<ProviderContainer> pump(WidgetTester tester, Widget page,
      {double height = 1280,
      _Countings? countings,
      _Inventory? inventory,
      Locale locale = const Locale('en'),
      bool canReadStock = true}) async {
    tester.view.physicalSize = Size(720, height);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        inventoryRepositoryProvider.overrideWithValue(inventory ?? _Inventory()),
        pickListRepositoryProvider.overrideWithValue(_Picks()),
        purchaseOrderRepositoryProvider.overrideWithValue(_Orders()),
        countingRepositoryProvider.overrideWithValue(countings ?? _Countings()),
        barcodeParserProvider.overrideWithValue(const BarcodeParser()),
        sessionProvider.overrideWith(() => SignedIn(const {}, canReadStock: canReadStock)),
      ],
      // As in main.dart: a refusal by SAP is not asked again.
      retry: (_, _) => null,
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: locale,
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

  /// What document line 0 still needs, as shown on its card.
  String left(WidgetTester tester, [String key = 'left-0']) => tester.widget<QtyText>(card(key)).quantity;

  /// The bins or warehouses shown on the card of document line 0.
  (String?, String?) shownOn(WidgetTester tester, [String key = 'left-0']) {
    final w = tester.widget<LineLocations>(find.descendant(
        of: find.ancestor(of: card(key), matching: find.byType(ItemLineTile)),
        matching: find.byType(LineLocations)));
    return (w.from, w.to);
  }

  /// The locations shown in the header.
  (String?, String?) header(WidgetTester tester) {
    final w = tester.widget<LocationHeader>(find.byType(LocationHeader));
    return (w.from?.label, w.to?.label);
  }

  testWidgets('picking: − on one scanned card changes that card only', (tester) async {
    final container = await pump(tester, const PickingPage(absEntry: 3));
    PickingState state() => container.read(pickingControllerProvider(3)).requireValue;
    // 20 ordered, 8 saved before: only the 12 left are shown, without the
    // saved batches (old app), and each scan counts it down.
    expect(left(tester), '12');
    expect(find.textContaining('BATCH-ONE'), findsNothing);
    await container.read(pickingControllerProvider(3).notifier).handleScan('BATCH-NEW');
    await tester.pump();
    expect(left(tester), '9.5');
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

  /// The "Avail." labels on screen, top to bottom.
  List<String> avail(WidgetTester tester) => [
        for (final t in tester.widgetList<Text>(
            find.descendant(of: find.byType(AvailableChip), matching: find.byType(Text))))
          t.data!,
      ];

  testWidgets('available stock: Picking shows it on the line and the scanned card', (tester) async {
    final container =
        await pump(tester, const PickingPage(absEntry: 3), height: 2400, inventory: _Inventory(stock: 57));
    final c = container.read(pickingControllerProvider(3).notifier);
    // Nothing scanned yet: no bin to show the stock of.
    expect(avail(tester), isEmpty);
    await c.handleScan('MGS10802B');
    await c.handleScan('BATCH-NEW');
    await _settle(tester);
    // The line: all batches of the bin. The card: its own batch.
    expect(avail(tester), ['Avail. 67', 'Avail. 57']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('available stock: Transfer from Picklist shows it on the scanned card, and on a pick that is short',
      (tester) async {
    final container = await pump(tester, const TransferFromRequestPage(absEntry: 7), height: 2400);
    final c = container.read(transferFromRequestProvider(7).notifier);
    // What was picked is all there.
    expect(avail(tester), isEmpty);
    await c.handleScan('BATCH-TWO');
    await _settle(tester);
    expect(avail(tester), ['Avail. 50']);
    await tester.pumpWidget(const SizedBox());

    // Somebody took 5 of the 15 picked from MGS10802B.
    await pump(tester, const TransferFromRequestPage(absEntry: 7), height: 2400, inventory: _Inventory(inBin: 10));
    expect(avail(tester), ['Avail. 10']);
    expect(tester.takeException(), isNull);
  });

  for (final (name, page, kind) in [
    ('Goods Issue', const GoodsIssuePage() as Widget, TxKind.goodsIssue),
    ('Stock Transfer', const StockTransferPage(), TxKind.stockTransfer),
  ]) {
    testWidgets('available stock: $name shows it on the scanned card', (tester) async {
      final container = await pump(tester, page, height: 2400, inventory: _Inventory(stock: 57));
      final c = container.read(txSessionProvider(kind).notifier);
      await c.handleScan('MGS10802B');
      await c.handleScan('BATCH-NEW');
      await _settle(tester);
      expect(avail(tester), ['Avail. 57']);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('available stock: Goods Issue shows it once an item scanned first gets its bin', (tester) async {
    final container = await pump(tester, const GoodsIssuePage(), height: 2400, inventory: _Inventory(stock: 57));
    final c = container.read(txSessionProvider(TxKind.goodsIssue).notifier);
    await c.handleScan('BATCH-NEW');
    await _settle(tester);
    expect(avail(tester), isEmpty);
    await c.handleScan('MGS10802B');
    await _settle(tester);
    expect(avail(tester), ['Avail. 57']);
    expect(tester.takeException(), isNull);
  });

  group('a user SAP does not let read stock', () {
    final right = find.textContaining('Service Layer SQL Query');
    final screens = <(String, Widget)>[
      ('Goods Issue', const GoodsIssuePage()),
      ('Stock Transfer', const StockTransferPage()),
      ('Picking', const PickingPage(absEntry: 3)),
      ('Transfer from Picklist', const TransferFromRequestPage(absEntry: 7)),
    ];
    for (final (name, page) in screens) {
      testWidgets('$name names the missing right when it opens, in every language', (tester) async {
        for (final lang in AppLocalizations.supportedLocales) {
          await pump(tester, page, locale: lang, inventory: _Inventory(refused: true), canReadStock: false);
          expect(right, findsOneWidget, reason: '$lang');
          expect(tester.takeException(), isNull, reason: '$lang');
          await tester.pumpWidget(const SizedBox());
        }
        // Nobody else sees it.
        await pump(tester, page);
        expect(right, findsNothing);
      });
    }

    for (final (name, page) in screens.take(3)) {
      testWidgets('$name names it again when a scan is refused, and adds nothing', (tester) async {
        final container = await pump(tester, page, inventory: _Inventory(refused: true), canReadStock: false);
        final scanner = container.read(scannerServiceProvider);
        // The bin of a pick list is checked at its scan already.
        scanner.submit('MGS10802B');
        await _settle(tester);
        scanner.submit('BATCH-NEW');
        await _settle(tester);
        expect(find.descendant(of: find.byType(SnackBar), matching: right), findsOneWidget);
        expect(find.textContaining('Your SAP user is not authorised for this'), findsNothing);
        expect(
            page is PickingPage
                ? container.read(pickingControllerProvider(3)).requireValue.scans
                : container
                    .read(txSessionProvider(page is GoodsIssuePage ? TxKind.goodsIssue : TxKind.stockTransfer))
                    .lines,
            isEmpty);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('Picking: "Change bin" says so instead of doing nothing', (tester) async {
      final container = await pump(tester, const PickingPage(absEntry: 3),
          inventory: _Inventory(refused: true), canReadStock: false);
      container.read(pickingControllerProvider(3).notifier).select(0);
      await _settle(tester);
      tester.widget<LocationHeader>(find.byType(LocationHeader)).onPickFrom!();
      await _settle(tester);
      expect(find.descendant(of: find.byType(SnackBar), matching: right), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Goods Receipt needs no stock and says nothing', (tester) async {
      await pump(tester, const GoodsReceiptPage(), inventory: _Inventory(refused: true), canReadStock: false);
      expect(right, findsNothing);
    });
  });

  group('a handheld with Android buttons over the app, like a Honeywell', () {
    // 360x600 dp with a 48 dp button bar.
    const bar = 48.0;
    Future<ProviderContainer> open(WidgetTester tester, Widget page) {
      const bars = FakeViewPadding(top: 48, bottom: bar * 2);
      tester.view.padding = bars;
      tester.view.viewPadding = bars;
      return pump(tester, page, height: 1200);
    }

    /// [label]'s button ends above the bar.
    void expectAboveBar(WidgetTester tester, String label) {
      final button = find.ancestor(of: find.text(label), matching: find.bySubtype<ButtonStyleButton>());
      expect(tester.getRect(button.last).bottom, lessThanOrEqualTo(600 - bar), reason: label);
    }

    testWidgets('Goods Receipt: Remove and Apply of a card are not covered', (tester) async {
      final container = await open(tester, const GoodsReceiptPage());
      final c = container.read(txSessionProvider(TxKind.goodsReceipt).notifier);
      await c.handleScan('MGS10802B');
      await c.handleScan('BATCH-NEW');
      await _settle(tester);
      await tester.tap(find.text('Offset ink 2.5 kg tin'));
      await _settle(tester);
      expect(find.text('Set expiry date'), findsOneWidget);
      expectAboveBar(tester, 'Remove');
      expectAboveBar(tester, 'Apply');
      await tester.tap(find.text('Apply'));
      await _settle(tester);
      expect(find.text('Set expiry date'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('picking: + stops at what the bin holds', (tester) async {
    // Two tins of 2.5 in the bin, 12 still needed.
    final container = await pump(tester, const PickingPage(absEntry: 3), inventory: _Inventory(stock: 5));
    PickingState state() => container.read(pickingControllerProvider(3)).requireValue;
    await container.read(pickingControllerProvider(3).notifier).handleScan('BATCH-NEW');
    await _settle(tester);
    final row = card('pick-${state().scans.single.id}');
    final plus = find.descendant(of: row, matching: find.byIcon(Icons.add_rounded));
    await tester.tap(plus);
    await _settle(tester);
    expect(state().scans.single.quantity, 5);

    await tester.tap(plus);
    await _settle(tester);
    expect(state().scans.single.quantity, 5);
    expect(tester.takeException(), isNull);
  });

  group('picking: a scanned row on a wrong bin', () {
    late ProviderContainer container;
    PickingState state() => container.read(pickingControllerProvider(3)).requireValue;
    void scan(String raw) => container.read(scannerServiceProvider).submit(raw);
    final keypad = find.textContaining('Maximum');

    /// One tin of 2.5 on the default bin, its card on screen.
    Future<Finder> scanned(WidgetTester tester) async {
      container = await pump(tester, const PickingPage(absEntry: 3), height: 2400);
      scan('BATCH-NEW');
      await _settle(tester);
      // Another row, so that this one is not the last scan.
      scan('BATCH-NEW');
      await _settle(tester);
      expect([for (final p in state().scans) p.bin], ['MGS10802B', 'MGS10802B']);
      return card('pick-${state().scans.first.id}');
    }

    Future<void> tapRow(WidgetTester tester, Finder row) async {
      await tester.tap(find.descendant(of: row, matching: find.text(_code)));
      await _settle(tester);
      expect(keypad, findsOneWidget);
    }

    testWidgets('gets the bin scanned while its keypad is open', (tester) async {
      final row = await scanned(tester);
      await tapRow(tester, row);
      // An item does not close it, so nothing typed is lost.
      scan('BATCH-NEW');
      await _settle(tester);
      expect(keypad, findsOneWidget);
      expect(state().scans, hasLength(2));

      scan('MGS0101B');
      await _settle(tester);
      expect(keypad, findsNothing);
      expect([for (final p in state().scans) p.bin], ['MGS0101B', 'MGS10802B']);
      expect(find.text('MGS0101B set for $_code'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('gets the bin scanned after its keypad was closed', (tester) async {
      final row = await scanned(tester);
      await tapRow(tester, row);
      await tester.tapAt(const Offset(180, 20));
      await _settle(tester);
      expect(keypad, findsNothing);
      expect(find.text('Scan the right bin for $_code (now MGS10802B)'), findsOneWidget);

      scan('MGS0101B');
      await _settle(tester);
      expect([for (final p in state().scans) p.bin], ['MGS0101B', 'MGS10802B']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('keeps its bin when a quantity was typed: the next bin is not for it', (tester) async {
      final row = await scanned(tester);
      await tapRow(tester, row);
      await tester.tap(find.text('5'));
      await tester.pump();
      await tester.tap(find.byType(FilledButton).last);
      await _settle(tester);
      expect(state().scans.first.quantity, 5);
      expect(state().binFor, isNull);
      expect(find.textContaining('Scan the right bin'), findsNothing);
    });

    testWidgets('gets the bin chosen with "Change bin"', (tester) async {
      final row = await scanned(tester);
      await tester.tap(find.descendant(of: row, matching: find.text('Change bin')));
      await _settle(tester);
      expect(find.text('Change bin · $_code'), findsOneWidget);
      await tester.tap(find.text('MGS0101B'));
      await _settle(tester);
      expect([for (final p in state().scans) p.bin], ['MGS0101B', 'MGS10802B']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('fits a small handheld in every language', (tester) async {
      for (final lang in AppLocalizations.supportedLocales) {
        container = await pump(tester, const PickingPage(absEntry: 3), locale: lang);
        scan('BATCH-NEW');
        await _settle(tester);
        expect(find.byIcon(Icons.edit_location_alt_outlined), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  testWidgets('picking: the keypad of a line is limited to what its bin holds', (tester) async {
    final inventory = _Inventory(stock: 3);
    final container = await pump(tester, const PickingPage(absEntry: 3), height: 2400, inventory: inventory);
    PickingState state() => container.read(pickingControllerProvider(3)).requireValue;
    await tester.tap(card('left-1'));
    await _settle(tester);
    expect(find.text('Available at source: 3'), findsOneWidget);
    await tester.tap(find.text('9'));
    await tester.pump();
    expect(find.text('Exceeds the maximum of 3'), findsOneWidget);
    expect(state().scans, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('picking: a line whose bin is empty says so, without a keypad', (tester) async {
    await pump(tester, const PickingPage(absEntry: 3), height: 2400, inventory: _Inventory(stock: 0));
    await tester.tap(card('left-1'));
    await _settle(tester);
    expect(find.text('NOT-SCANNED is not in stock at MGS10802B'), findsOneWidget);
    expect(find.textContaining('Maximum'), findsNothing);
    expect(find.textContaining('Available at source'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('picking: a tap whose stock cannot be read is reported, and works once SAP is back', (tester) async {
    final inventory = _Inventory(stock: null);
    await pump(tester, const PickingPage(absEntry: 3), height: 2400, inventory: inventory);
    await tester.tap(card('left-1'));
    await _settle(tester);
    expect(find.textContaining('not reachable'), findsOneWidget);
    expect(find.textContaining('Open 4'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(seconds: 5));
    await _settle(tester);
    inventory.stock = 1000;
    await tester.tap(card('left-1'));
    await _settle(tester);
    expect(find.text('Open 4'), findsOneWidget);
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

  testWidgets('GR from Order: a line shows what is left and its warehouse, no bin before a scan', (tester) async {
    final container = await pump(tester, const PoReceiptPage(docEntry: 7), height: 2400);
    final c = container.read(grpoControllerProvider(7).notifier);
    GrpoState state() => container.read(grpoControllerProvider(7)).requireValue;
    // 30 ordered, 10 received before.
    expect(left(tester), '20');
    expect(shownOn(tester), (null, 'MGS'));
    expect(header(tester), (null, 'MGS'));
    // Scanned without a bin: still received into the default bin.
    await c.handleScan('BATCH-ONE');
    await _settle(tester);
    expect(left(tester), '17.5');
    expect(shownOn(tester), (null, 'MGS'));
    expect(state().destinationOf(state().rows.single), const LocationRef('MGS', 'MGS-REC'));
    // A chosen bin is shown and used by the next scan.
    c.setDestination(const LocationRef('MGS', 'MGS0101B'));
    await c.handleScan('BATCH-TWO');
    await _settle(tester);
    expect(shownOn(tester), (null, 'MGS0101B'));
    expect(header(tester), (null, 'MGS0101B'));
    expect([for (final r in state().rows) state().destinationOf(r).label], ['MGS-REC', 'MGS0101B']);

    // The review: one row per scan with its bin and batch only.
    await tester.tap(find.byIcon(Icons.save_rounded).last);
    await _settle(tester);
    final lines = tester.widget<TransactionReviewPage>(find.byType(TransactionReviewPage)).lines;
    expect([for (final l in lines) (l.quantity, (l.footer! as LineLocations).to, l.chips.length)],
        [(2.5, 'MGS-REC', 1), (2.5, 'MGS0101B', 1)]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('GR from Order: locking the header shows the bin it locks', (tester) async {
    final container = await pump(tester, const PoReceiptPage(docEntry: 7));
    container.read(grpoControllerProvider(7).notifier).toggleLock();
    await _settle(tester);
    expect(header(tester), (null, 'MGS-REC'));
  });

  testWidgets('Transfer from Picklist: every pick shows its bin, batch and what is left of it', (tester) async {
    final container = await pump(tester, const TransferFromRequestPage(absEntry: 4), height: 2400);
    final c = container.read(transferFromRequestProvider(4).notifier);
    TfrState state() => container.read(transferFromRequestProvider(4)).requireValue;
    const one = 'left-0-MGS10802B-BATCH-NEW', two = 'left-0-MGS0101B-BATCH-TWO';
    // Only the target is asked for in the header, as in the old app.
    expect(tester.widget<LocationHeader>(find.byType(LocationHeader)).usesFrom, isFalse);
    expect((left(tester, one), left(tester, two)), ('15', '5'));
    expect((shownOn(tester, one), shownOn(tester, two)), (('MGS10802B', 'FGS'), ('MGS0101B', 'FGS')));
    expect(find.text('BATCH-NEW'), findsOneWidget);

    await c.handleScan('BATCH-NEW');
    await _settle(tester);
    expect((left(tester, one), left(tester, two)), ('12.5', '5'));
    expect(state().rows.single.fromBin, 'MGS10802B');
    // Gone once scanned in full.
    await c.handleScan('BATCH-TWO');
    await c.handleScan('BATCH-TWO');
    await _settle(tester);
    expect(left(tester, one), '12.5');
    expect(card(two), findsNothing);
    expect([for (final r in state().rows) r.fromBin], ['MGS10802B', 'MGS0101B', 'MGS0101B']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Delivery: every saved pick is its own row, on the page and the review', (tester) async {
    final container = await pump(tester, const DeliveryPage(absEntry: 3), height: 2400);
    final c = container.read(deliveryControllerProvider(3).notifier);
    final tiles = tester.widgetList<ItemLineTile>(find.byType(ItemLineTile)).toList();
    expect([
      for (final t in tiles)
        (t.code, (t.trailing! as QtyText).quantity, (t.footer! as LineLocations).from, (t.chips.single as LineChip).text)
    ], [
      (_code, '5', 'MGS10802B', 'BATCH-ONE'),
      (_code, '3', 'MGS0101B', 'BATCH-TWO'),
    ]);
    // Nothing was picked of it, so it is not listed.
    expect(find.text('NOT-SCANNED'), findsNothing);
    // One scan checks the line: both its rows.
    expect(tester.widgetList<Checkbox>(find.byType(Checkbox)).map((b) => b.value), [false, false]);
    await c.handleScan('BATCH-ONE');
    await _settle(tester);
    expect(tester.widgetList<Checkbox>(find.byType(Checkbox)).map((b) => b.value), [true, true]);

    await tester.tap(find.byIcon(Icons.save_rounded).last);
    await _settle(tester);
    final lines = tester.widget<TransactionReviewPage>(find.byType(TransactionReviewPage)).lines;
    expect([for (final l in lines) (l.quantity, (l.footer! as LineLocations).from)],
        [(5, 'MGS10802B'), (3, 'MGS0101B')]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Transfer from Picklist: two batches show as two cards, − changes one', (tester) async {
    final container = await pump(tester, const TransferFromRequestPage(absEntry: 4));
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

  testWidgets('Inventory Count: one card per batch; each of its scans is changed on its own', (tester) async {
    final container = await pump(tester, _countPage);
    final c = container.read(binCountProvider((5, 'MGS10802B')).notifier);
    BinCountState state() => container.read(binCountProvider((5, 'MGS10802B'))).requireValue;
    for (final batch in ['BATCH-ONE', 'BATCH-TWO', 'BATCH-TWO', 'BATCH-TWO']) {
      await c.handleScan(batch);
    }
    await _settle(tester);
    final last = card('group-${state().groups.last.id}');
    expect(last.hitTestable(), findsOneWidget);
    Finder shows(String text) => find.descendant(of: last, matching: find.text(text));
    expect((shows('7.5').evaluate().length, shows('Kg (3)').evaluate().length), (1, 1));
    expect(find.text('Total counted: 10 Kg'), findsOneWidget);

    await tester.tap(last);
    await _settle(tester);
    final scan = card('row-${state().rows.last.id}');
    await tester.tap(find.descendant(of: scan, matching: find.byIcon(Icons.add_rounded)));
    await _settle(tester);
    expect([for (final r in state().rows) r.quantity], [2.5, 2.5, 2.5, 5]);
    await tester.tap(find.descendant(of: scan, matching: find.byIcon(Icons.delete_outline_rounded)));
    await _settle(tester);
    expect([for (final r in state().rows) r.quantity], [2.5, 2.5, 2.5]);
    expect((shows('5').evaluate().length, shows('Kg (2)').evaluate().length), (1, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Inventory Count: a failed save is shown and the count can be saved again', (tester) async {
    final container = await pump(tester, _countPage);
    final provider = binCountProvider((5, 'MGS10802B'));
    await container.read(provider.notifier).handleScan('BATCH-ONE');
    await _settle(tester);
    for (var i = 0; i < 2; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.f3);
      await _settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Save count'));
      await _settle(tester);
      expect(find.text('Count not saved correctly'), findsOneWidget);
      expect(find.text('SAP did not store the new count'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await _settle(tester);
    }
    expect(container.read(provider).requireValue.rows.single.batch, 'BATCH-ONE');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Inventory Count: a batch item that is not there is counted as 0', (tester) async {
    final container = await pump(tester, _countPage);
    BinCountState state() => container.read(binCountProvider((5, 'MGS10802B'))).requireValue;
    await tester.tap(find.text(_code));
    await _settle(tester);
    expect(state().countedOf(1), isNull);
    await tester.tap(find.text('Count as 0'));
    await _settle(tester);
    expect((state().countedOf(1), state().canSave), (0, true));
    // Counted already: a tap offers to count it again instead.
    await tester.tap(find.text(_code));
    await _settle(tester);
    expect(find.text('Count as 0'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Re-count item'));
    await _settle(tester);
    expect(state().countedOf(1), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Inventory Count: a saved count without its serials says so', (tester) async {
    await pump(tester, _countPage,
        height: 2400,
        countings: _Countings(lines: const [
          CountLine(lineNum: 1, itemCode: 'SER', binCode: 'MGS10802B', expectedQty: 3, countedQty: 3, serials: ['A1']),
          // Otherwise the bin is counted, and nothing of it is shown.
          CountLine(lineNum: 2, itemCode: _code, binCode: 'MGS10802B', expectedQty: 10),
        ]));
    await _settle(tester);
    expect(find.text('Serial missing', skipOffstage: false), findsOneWidget);
    expect(find.text('Batch missing', skipOffstage: false), findsNothing);
  });
}
