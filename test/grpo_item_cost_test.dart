import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/core/scanner/scan_notice.dart';
import 'package:mwm_app/features/goods_receipt_po/application/grpo_controller.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/item.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/scan_resolution.dart';
import 'package:mwm_app/shared/repositories/document_repositories.dart';
import 'package:mwm_app/shared/repositories/inventory_repository.dart';
import 'package:mwm_app/shared/repositories/providers.dart';
import 'package:mwm_app/shared/repositories/settings_repository.dart';
import 'package:mwm_app/shared/state/settings_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _items = {
  'A': Item(code: 'A', description: 'A', group: '', uom: 'Kg', gtin: ''),
  'B': Item(code: 'B', description: 'B', group: '', uom: 'Kg', gtin: ''),
};

/// Every scan is the item of that code; warehouse MGS has bins.
class _Inventory implements InventoryRepository {
  final noCost = <String>{};

  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async => ScanResolution(
        parsed: ParsedBarcode(raw: raw, normalized: raw, format: BarcodeFormat.plain, symbology: ''),
        target: ScanTarget.item,
        item: _items[raw],
      );

  @override
  Future<Map<String, Item>> items(Iterable<String> codes) async => _items;

  @override
  Future<List<Warehouse>> warehouses() async =>
      const [Warehouse(code: 'MGS', name: 'MGS', city: '', country: '', defaultBin: 'MGS-REC')];

  @override
  Future<double?> warehouseCost(String itemCode, String warehouseCode) async =>
      noCost.contains('$itemCode|$warehouseCode') ? 0 : 3;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Orders implements PurchaseOrderRepository {
  _Orders({this.priceA});

  /// Unit price of line A (null = not known).
  final double? priceA;

  @override
  Future<PurchaseOrder> order(int docEntry) async => PurchaseOrder(
        docEntry: docEntry,
        docNum: 1,
        vendor: const BusinessPartner(cardCode: 'V1', name: 'Vendor', city: ''),
        docDate: DateTime(2026),
        dueDate: DateTime(2026),
        warehouseCode: 'MGS',
        lines: [
          PoLine(lineNum: 0, itemCode: 'A', orderedQty: 5, unitPrice: priceA),
          const PoLine(lineNum: 1, itemCode: 'B', orderedQty: 5),
        ],
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<(GrpoController, GrpoState Function())> _open(_Inventory inventory, _Orders orders) async {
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
  return (container.read(provider.notifier), () => container.read(provider).requireValue);
}

void main() {
  test('GRPO: a PO line without a unit price is refused at the scan', () async {
    final (c, s) = await _open(_Inventory(), _Orders(priceA: 0));

    expect(await c.handleScan('A'), ScanTone.error);
    expect(s().notice!.code, NoticeCode.noUnitPrice);
    expect(s().notice!.arg('item'), 'A');
    expect(s().notice!.arg('order'), 'OPOR 1');
    expect(s().totalNow, 0);

    expect(await c.handleScan('B'), ScanTone.success);
    expect(s().quantityOf(1), 1);
  });

  test('GRPO: a PO line with a unit price is received', () async {
    final (c, s) = await _open(_Inventory(), _Orders(priceA: 2.5));
    expect(await c.handleScan('A'), ScanTone.success);
    expect(s().quantityOf(0), 1);
  });

  test('GRPO: an item without cost in the receiving warehouse is refused at the scan', () async {
    final inventory = _Inventory()..noCost.add('A|MGS');
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      inventoryRepositoryProvider.overrideWithValue(inventory),
      purchaseOrderRepositoryProvider.overrideWithValue(_Orders()),
      barcodeParserProvider.overrideWithValue(const BarcodeParser()),
    ]);
    addTearDown(container.dispose);
    final provider = grpoControllerProvider(7);
    container.listen(provider, (_, _) {});
    await container.read(provider.future);
    final c = container.read(provider.notifier);
    GrpoState s() => container.read(provider).requireValue;

    expect(await c.handleScan('A'), ScanTone.error);
    expect(s().notice!.code, NoticeCode.noItemCost);
    expect(s().notice!.arg('warehouse'), 'MGS');
    expect(s().totalNow, 0);

    expect(await c.handleScan('B'), ScanTone.success);
    expect(s().quantityOf(1), 1);
  });
}
