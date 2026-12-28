import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/core/scanner/scan_notice.dart';
import 'package:mwm_app/features/stock_take/application/stock_take_controller.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/item.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/scan_resolution.dart';
import 'package:mwm_app/shared/repositories/document_repositories.dart';
import 'package:mwm_app/shared/repositories/inventory_repository.dart';
import 'package:mwm_app/shared/repositories/providers.dart';
import 'package:mwm_app/shared/repositories/service_layer/service_layer_client.dart';
import 'package:mwm_app/shared/state/settings_controller.dart';

const _items = {
  'K': Item(code: 'K', description: 'K', group: '', uom: 'Kg', gtin: '', management: ItemManagement.batch),
  'P': Item(code: 'P', description: 'P', group: '', uom: 'Kg', gtin: ''),
  'N': Item(code: 'N', description: 'N', group: '', uom: 'Kg', gtin: '', management: ItemManagement.batch),
};

/// "K/X1" is item K of batch X1, "K/X1/20" a container of 20 of it.
class _Inventory implements InventoryRepository {
  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async {
    if (raw.startsWith('MGS')) {
      return ScanResolution(
        parsed: ParsedBarcode(
            raw: raw, normalized: raw, format: BarcodeFormat.plain, symbology: '', elements: const []),
        target: ScanTarget.bin,
        bin: BinLocation(code: raw, warehouseCode: 'MGS', zone: ''),
      );
    }
    final [code, ...rest] = raw.split('/');
    return ScanResolution(
      parsed: ParsedBarcode(
        raw: raw,
        normalized: raw,
        format: BarcodeFormat.plain,
        symbology: '',
        elements: [
          if (rest.isNotEmpty) Gs1Element('10', rest.first),
          if (rest.length > 1) Gs1Element('3100', rest[1].padLeft(6, '0')),
        ],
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
  final retries = <bool>[];
  Object? fail;
  List<CountLine> lines = const [
    CountLine(lineNum: 1, itemCode: 'K', binCode: 'MGS1', expectedQty: 5),
    CountLine(lineNum: 2, itemCode: 'P', binCode: 'MGS1', expectedQty: 3),
    CountLine(lineNum: 3, itemCode: 'P', binCode: 'MGS2', expectedQty: 9),
  ];

  @override
  Future<InventoryCounting> counting(int docEntry) async => InventoryCounting(
      docEntry: docEntry, docNum: 1, warehouseCode: 'MGS', title: '', countDate: DateTime(2026), lines: lines);
  @override
  Future<void> saveBinCount(int docEntry, String binCode, List<CountInput> counts, {bool retry = false}) async {
    retries.add(retry);
    if (fail case final e?) throw e;
    saved = counts;
  }
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Inventory Count, one row per scan and one quantity per batch in SAP, as
/// the old app's `UpdateStockCount`.
void main() {
  late _Countings countings;
  late BinCountController c;
  late BinCountState Function() s;

  Future<void> open({bool scanned = true}) async {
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
    if (scanned) c.confirmBin();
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
      CountLine(lineNum: 4, itemCode: 'N', binCode: 'MGS1', expectedQty: 3),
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

  group('a counted bin', () {
    CountLine k(double? qty, {Map<String, double> batches = const {}}) =>
        CountLine(lineNum: 1, itemCode: 'K', binCode: 'MGS1', expectedQty: 5, countedQty: qty, batches: batches);
    CountLine p(double? qty) =>
        CountLine(lineNum: 2, itemCode: 'P', binCode: 'MGS1', expectedQty: 3, countedQty: qty);
    CountLine other(double? qty) =>
        CountLine(lineNum: 3, itemCode: 'P', binCode: 'MGS2', expectedQty: 9, countedQty: qty);

    test('is locked once all its items are counted and one is not zero', () async {
      for (final (lines, locked, zero) in [
        ([k(null), p(null)], false, false),
        ([k(5), p(null)], false, false),
        ([k(0), p(null)], false, false),
        ([k(5), p(0)], true, false),
        ([k(5), p(3)], true, false),
        ([k(0), p(0)], false, true),
        ([k(null), p(null), other(9)], false, false),
      ]) {
        countings.lines = lines;
        final c = await countings.counting(1);
        expect((c.isLocked('MGS1'), c.isZero('MGS1')), (locked, zero),
            reason: '${lines.map((l) => l.countedQty)}');
      }
      // Closed in SAP, a zero is the result.
      countings.lines = [k(0), p(0), other(null)];
      final open = await countings.counting(1);
      expect(open.countedBins, isEmpty);
      expect(open.copyWith(completed: true).countedBins, {'MGS1'});
      countings.lines = [other(9)];
      expect((await countings.counting(1)).isLocked('MGS2'), isTrue);
      expect((await countings.counting(1)).isLocked('MGS9'), isFalse);
    });

    test('set to zero in SAP is counted like a new one: what is not counted again is taken back', () async {
      // SAP may keep the batches of the count before.
      countings.lines = [k(0, batches: {'X1': 5}), p(0)];
      await open();
      expect((s().locked, s().partCounted, s().rows.length, s().countedLines), (false, false, 0, 0));
      // Opened and left again: nothing to save.
      expect((s().dirty, s().canSave), (false, false));
      await c.handleScan('K/X2/4');
      expect((s().dirty, s().locksOnSave), (true, false));
      await c.save();
      expect([for (final i in countings.saved!) (i.lineNum, i.quantity, i.batches.toString())],
          [(1, 4, '{X2: 4.0}'), (2, null, '{}')]);
      c.addEntered(2, 0);
      expect(s().locksOnSave, isTrue);
    });

    test('is not moved on to; once set to zero in SAP it is', () async {
      countings.lines = [k(null), other(9)];
      await open();
      expect(await c.handleScan('MGS2'), ScanTone.error);
      expect((s().notice!.code, s().notice!.args['bin'], c.takeNextBin()), (NoticeCode.binCounted, 'MGS2', null));
      countings.lines = [k(null), other(0)];
      expect(await c.handleScan('MGS2'), ScanTone.info);
      expect(c.takeNextBin(), 'MGS2');
    });

    test('is overwritten only by a save that failed before', () async {
      await open();
      await c.handleScan('K/X1');
      countings.fail = const BinCountedException();
      await expectLater(c.save(), throwsA(isA<BinCountedException>()));
      countings.fail = const SapException('no answer');
      await expectLater(c.save(), throwsA(isA<SapException>()));
      countings.fail = null;
      await c.save();
      expect(countings.retries, [false, false, true]);
    });
  });

  test('nothing is counted before the bin is scanned', () async {
    await open(scanned: false);
    expect(await c.handleScan('K/X1'), ScanTone.error);
    expect((s().notice!.code, s().notice!.args['item'], s().rows.length), (NoticeCode.scanBinFirst, 'K', 0));
    expect(await c.handleScan('MGS9'), ScanTone.error);
    expect((s().notice!.code, s().binConfirmed), (NoticeCode.wrongBin, false));
    expect(await c.handleScan('MGS1'), ScanTone.success);
    expect(await c.handleScan('K/X1'), ScanTone.success);
    expect(s().rows.length, 1);
  });

  test('another bin of the document is handed to the page, once', () async {
    await open();
    await c.handleScan('MGS2');
    expect((c.takeNextBin(), c.takeNextBin()), ('MGS2', null));
    await c.handleScan('MGS9');
    expect(c.takeNextBin(), isNull);
  });

  test('scans of one batch are one card with its total and containers, the latest last', () async {
    await open();
    for (final code in ['K/X1', 'K/X2', 'K/X1', 'K/X1']) {
      await c.handleScan(code);
    }
    expect([for (final g in s().groups) (g.batch, g.quantity, g.containers)], [('X2', 1, 1), ('X1', 3, 3)]);
    c.addEntered(2, 4);
    expect((s().groups.last.quantity, s().groups.last.containers), (4, null));
    expect(s().total, '8 Kg');
  });

  test('+ and − on a card add and take one container, and the cards keep their places', () async {
    await open();
    for (final code in ['K/X1/20', 'K/X2/20', 'K/X1/20', 'K/X3/20']) {
      await c.handleScan(code);
    }
    CountGroup x1() => s().groups.firstWhere((g) => g.batch == 'X1');
    List<(String?, double, int?)> cards() => [for (final g in s().groups) (g.batch, g.quantity, g.containers)];
    c.addOne(x1());
    expect(cards(), [('X2', 20, 1), ('X1', 60, 3), ('X3', 20, 1)]);
    for (final (quantity, containers) in [(40.0, 2), (20.0, 1), (20.0, 1)]) {
      c.takeOne(x1());
      expect(cards(), [('X2', 20, 1), ('X1', quantity, containers), ('X3', 20, 1)]);
    }
    // Part of a container: + adds a full one, − takes the latest off.
    c.setRowQty(x1().rows.single.id, 15);
    expect(x1().step, 15);
    c.addOne(x1());
    expect((x1().quantity, x1().containers), (35, 2));
    c.takeOne(x1());
    expect((x1().quantity, x1().containers), (15, 1));
    // More than one container typed on one scan is changed there.
    c.setRowQty(x1().rows.single.id, 60);
    c.takeOne(x1());
    expect((x1().quantity, x1().containers), (40, 1));
    c.addOne(x1());
    expect((x1().quantity, x1().containers), (60, 1));
    await c.save();
    expect(countings.saved!.single.batches, {'X1': 60, 'X2': 20, 'X3': 20});
  });

  test('+ and − change a typed or saved quantity by 1, without making up a container', () async {
    countings.lines = const [
      CountLine(lineNum: 1, itemCode: 'K', binCode: 'MGS1', expectedQty: 5, countedQty: 1, batches: {'X1': 1}),
      CountLine(lineNum: 2, itemCode: 'P', binCode: 'MGS1', expectedQty: 3),
    ];
    await open();
    c.addEntered(2, 1);
    for (final n in [0, 1]) {
      c.addOne(s().groups[n]);
      c.addOne(s().groups[n]);
      c.takeOne(s().groups[n]);
    }
    expect([for (final g in s().groups) (g.quantity, g.containers, g.rows.length)], [(2, null, 1), (2, null, 1)]);
  });

  test('a container count is not made up for a quantity saved earlier', () async {
    countings.lines = const [
      CountLine(lineNum: 1, itemCode: 'K', binCode: 'MGS1', expectedQty: 5, countedQty: 2, batches: {'X1': 2}),
    ];
    await open();
    await c.handleScan('K/X1');
    expect((s().groups.single.quantity, s().groups.single.containers), (3, null));
  });

  test('only a count that differs from SAP is unsaved', () async {
    countings.lines = const [
      CountLine(
          lineNum: 1, itemCode: 'K', binCode: 'MGS1', expectedQty: 5, countedQty: 6, batches: {'X1': 2, 'X2': 3}),
      CountLine(lineNum: 2, itemCode: 'P', binCode: 'MGS1', expectedQty: 3, countedQty: 0),
      CountLine(lineNum: 4, itemCode: 'N', binCode: 'MGS1', expectedQty: 3),
    ];
    await open();
    expect((s().dirty, s().partCounted), (false, true));
    await c.handleScan('K/X1');
    expect(s().dirty, isTrue);
    c.removeRow(s().rows.last.id);
    expect(s().dirty, isFalse);
    // Same total, other batches.
    c.setRowQty(s().rows[0].id, 3);
    c.setRowQty(s().rows[1].id, 2);
    expect((s().countedOf(1), s().dirty), (6, true));
    c.setRowQty(s().rows[0].id, 2);
    c.setRowQty(s().rows[1].id, 3);
    expect(s().dirty, isFalse);
    c.clearCount(2);
    expect(s().dirty, isTrue);
    c.clearAll();
    expect((s().dirty, s().partCounted), (true, true));
  });
}
