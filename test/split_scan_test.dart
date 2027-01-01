import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/app/theme/app_theme.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/core/scanner/scan_notice.dart';
import 'package:mwm_app/core/utilities/formatters.dart';
import 'package:mwm_app/core/widgets/item_line_tile.dart';
import 'package:mwm_app/features/goods_receipt_po/application/grpo_controller.dart';
import 'package:mwm_app/features/goods_receipt_po/presentation/po_receipt_page.dart';
import 'package:mwm_app/features/picking/application/picking_controller.dart';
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
import 'package:mwm_app/shared/repositories/settings_repository.dart';
import 'package:mwm_app/shared/state/session_controller.dart';
import 'package:mwm_app/shared/state/settings_controller.dart';
import 'package:mwm_app/shared/transaction/split_scan.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/signed_in.dart';

/// I1 is batch-managed, I2 serial-managed.
const _items = {
  'I1': Item(code: 'I1', description: 'Item 1', group: '', uom: 'Kg', gtin: '', management: ItemManagement.batch),
  'I2': Item(code: 'I2', description: 'Item 2', group: '', uom: 'Each', gtin: '', management: ItemManagement.serial),
};

/// "I1/B1/1000" is a label of 1000 kg of item 1 in batch B1, "I2/S1" one of
/// serial S1, "NVE/B1/1500/B2/2000" a pallet of two batches of item 1, and
/// codes starting with MGS or FGS are bins.
class _Inventory implements InventoryRepository {
  /// What bin|batch holds; one not listed holds plenty.
  final stock = <String, double>{};

  /// Warehouses in which item 1 has no cost.
  final noCost = <String>{};

  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async {
    final parsed = ParsedBarcode(raw: raw, normalized: raw, format: BarcodeFormat.plain, symbology: '');
    if (raw.startsWith('MGS') || raw.startsWith('FGS')) {
      return ScanResolution(
          parsed: parsed,
          target: ScanTarget.bin,
          bin: BinLocation(code: raw, warehouseCode: raw.substring(0, 3), zone: ''));
    }
    final [code, ...rest] = raw.split('/');
    if (code == 'NVE') {
      final lines = [
        for (var i = 0; i < rest.length; i += 2)
          PalletLine(itemCode: 'I1', quantity: double.parse(rest[i + 1]), batch: rest[i]),
      ];
      return ScanResolution(
        parsed: parsed,
        target: ScanTarget.pallet,
        pallet: Pallet(sscc: raw, lines: lines),
        contents: [
          for (final l in lines) ScanResolution.palletLine(parsed: parsed, item: _items['I1'], palletLine: l),
        ],
      );
    }
    return ScanResolution(
      parsed: ParsedBarcode(raw: raw, normalized: raw, format: BarcodeFormat.gs1, symbology: '', elements: [
        Gs1Element(code == 'I2' ? '21' : '10', rest.first),
        if (rest.length > 1) Gs1Element('3101', '${(double.parse(rest[1]) * 10).round()}'.padLeft(6, '0')),
      ]),
      target: ScanTarget.item,
      item: _items[code],
    );
  }

  @override
  Future<Map<String, Item>> items(Iterable<String> codes) async => _items;
  @override
  Future<List<Warehouse>> warehouses() async => const [
        Warehouse(code: 'MGS', name: 'MGS', city: '', country: '', defaultBin: 'MGS-REC'),
        Warehouse(code: 'FGS', name: 'FGS', city: '', country: '', defaultBin: 'FGS-REC'),
      ];
  @override
  Future<double?> warehouseCost(String itemCode, String warehouseCode) async =>
      noCost.contains(warehouseCode) ? 0 : 3;
  @override
  Future<List<StockRecord>> itemStockAt(String itemCode, LocationRef location) async => [
        for (final batch in ['B1', 'B2', 'B3', 'B4'])
          StockRecord(
              itemCode: itemCode,
              warehouseCode: location.warehouseCode,
              binCode: location.binCode!,
              quantity: stock['${location.binCode}|$batch'] ?? 9999,
              batch: batch),
      ];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The tester's purchase order (2027-01-01): 1000 kg of item 1 and one unit of
/// item 2, three times in turn.
class _Orders implements PurchaseOrderRepository {
  List<PoLine> lines = [
    for (var i = 0; i < 6; i++)
      PoLine(lineNum: i, itemCode: i.isEven ? 'I1' : 'I2', orderedQty: i.isEven ? 1000 : 1, warehouseCode: 'MGS'),
  ];
  List<ReceiptLineInput>? posted;

