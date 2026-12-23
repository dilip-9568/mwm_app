import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/core/scanner/scan_notice.dart';
import 'package:mwm_app/features/stock_take/application/stock_take_controller.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/item.dart';
import 'package:mwm_app/shared/models/scan_resolution.dart';
import 'package:mwm_app/shared/repositories/document_repositories.dart';
import 'package:mwm_app/shared/repositories/inventory_repository.dart';
import 'package:mwm_app/shared/repositories/providers.dart';
import 'package:mwm_app/shared/state/settings_controller.dart';

const _items = {
  'K': Item(code: 'K', description: 'K', group: '', uom: 'Kg', gtin: '', management: ItemManagement.batch),
  'P': Item(code: 'P', description: 'P', group: '', uom: 'Kg', gtin: ''),
  'N': Item(code: 'N', description: 'N', group: '', uom: 'Kg', gtin: '', management: ItemManagement.batch),
};

/// "K/X1" is item K of batch X1.
class _Inventory implements InventoryRepository {
  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async {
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
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Countings implements CountingRepository {
  List<CountInput>? saved;
  List<CountLine> lines = const [
    CountLine(lineNum: 1, itemCode: 'K', binCode: 'MGS1', expectedQty: 5),
    CountLine(lineNum: 2, itemCode: 'P', binCode: 'MGS1', expectedQty: 3),
    CountLine(lineNum: 3, itemCode: 'P', binCode: 'MGS2', expectedQty: 9),
  ];

  @override
  Future<InventoryCounting> counting(int docEntry) async => InventoryCounting(
      docEntry: docEntry, docNum: 1, warehouseCode: 'MGS', title: '', countDate: DateTime(2026), lines: lines);
  @override
  Future<void> saveBinCount(int docEntry, String binCode, List<CountInput> counts) async => saved = counts;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Inventory Count, one row per scan and one quantity per batch in SAP, as
/// the old app's `UpdateStockCount`.
void main() {
  late _Countings countings;
  late BinCountController c;
  late BinCountState Function() s;

  Future<void> open() async {
    final container = ProviderContainer(overrides: [
      inventoryRepositoryProvider.overrideWithValue(_Inventory()),
      countingRepositoryProvider.overrideWithValue(countings),
      barcodeParserProvider.overrideWithValue(const BarcodeParser()),
    ]);
    addTearDown(container.dispose);
    final provider = binCountProvider((3, 'MGS1'));
    container.listen(provider, (_, _) {});
    await container.read(provider.future);
    c = container.read(provider.notifier);
    s = () => container.read(provider).requireValue;
  }

  setUp(() => countings = _Countings());

  List<(int, String?, double)> rows() => [for (final r in s().rows) (r.lineNum, r.batch, r.quantity)];

  test('every scan is its own row; one line sends its total and each batch', () async {
    await open();
    for (final code in ['K/X1', 'K/X1', 'K/X2', 'P']) {
      expect(await c.handleScan(code), ScanTone.success);
    }
    expect(rows(), [(1, 'X1', 1), (1, 'X1', 1), (1, 'X2', 1), (2, null, 1)]);

    c.setRowQty(s().rows.first.id, 0.5);
    expect(rows(), [(1, 'X1', 0.5), (1, 'X1', 1), (1, 'X2', 1), (2, null, 1)]);
    expect((s().countedOf(1), s().countedOf(2), s().countedLines), (2.5, 1, 2));

    await c.save();
    expect([for (final i in countings.saved!) (i.lineNum, i.quantity)], [(1, 2.5), (2, 1)]);
    expect(countings.saved!.first.batches, {'X1': 1.5, 'X2': 1});
  });

  test('a batch-managed item is counted by its batch', () async {
    await open();
    expect(await c.handleScan('K'), ScanTone.error);
    expect(s().notice!.code, NoticeCode.batchRequired);
    c.addEntered(1, 4);
    expect(s().rows, isEmpty);
  });

  test('an item not listed gets one new line for all its batches', () async {
    await open();
    expect(await c.handleScan('N/B1'), ScanTone.warning);
    expect(s().notice!.code, NoticeCode.unexpectedItem);
    await c.handleScan('N/B2');
    await c.handleScan('N/B2');
    expect([for (final l in s().found) (l.itemCode, l.countedQty)], [('N', 3)]);

    await c.save();
    // Lines never counted are left out, not saved as 0.
    expect([for (final i in countings.saved!) (i.lineNum, i.itemCode, i.quantity)], [(null, 'N', 3)]);
    expect(countings.saved!.last.batches, {'B1': 1, 'B2': 2});

    for (final r in s().rows) {
      c.removeRow(r.id);
    }
    expect(s().found, isEmpty);
  });

  test('a typed count is one row, never added to a line already counted', () async {
    await open();
    c.addEntered(2, 3);
    expect(rows(), [(2, null, 3)]);
    c.addEntered(2, 3);
    expect(s().countedOf(2), 3);
    c.clearCount(2);
    expect(s().countedOf(2), isNull);
    c.addEntered(2, 0);
    expect((s().countedOf(2), s().rows.length), (0, 0));
    await c.handleScan('P');
    expect(s().countedOf(2), 1);
  });

  test('only counted lines are saved, a counted 0 included', () async {
    await open();
    expect(s().canSave, isFalse);
    await c.handleScan('K/X1');
    await c.save();
    expect([for (final i in countings.saved!) (i.lineNum, i.quantity)], [(1, 1)]);
    expect((s().countedLines, s().totalLines), (1, 2));

    c.addEntered(2, 0);
    await c.save();
    expect([for (final i in countings.saved!) (i.lineNum, i.quantity)], [(1, 1), (2, 0)]);
  });

  test('a saved count that is removed is taken back in SAP', () async {
    countings.lines = const [
      CountLine(lineNum: 1, itemCode: 'K', binCode: 'MGS1', expectedQty: 5, countedQty: 2, batches: {'X1': 2}),
      CountLine(lineNum: 2, itemCode: 'P', binCode: 'MGS1', expectedQty: 3, countedQty: 0),
      CountLine(lineNum: 4, itemCode: 'N', binCode: 'MGS1', expectedQty: 3),
    ];
    await open();
    c.clearCount(2);
    await c.save();
    expect([for (final i in countings.saved!) (i.lineNum, i.quantity)], [(1, 2), (2, null)]);
    c.clearAll();
    expect(s().canSave, isTrue);
  });

  test('a saved count reopens as one row per batch and goes on from there', () async {
    countings.lines = const [
      CountLine(
          lineNum: 1, itemCode: 'K', binCode: 'MGS1', expectedQty: 5, countedQty: 6, batches: {'X1': 2, 'X2': 3}),
      CountLine(lineNum: 2, itemCode: 'P', binCode: 'MGS1', expectedQty: 3, countedQty: 0),
    ];
    await open();
    // 1 was saved without a batch by an earlier version.
    expect(rows(), [(1, 'X1', 2), (1, 'X2', 3), (1, null, 1)]);
    expect((s().countedOf(2), s().countedLines), (0, 2));

    await c.handleScan('K/X2');
    await c.save();
    expect(countings.saved!.first.quantity, 7);
    expect(countings.saved!.first.batches, {'X1': 2, 'X2': 4});

    c.clearAll();
    expect((s().rows.length, s().countedLines), (0, 0));
  });
}
