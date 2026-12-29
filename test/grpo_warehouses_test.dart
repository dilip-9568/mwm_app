import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/core/scanner/scan_notice.dart';
import 'package:mwm_app/features/goods_receipt_po/application/grpo_controller.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/item.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/scan_resolution.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/repositories/document_repositories.dart';
import 'package:mwm_app/shared/repositories/inventory_repository.dart';
import 'package:mwm_app/shared/repositories/providers.dart';
import 'package:mwm_app/shared/repositories/settings_repository.dart';
import 'package:mwm_app/shared/state/settings_controller.dart';
import 'package:mwm_app/shared/validation/validators.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _items = {
  'A': Item(code: 'A', description: 'A', group: '', uom: 'Kg', gtin: ''),
  'B': Item(code: 'B', description: 'B', group: '', uom: 'Kg', gtin: ''),
  'K': Item(code: 'K', description: 'K', group: '', uom: 'Kg', gtin: '', management: ItemManagement.batch),
};

/// Codes starting with MGS / FGS / RMS are bins of that warehouse; anything
/// else is the item of that code.
class _Inventory implements InventoryRepository {
  final costChecked = <String>[];

  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async {
    final parsed = ParsedBarcode(raw: raw, normalized: raw, format: BarcodeFormat.plain, symbology: '');
    if (['MGS', 'FGS', 'RMS'].any(raw.startsWith)) {
      return ScanResolution(
        parsed: parsed,
        target: ScanTarget.bin,
        bin: BinLocation(code: raw, warehouseCode: raw.substring(0, 3), zone: ''),
      );
    }
    // "A/X1": item A from a label carrying batch X1 (GS1 AI 10).
    final [code, ...batch] = raw.split('/');
    return ScanResolution(
      parsed: ParsedBarcode(
        raw: raw,
        normalized: raw,
        format: BarcodeFormat.plain,
        symbology: '',
        elements: [for (final b in batch) Gs1Element('10', b)],
      ),
      target: ScanTarget.item,
      item: _items[code],
    );
  }

  @override
  Future<Map<String, Item>> items(Iterable<String> codes) async => _items;

  @override
  Future<List<Warehouse>> warehouses() async => const [
        Warehouse(code: 'MGS', name: 'MGS', city: '', country: '', defaultBin: 'MGS-REC'),
        Warehouse(code: 'FGS', name: 'FGS', city: '', country: '', defaultBin: 'FGS-SYSTEM-BIN-LOCATION'),
      ];

  @override
  Future<double?> warehouseCost(String itemCode, String warehouseCode) async {
    costChecked.add('$itemCode|$warehouseCode');
    return 3;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// PO with item A in MGS and item B in FGS, and a third line (A again)
/// received in full by an earlier receipt.
class _Orders implements PurchaseOrderRepository {
  List<ReceiptLineInput>? posted;
  List<PoLine> lines = const [
    PoLine(lineNum: 0, itemCode: 'A', orderedQty: 5, warehouseCode: 'MGS'),
    PoLine(lineNum: 1, itemCode: 'B', orderedQty: 5, warehouseCode: 'FGS'),
    PoLine(lineNum: 2, itemCode: 'A', orderedQty: 3, receivedQty: 3, warehouseCode: 'MGS'),
  ];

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
    return PostingResult(object: SapObject.goodsReceiptPo, docNum: 1, postedAt: DateTime(2026), lineCount: 1, quantity: 1);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Inventory inventory;
  late _Orders orders;
  late GrpoController c;
  late GrpoState Function() s;
  late Future<void> Function() reload;

  setUp(() async {
    inventory = _Inventory();
    orders = _Orders();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      inventoryRepositoryProvider.overrideWithValue(inventory),
      purchaseOrderRepositoryProvider.overrideWithValue(orders),
      barcodeParserProvider.overrideWithValue(const BarcodeParser()),
    ]);
    addTearDown(container.dispose);
    final provider = grpoControllerProvider(7);
    container.listen(provider, (_, _) {});
    await container.read(provider.future);
    c = container.read(provider.notifier);
    s = () => container.read(provider).requireValue;
    reload = () async {
      container.invalidate(provider);
      await container.read(provider.future);
      c = container.read(provider.notifier);
    };
  });

  test('a PO with MGS and FGS lines receives each line in its own warehouse', () async {
    expect(s().po.warehouseLabel, 'MGS, FGS');

    // Without a scanned bin each line goes to its warehouse's default bin.
    expect(await c.handleScan('A'), ScanTone.success);
    expect(await c.handleScan('B'), ScanTone.success);
    expect(s().destination, const LocationRef('FGS', 'FGS-SYSTEM-BIN-LOCATION'));
    expect(inventory.costChecked, ['A|MGS', 'B|FGS']);

    // An FGS bin is not "location must be in warehouse MGS": with no bin
    // locked it is for the last scan, and the MGS row keeps its own.
    expect(await c.handleScan('FGS-90-9-9'), ScanTone.success);
    expect(s().notice!.code, NoticeCode.rowLocationSet);
    expect(await c.handleScan('B'), ScanTone.success);

    await c.post();
    expect([for (final l in orders.posted!) (l.lineNum, l.to)], const [
      (0, LocationRef('MGS', 'MGS-REC')),
      (1, LocationRef('FGS', 'FGS-90-9-9')),
      (1, LocationRef('FGS', 'FGS-SYSTEM-BIN-LOCATION')),
    ]);
    // Each scan is its own row; the posting adds them up per PO line.
    expect([for (final l in orders.posted!) if (l.lineNum == 1) l.quantity], [1, 1]);
  });

