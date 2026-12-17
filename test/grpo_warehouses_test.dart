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
import 'package:mwm_app/shared/state/settings_controller.dart';

const _items = {
  'A': Item(code: 'A', description: 'A', group: '', uom: 'Kg', gtin: ''),
  'B': Item(code: 'B', description: 'B', group: '', uom: 'Kg', gtin: ''),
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

  @override
  Future<PurchaseOrder> order(int docEntry) async => PurchaseOrder(
        docEntry: docEntry,
        docNum: 1,
        vendor: const BusinessPartner(cardCode: 'V1', name: 'Vendor', city: ''),
        docDate: DateTime(2026),
        dueDate: DateTime(2026),
        warehouseCode: 'MGS',
        lines: const [
          PoLine(lineNum: 0, itemCode: 'A', orderedQty: 5, warehouseCode: 'MGS'),
          PoLine(lineNum: 1, itemCode: 'B', orderedQty: 5, warehouseCode: 'FGS'),
          PoLine(lineNum: 2, itemCode: 'A', orderedQty: 3, receivedQty: 3, warehouseCode: 'MGS'),
        ],
      );

  @override
  Future<PostingResult> postReceipt(int docEntry, LocationRef destination, List<ReceiptLineInput> lines,
      {required String user}) async {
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

  setUp(() async {
    inventory = _Inventory();
    orders = _Orders();
    final container = ProviderContainer(overrides: [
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
  });

  test('a PO with MGS and FGS lines receives each line in its own warehouse', () async {
    expect(s().po.warehouseLabel, 'MGS, FGS');

    // Without a scanned bin each line goes to its warehouse's default bin.
    expect(await c.handleScan('A'), ScanTone.success);
    expect(await c.handleScan('B'), ScanTone.success);
    expect(s().destination, const LocationRef('FGS', 'FGS-SYSTEM-BIN-LOCATION'));
    expect(inventory.costChecked, ['A|MGS', 'B|FGS']);

    // An FGS bin is not "location must be in warehouse MGS": it becomes the
    // FGS bin, and the MGS line keeps its own.
    expect(await c.handleScan('FGS-90-9-9'), ScanTone.success);
    expect(await c.handleScan('B'), ScanTone.success);

    await c.post();
    final byLine = {for (final l in orders.posted!) l.lineNum: l};
    expect(byLine[0]!.to, const LocationRef('MGS', 'MGS-REC'));
    expect(byLine[1]!.to, const LocationRef('FGS', 'FGS-90-9-9'));
    expect(byLine[1]!.quantity, 2);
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
    expect(s().draftFor(0).quantity, 5, reason: 'still received');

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
    expect(s().draftFor(0).batch, isNull);
    await c.post();
    expect(orders.posted!.single.batch, isNull);
  });

  test('a bin of a warehouse no line uses is refused', () async {
    expect(await c.handleScan('RMS-01'), ScanTone.error);
    expect(s().notice!.code, NoticeCode.wrongWarehouse);
    expect(s().notice!.arg('warehouse'), 'MGS, FGS');
  });
}