  @override
  Future<PurchaseOrder> order(int docEntry) async => PurchaseOrder(
        docEntry: docEntry,
        docNum: 1,
        vendor: const BusinessPartner(cardCode: 'V1', name: 'Vendor', city: ''),
        docDate: DateTime(2026),
        dueDate: DateTime(2026),
        warehouseCode: 'MGS',
        lines: lines,
      );
  @override
  Future<PostingResult> postReceipt(int docEntry, LocationRef destination, List<ReceiptLineInput> lines,
      {required String user, Future<void> Function(Map<int, double> open)? onSend}) async {
    posted = lines;
    return PostingResult(
        object: SapObject.goodsReceiptPo, docNum: 1, postedAt: DateTime(2026), lineCount: 1, quantity: 1);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A pick list with item 1 on three lines of 1000 kg.
class _PickLists implements PickListRepository {
  List<PickLine> lines = [
    for (var i = 0; i < 3; i++)
      PickLine(lineNum: i, itemCode: 'I1', binCode: 'MGS-DEF', defaultBin: 'MGS-DEF', requiredQty: 1000),
  ];
  List<PickInput>? saved;

  @override
  Future<PickList> pickList(int absEntry) async => PickList(
        absEntry: absEntry,
        salesOrderNum: 3,
        customer: const BusinessPartner(cardCode: 'C1', name: 'Customer', city: ''),
        shipTo: '',
        pickDate: DateTime(2026),
        warehouseCode: 'MGS',
        lines: lines,
      );
  @override
  Future<PostingResult> savePick(int absEntry, List<PickInput> picks,
      {required String user, PickAttempts? unanswered, Future<void> Function(PickAttempts)? onSend}) async {
    saved = picks;
    return PostingResult(object: SapObject.pickList, docNum: 1, postedAt: DateTime(2026), lineCount: 1, quantity: 1);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Inventory inventory;
  late _Orders orders;
  late _PickLists pickLists;
  late SharedPreferences prefs;
  late ProviderContainer container;

  List<Override> overrides() => [
        sharedPreferencesProvider.overrideWithValue(prefs),
        inventoryRepositoryProvider.overrideWithValue(inventory),
        purchaseOrderRepositoryProvider.overrideWithValue(orders),
        pickListRepositoryProvider.overrideWithValue(pickLists),
        barcodeParserProvider.overrideWithValue(const BarcodeParser()),
      ];

  setUp(() async {
    inventory = _Inventory();
    orders = _Orders();
    pickLists = _PickLists();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group('splitOverLines', () {
    List<(int, double)> split(List<double> open, double qty) =>
        splitOverLines([for (var i = 0; i < open.length; i++) i], qty, (i) => open[i]);

    test('fills from the top down, and takes nothing when there is too little', () {
      expect(split([1000, 1000], 1000), [(0, 1000.0)]);
      expect(split([0, 200, 1000], 1000), [(1, 200.0), (2, 800.0)]);
      expect(split([200, 200, 200], 600), [(0, 200.0), (1, 200.0), (2, 200.0)]);
      expect(split([200, 200], 401), isEmpty);
      expect(split([], 1), isEmpty);
    });

    test('decimals leave no crumbs', () {
      expect(split([0.1, 50], 50.1), [(0, 0.1), (1, 50.0)]);
      expect(split([50 - 49.9, 0.2], 0.3), [(0, 0.1), (1, 0.2)]);
      expect(split([0.1 + 0.2], 0.3), [(0, 0.3)]);
      expect(split([1e-12, 5], 5), [(1, 5.0)]);
    });
  });

  group('GR from Order', () {
    late GrpoController c;
    GrpoState s() => container.read(grpoControllerProvider(7)).requireValue;

    /// Each row as order line (from 1, as the tester counts), batch or serial, quantity.
    List<(int, String?, double)> rows() =>
        [for (final r in s().rows) (r.lineNum + 1, r.draft.batch ?? r.draft.serials.firstOrNull, r.quantity)];

    Future<void> open() async {
      container = ProviderContainer(overrides: overrides());
      addTearDown(container.dispose);
      container.listen(grpoControllerProvider(7), (_, _) {});
      await container.read(grpoControllerProvider(7).future);
      c = container.read(grpoControllerProvider(7).notifier);
    }

    Future<void> scan(List<String> codes) async {
      for (final code in codes) {
        expect(await c.handleScan(code), ScanTone.success, reason: code);
      }
    }

    setUp(() => open());

    test('the tester\'s first sequence: the last batch is split over rows 3 and 5', () async {
      await scan(['I1/B1/1000', 'I1/B2/800', 'I1/B3/1000']);
      expect(rows(), [(1, 'B1', 1000.0), (3, 'B2', 800.0), (3, 'B3', 200.0), (5, 'B3', 800.0)]);
      expect(s().notice!.code, NoticeCode.scanSplit);
      expect(s().notice!.args, {'item': 'I1', 'qty': '1,000', 'count': '2'});
      expect(c.validate(), isEmpty);

      await c.post();
      expect([for (final l in orders.posted!) (l.lineNum, l.batch, l.quantity)],
          [(0, 'B1', 1000.0), (2, 'B2', 800.0), (2, 'B3', 200.0), (4, 'B3', 800.0)]);
    });

    test('the tester\'s second sequence is not split', () async {
      await scan(['I1/B1/1000', 'I1/B3/1000', 'I1/B2/800']);
      expect(rows(), [(1, 'B1', 1000.0), (3, 'B3', 1000.0), (5, 'B2', 800.0)]);
      expect(c.validate(), isEmpty);
    });

    test('with the serial items scanned in between, in any order', () async {
      await scan(['I2/S1', 'I1/B1/1000', 'I1/B2/800', 'I2/S2', 'I1/B3/1000', 'I2/S3']);
      expect(rows().where((r) => r.$2!.startsWith('S')), [(2, 'S1', 1.0), (4, 'S2', 1.0), (6, 'S3', 1.0)]);
      expect(c.validate(), isEmpty);
      expect(await c.handleScan('I2/S4'), ScanTone.error);
      expect(s().notice!.args, {'item': 'I2', 'open': '0'});
    });

    test('three batches of 800, then exactly what is left', () async {
      await scan(['I1/B1/800', 'I1/B2/800', 'I1/B3/800', 'I1/B4/600']);
      expect(rows(), [
        (1, 'B1', 800.0), (1, 'B2', 200.0), (3, 'B2', 600.0), (3, 'B3', 400.0), (5, 'B3', 400.0), (5, 'B4', 600.0), //
      ]);
      expect(s().toScanLines.where((l) => l.itemCode == 'I1'), isEmpty);
      expect(c.validate(), isEmpty);
    });

    test('one scan over all three rows', () async {
      await scan(['I1/B1/2500']);
      expect(rows(), [(1, 'B1', 1000.0), (3, 'B1', 1000.0), (5, 'B1', 500.0)]);
    });

    test('more than all rows have open is refused, with what is really left', () async {
      await scan(['I1/B1/1000', 'I1/B2/800', 'I1/B3/1000']);
      final before = rows();
      // The old app added the cut-off 200 back here and took up to 400.
      for (final code in ['I1/B4/201', 'I1/B4/400']) {
        expect(await c.handleScan(code), ScanTone.error);
        expect(s().notice!.code, NoticeCode.exceedsOpen);
        expect(s().notice!.args, {'item': 'I1', 'open': '200'});
      }
      expect(rows(), before);
      await scan(['I1/B4/200']);
      expect(s().quantityOf(4), 1000);
    });

    test('a bin scanned after a split scan is for the whole container', () async {
      await scan(['I1/B1/1000', 'I1/B2/800', 'I1/B3/1000', 'MGS-7']);
      expect([for (final r in s().rows) s().destinationOf(r).binCode], ['MGS-REC', 'MGS-REC', 'MGS-7', 'MGS-7']);
      // Released: the next bin is locked for the next scans.
      await scan(['MGS-8']);
      expect(s().destinationLocked, isTrue);
      expect([for (final r in s().rows) s().destinationOf(r).binCode], ['MGS-REC', 'MGS-REC', 'MGS-7', 'MGS-7']);
    });

    test('a split scan goes into the locked bin', () async {
      await scan(['MGS-7', 'I1/B1/800', 'I1/B2/800']);
      expect({for (final r in s().rows) s().destinationOf(r).binCode}, {'MGS-7'});
    });

    test('removing one part opens its row again for the next scan', () async {
      await scan(['I1/B1/1000', 'I1/B2/800', 'I1/B3/1000']);
      c.removeRow(s().rows[2].id);
      expect(s().openOf(s().line(2)), 200);
      await scan(['I1/B4/300']);
      expect(rows().skip(3), [(3, 'B4', 200.0), (5, 'B4', 100.0)]);
    });

    test('left and opened again, both parts are still one container', () async {
      await scan(['I1/B1/1000', 'I1/B2/800', 'I1/B3/1000']);
      final before = rows();
      await pumpEventQueue();
      container.dispose();
      await open();
      expect(rows(), before);
      await scan(['MGS-7']);
      expect([for (final r in s().rows) s().destinationOf(r).binCode], ['MGS-REC', 'MGS-REC', 'MGS-7', 'MGS-7']);
    });

    test('a pallet is taken in whole or not at all', () async {
      await scan(['NVE/B1/1500/B2/1400']);
      expect(rows(), [(1, 'B1', 1000.0), (3, 'B1', 500.0), (3, 'B2', 500.0), (5, 'B2', 900.0)]);
      final before = rows();
      expect(await c.handleScan('NVE/B3/50/B4/60'), ScanTone.error);
      expect(s().notice!.args, {'item': 'I1', 'open': '50'});
      expect(rows(), before);
    });

    test('one container is not split over two warehouses', () async {
      orders.lines = const [
        PoLine(lineNum: 0, itemCode: 'I1', orderedQty: 1000, warehouseCode: 'MGS'),
        PoLine(lineNum: 1, itemCode: 'I1', orderedQty: 1000, warehouseCode: 'FGS'),
      ];
      container.dispose();
      await open();
      await scan(['I1/B1/800', 'I1/B2/900']);
      expect(rows(), [(1, 'B1', 800.0), (2, 'B2', 900.0)]);
      expect(s().destinationOf(s().rows.last), const LocationRef('FGS', 'FGS-REC'));
      expect(await c.handleScan('I1/B3/300'), ScanTone.error);
      expect(s().notice!.args, {'item': 'I1', 'open': '200'});
    });

    test('a row without a price refuses the whole scan that would reach it', () async {
      orders.lines = const [
        PoLine(lineNum: 0, itemCode: 'I1', orderedQty: 1000, warehouseCode: 'MGS', unitPrice: 2),
        PoLine(lineNum: 1, itemCode: 'I1', orderedQty: 1000, warehouseCode: 'MGS', unitPrice: 0),
      ];
      container.dispose();
      await open();
      await scan(['I1/B1/800']);
      expect(await c.handleScan('I1/B2/800'), ScanTone.error);
      expect(s().notice!.code, NoticeCode.noUnitPrice);
      expect(rows(), [(1, 'B1', 800.0)]);
    });
  });

  group('Picking', () {
    late PickingController c;
    PickingState s() => container.read(pickingControllerProvider(3)).requireValue;
    List<(int, String?, double, String)> rows() =>
        [for (final p in s().scans) (p.lineNum + 1, p.batch, p.quantity, p.bin)];

    Future<void> open() async {
      container = ProviderContainer(overrides: overrides());
      addTearDown(container.dispose);
      container.listen(pickingControllerProvider(3), (_, _) {});
      await container.read(pickingControllerProvider(3).future);
      c = container.read(pickingControllerProvider(3).notifier);
    }

    Future<void> scan(List<String> codes) async {
      for (final code in codes) {
        expect(await c.handleScan(code), ScanTone.success, reason: '$code: ${s().notice?.code}');
      }
    }

    setUp(() => open());

    test('the tester\'s first sequence, from a locked bin, and its save', () async {
      await scan(['MGS-1', 'I1/B1/1000', 'I1/B2/800', 'I1/B3/1000']);
      expect(rows(), [
        (1, 'B1', 1000.0, 'MGS-1'), (2, 'B2', 800.0, 'MGS-1'), (2, 'B3', 200.0, 'MGS-1'), (3, 'B3', 800.0, 'MGS-1'), //
      ]);
      expect(s().notice!.code, NoticeCode.scanSplit);
      expect(s().current, 2);

      await c.save();
      expect([for (final p in pickLists.saved!) (p.lineNum, p.pickedQty)], [(0, 1000.0), (1, 1000.0), (2, 800.0)]);
      expect([for (final p in pickLists.saved!) p.batchesByBin], [
        {'MGS-1': {'B1': 1000.0}},
        {'MGS-1': {'B2': 800.0, 'B3': 200.0}},
        {'MGS-1': {'B3': 800.0}},
      ]);
    });

    test('the tester\'s second sequence is not split', () async {
      await scan(['MGS-1', 'I1/B1/1000', 'I1/B3/1000', 'I1/B2/800']);
      expect([for (final r in rows()) (r.$1, r.$2, r.$3)], [(1, 'B1', 1000.0), (2, 'B3', 1000.0), (3, 'B2', 800.0)]);
    });

    test('a scan that completes the list says so', () async {
      await scan(['MGS-1', 'I1/B1/1500', 'I1/B2/1500']);
      expect(s().notice!.code, NoticeCode.allComplete);
      expect(s().shownLines, isEmpty);
    });

    test('more than all lines need is refused, with what is really left', () async {
      await scan(['MGS-1', 'I1/B1/1000', 'I1/B2/800', 'I1/B3/1000']);
      final before = rows();
      expect(await c.handleScan('I1/B4/201'), ScanTone.error);
      expect(s().notice!.code, NoticeCode.exceedsOpen);
      expect(s().notice!.args, {'item': 'I1', 'open': '200'});
      expect(rows(), before);
    });

    test('the bin must hold the whole scan, not just a part', () async {
      inventory.stock['MGS-1|B3'] = 900;
      await scan(['MGS-1', 'I1/B1/1000', 'I1/B2/800']);
      expect(await c.handleScan('I1/B3/1000'), ScanTone.error);
      expect(s().notice!.code, NoticeCode.insufficientStock);
      expect(rows(), hasLength(2));
    });

    test('lock off: a split scan comes from the bin confirmed for its first line', () async {
      await scan(['I1/B1/800', 'MGS-1', 'I1/B2/800']);
      expect(rows().skip(1), [(1, 'B2', 200.0, 'MGS-1'), (2, 'B2', 600.0, 'MGS-1')]);
      expect(s().unscannedQty, 0);
      // The next one still does.
      await scan(['I1/B3/100']);
      expect(rows().last, (2, 'B3', 100.0, 'MGS-1'));
    });

    test('lock off: the bin scanned after a split scan is for the whole container', () async {
      await scan(['I1/B1/1500']);
      expect(s().unscannedQty, 1500);
      await scan(['MGS-5']);
      expect(rows(), [(1, 'B1', 1000.0, 'MGS-5'), (2, 'B1', 500.0, 'MGS-5')]);
      expect(s().unscannedQty, 0);
      await scan(['I1/B2/100']);
      expect(rows().last, (2, 'B2', 100.0, 'MGS-5'));
    });

    test('lock off: a bin that lacks a part of it is refused and nothing moves', () async {
      inventory.stock['MGS-5|B1'] = 1499;
      await scan(['I1/B1/1500']);
      expect(await c.handleScan('MGS-5'), ScanTone.error);
      expect(s().notice!.code, NoticeCode.insufficientStock);
      expect({for (final r in rows()) r.$4}, {'MGS-DEF'});
      expect(s().unscannedQty, 1500);
      await scan(['MGS-6']);
      expect({for (final r in rows()) r.$4}, {'MGS-6'});
    });

    test('lock off: with one part removed, the bin is for the other', () async {
      for (final removed in [0, 1]) {
        await scan(['I1/B1/1500']);
        c.removePick(s().scans[removed].id);
        await scan(['MGS-5']);
        expect({for (final r in rows()) r.$4}, {'MGS-5'}, reason: 'part $removed removed');
        c.resetAll();
        await prefs.clear();
        container.dispose();
        await open();
      }
    });

    test('lock off: the part left, tapped, takes the bin scanned for it', () async {
      await scan(['I1/B1/1500']);
      c.removePick(s().scans.last.id);
      c.awaitRowBin(s().scans.single.id);
      await scan(['MGS-5']);
      expect(rows(), [(1, 'B1', 1000.0, 'MGS-5')]);
    });

    test('left before its bin was scanned and opened again, both parts take it', () async {
      await scan(['I1/B1/1500']);
      await pumpEventQueue();
      container.dispose();
      await open();
      expect(s().unscannedQty, 1500);
      await scan(['MGS-5']);
      expect(rows(), [(1, 'B1', 1000.0, 'MGS-5'), (2, 'B1', 500.0, 'MGS-5')]);
    });

    test('the line tapped is filled first, then the others from the top', () async {
      c.select(2);
      await scan(['I1/B1/1500']);
      expect([for (final r in rows()) (r.$1, r.$3)], [(3, 1000.0), (1, 500.0)]);
    });

    test('a pallet is taken in whole or not at all', () async {
      await scan(['MGS-1', 'NVE/B1/1500/B2/1400']);
      expect([for (final r in rows()) (r.$1, r.$2, r.$3)],
          [(1, 'B1', 1000.0), (2, 'B1', 500.0), (2, 'B2', 500.0), (3, 'B2', 900.0)]);
      final before = rows();
      expect(await c.handleScan('NVE/B3/50/B4/60'), ScanTone.error);
      expect(rows(), before);
    });
  });

  for (final locale in ['en', 'de', 'hu']) {
    testWidgets('$locale: GR from Order shows both parts as cards and says why', (tester) async {
      tester.view.physicalSize = const Size(720, 2400);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [...overrides(), sessionProvider.overrideWith(() => SignedIn(const {}))],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: Locale(locale),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const PoReceiptPage(docEntry: 7),
        ),
      ));
      Future<void> settle() async {
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await settle();
      final box = ProviderScope.containerOf(tester.element(find.byType(PoReceiptPage)));
      final c = box.read(grpoControllerProvider(7).notifier);
      for (final code in ['I1/B1/1000', 'I1/B2/800', 'I1/B3/1000']) {
        await c.handleScan(code);
      }
      await settle();

      final rows = box.read(grpoControllerProvider(7)).requireValue.rows;
      double shown(ReceiptRow r) => tester
          .widget<RowQuantity>(
              find.descendant(of: find.byKey(ValueKey('row-${r.id}')), matching: find.byType(RowQuantity)))
          .value;
      expect([for (final r in rows) shown(r)], [1000, 800, 200, 800]);
      final qty = Fmt.qty(1000);
      expect(
          find.text(switch (locale) {
            'de' => 'I1: $qty auf 2 Zeilen verteilt',
            'hu' => 'I1: $qty elosztva 2 sorra',
            _ => 'I1: $qty split over 2 lines',
          }),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