  test('as in the old app, received lines are not listed and a fully scanned line disappears', () async {
    List<int> nums(List<PoLine> lines) => [for (final l in lines) l.lineNum];
    expect(nums(s().toScanLines), [0, 1]);

    for (var i = 0; i < 4; i++) {
      await c.handleScan('A');
    }
    expect(nums(s().toScanLines), [0, 1], reason: 'partly scanned stays');

    await c.handleScan('A');
    expect(nums(s().toScanLines), [1]);
    expect(s().quantityOf(0), 5, reason: 'still received');

    // Tab walks the lines still to scan only.
    c.selectNext();
    expect(s().selected, 1);
    c.selectNext();
    expect(s().selected, 1);

    // Removed again, it is back among the order lines.
    c.clearLine(0);
    expect(nums(s().toScanLines), [0, 1]);
  });

  test('selecting a line shows its warehouse bin in the header', () async {
    await c.handleScan('FGS-90-9-9');
    c.select(0);
    expect(s().destination, const LocationRef('MGS', 'MGS-REC'));
    c.select(1);
    expect(s().destination, const LocationRef('FGS', 'FGS-90-9-9'));
  });

  test('a label batch is not kept for an item that is not batch-managed', () async {
    expect(await c.handleScan('A/X1'), ScanTone.success);
    expect(s().rowsOf(0).single.draft.batch, isNull);
    await c.post();
    expect(orders.posted!.single.batch, isNull);
  });

  group('every scan is its own row (old app)', () {
    test('lowering or removing one row keeps the others', () async {
      for (var i = 0; i < 3; i++) {
        await c.handleScan('A');
      }
      expect(s().rowsOf(0), hasLength(3));

      final first = s().rows.first;
      c.updateRow(first.id, first.draft.copyWith(quantity: 0.5));
      expect([for (final r in s().rows) r.draft.quantity], [0.5, 1, 1]);
      c.updateRow(first.id, first.draft.copyWith(quantity: 999));
      expect([for (final r in s().rows) r.draft.quantity], [3, 1, 1], reason: 'never past the open quantity');
      c.removeRow(s().rows.last.id);
      expect([for (final r in s().rows) r.draft.quantity], [3, 1]);
    });

    test('a fully scanned line is listed again once a row is lowered', () async {
      for (var i = 0; i < 5; i++) {
        await c.handleScan('A');
      }
      expect(s().toScanLines.map((l) => l.lineNum), [1]);
      expect(await c.handleScan('A'), ScanTone.error);
      c.updateRow(s().rows.first.id, const ReceiptLineDraft());
      expect(s().toScanLines.map((l) => l.lineNum), [0, 1]);
    });

    test('one line takes two scanned batches, each posted with its own quantity', () async {
      orders.lines = const [PoLine(lineNum: 0, itemCode: 'K', orderedQty: 5, warehouseCode: 'MGS')];
      await reload();
      expect(await c.handleScan('K/X1'), ScanTone.success);
      expect(await c.handleScan('K/X2'), ScanTone.success);
      expect(await c.handleScan('K/X2'), ScanTone.success);
      expect(c.validate(), isEmpty);

      await c.post();
      expect([for (final l in orders.posted!) (l.lineNum, l.batch, l.quantity)], [(0, 'X1', 1), (0, 'X2', 1), (0, 'X2', 1)]);
    });
  });

  group('each scan keeps its own bin (old app)', () {
    List<String?> bins() => [for (final r in s().rows) s().destinationOf(r).binCode];

    test('one line is received into two bins', () async {
      await c.handleScan('MGS-01');
      await c.handleScan('A');
      await c.handleScan('A');
      await c.handleScan('MGS-02');
      await c.handleScan('A');
      expect(bins(), ['MGS-01', 'MGS-01', 'MGS-02']);
      expect(s().destinationLabel, 'MGS-01, MGS-02');

      // Changing a quantity does not touch the bin.
      c.updateRow(s().rows.first.id, const ReceiptLineDraft(quantity: 2));
      expect(bins(), ['MGS-01', 'MGS-01', 'MGS-02']);

      await c.post();
      expect([for (final l in orders.posted!) (l.quantity, l.to!.binCode)], [(2, 'MGS-01'), (1, 'MGS-01'), (1, 'MGS-02')]);
    });

    test('with no bin locked, a bin goes to the last scan, and the next one is locked', () async {
      await c.handleScan('A');
      await c.handleScan('A');
      await c.handleScan('MGS-01');
      expect(bins(), ['MGS-REC', 'MGS-01']);
      expect(s().destinationLocked, isFalse);

      await c.handleScan('MGS-02');
      expect(bins(), ['MGS-REC', 'MGS-01']);
      expect((s().destination.binCode, s().destinationLocked), ('MGS-02', true));
      await c.handleScan('A');
      expect(bins(), ['MGS-REC', 'MGS-01', 'MGS-02']);
    });

    test('releasing the bin does not move the last scan to the next bin', () async {
      await c.handleScan('MGS-01');
      await c.handleScan('A');
      await c.handleScan('MGS-01');
      expect(s().destinationLocked, isFalse);
      await c.handleScan('MGS-02');
      expect(bins(), ['MGS-01']);
      expect(s().destination.binCode, 'MGS-02');
    });
  });

  test('a bin of a warehouse no line uses is refused', () async {
    expect(await c.handleScan('RMS-01'), ScanTone.error);
    expect(s().notice!.code, NoticeCode.wrongWarehouse);
    expect(s().notice!.arg('warehouse'), 'MGS, FGS');
  });
}
