import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/core/scanner/scan_notice.dart';
import 'package:mwm_app/features/picking/application/pick_drafts.dart';
import 'package:mwm_app/features/picking/application/picking_controller.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/item.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/scan_resolution.dart';
import 'package:mwm_app/shared/models/stock.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/models/user.dart';
import 'package:mwm_app/shared/repositories/document_repositories.dart';
import 'package:mwm_app/shared/repositories/inventory_repository.dart';
import 'package:mwm_app/shared/repositories/providers.dart';
import 'package:mwm_app/shared/repositories/service_layer/service_layer_client.dart' show SapException;
import 'package:mwm_app/shared/repositories/settings_repository.dart';
import 'package:mwm_app/shared/state/session_controller.dart';
import 'package:mwm_app/shared/state/scan_drafts.dart';
import 'package:mwm_app/shared/state/settings_controller.dart';
import 'package:mwm_app/shared/validation/validators.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _itemA = Item(code: 'A', description: 'Item A', group: '', uom: 'Kg', gtin: '', management: ItemManagement.batch);
const _itemB = Item(code: 'B', description: 'Item B', group: '', uom: 'Kg', gtin: '');
const _itemC = Item(code: 'C', description: 'Item C', group: '', uom: 'Kg', gtin: '');
const _itemR = Item(
    code: '02HXX000R2-0518', description: 'Item R2', group: '', uom: 'Kg', gtin: '', management: ItemManagement.batch);
const _items = {'A': _itemA, 'B': _itemB, 'C': _itemC, '02HXX000R2-0518': _itemR};

/// Bins are codes starting with "MGS" or "FGS" (OTHER… is a warehouse no
/// line uses);
/// anything else is the item of that code, "A/X1" being item A of batch X1
/// and "A/X1/#25" the same on a 2D label of 2.5 kg (AI 3101, tenths). "NVE…"
/// is a pallet of 2 of A in batch X1 and 3 of B.
class _Scans implements InventoryRepository {
  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async {
    final parsed = ParsedBarcode(raw: raw, normalized: raw, format: BarcodeFormat.plain, symbology: '');
    if (raw.startsWith('MGS') || raw.startsWith('FGS') || raw.startsWith('OTHER')) {
      return ScanResolution(
        parsed: parsed,
        target: ScanTarget.bin,
        bin: BinLocation(code: raw, warehouseCode: raw.startsWith('OTHER') ? 'OTH' : raw.substring(0, 3), zone: ''),
      );
    }
    if (raw.startsWith('NVE')) {
      const lines = [
        PalletLine(itemCode: 'A', quantity: 2, batch: 'X1'),
        PalletLine(itemCode: 'B', quantity: 3),
      ];
      return ScanResolution(
        parsed: parsed,
        target: ScanTarget.pallet,
        pallet: Pallet(sscc: raw, lines: lines),
        contents: [
          for (final l in lines)
            ScanResolution.palletLine(parsed: parsed, item: _items[l.itemCode], palletLine: l),
        ],
      );
    }
    final [code, ...batch] = raw.split('/');
    return ScanResolution(
      parsed: ParsedBarcode(
        raw: raw,
        normalized: raw,
        format: BarcodeFormat.plain,
        symbology: '',
        elements: [
          for (final b in batch)
            b.startsWith('#') ? Gs1Element('3101', b.substring(1).padLeft(6, '0')) : Gs1Element('10', b),
        ],
      ),
      target: ScanTarget.item,
      item: _items[code],
    );
  }

  @override
  Future<Map<String, Item>> items(Iterable<String> codes) async => _items;

  /// On-hand per "item|bin" (or "item|bin|batch"); a bin not listed holds
  /// plenty, and a batch not listed as much as its bin.
  final stock = <String, double>{};
  int lookups = 0;

  /// What reading stock fails with.
  SapException? stockError;
  void Function(String itemCode)? onLookup;

  /// Batches SAP holds per item; another batch is in no bin.
  final sapBatches = <String, Set<String>>{
    'A': {'X1', 'X2', 'X7'},
    '02HXX000R2-0518': {'6900000004', '6900000005', '6900000008', '6900000010'},
  };

  @override
  Future<List<StockRecord>> itemStockAt(String itemCode, LocationRef location) async {
    lookups++;
    onLookup?.call(itemCode);
    if (stockError case final error?) throw error;
    final inBin = '$itemCode|${location.binCode}';
    return [
      for (final batch in sapBatches[itemCode] ?? const {null})
        StockRecord(
          itemCode: itemCode,
          warehouseCode: location.warehouseCode,
          binCode: location.binCode!,
          quantity: stock['$inBin|$batch'] ?? stock[inBin] ?? 1000,
          batch: batch,
        ),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PickLists implements PickListRepository {
  /// What was sent: only the new picks, SAP's own are added by the save.
  List<PickInput>? saved;
  List<PickLine> lines = const [
    PickLine(lineNum: 0, itemCode: 'A', binCode: 'MGS9099', defaultBin: 'MGS9099', requiredQty: 10),
    PickLine(lineNum: 1, itemCode: 'B', binCode: 'MGS9098', defaultBin: 'MGS9098', requiredQty: 10),
    // No allocation and no warehouse default bin.
    PickLine(lineNum: 2, itemCode: 'C', binCode: '', defaultBin: '', requiredQty: 10),
  ];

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
    return PostingResult(object: SapObject.pickList, docNum: absEntry, postedAt: DateTime(2026), lineCount: 1, quantity: 1);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late ProviderContainer container;
  late _PickLists repo;
  late _Scans inv;

  late SharedPreferences prefs;

  /// The app, started again on the same device when called a second time.
  void start({Session? session}) {
    container = ProviderContainer(overrides: [
      inventoryRepositoryProvider.overrideWithValue(inv),
      pickListRepositoryProvider.overrideWithValue(repo),
      barcodeParserProvider.overrideWithValue(const BarcodeParser()),
      sharedPreferencesProvider.overrideWithValue(prefs),
    ]);
    if (session != null) container.read(sessionProvider.notifier).start(session);
  }

  setUp(() async {
    repo = _PickLists();
    inv = _Scans();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    start();
  });
  tearDown(() => container.dispose());

  Future<PickingController> open() async {
    container.listen(pickingControllerProvider(3), (_, _) {});
    await container.read(pickingControllerProvider(3).future);
    return container.read(pickingControllerProvider(3).notifier);
  }

  PickingState state() => container.read(pickingControllerProvider(3)).requireValue;

  Future<void> scanTimes(PickingController c, String code, int n) async {
    for (var i = 0; i < n; i++) {
      await c.handleScan(code);
    }
  }

  test('a line saved from three bins reopens as 4 + 4 + 2 and is not changed', () async {
    repo.lines = const [
      PickLine(
        lineNum: 0,
        itemCode: 'A',
        binCode: 'MGS341', defaultBin: 'MGS341',
        requiredQty: 10,
        pickedQty: 10,
        batches: ['6900000006'],
        pickedByBin: {'MGS341': 4, 'MGS375': 4, 'MGS400': 2},
        batchesByBin: {
          'MGS341': {'6900000006': 4},
          'MGS375': {'6900000006': 4},
          'MGS400': {'6900000006': 2},
        },
      ),
    ];
    await open();

    expect(state().pickedBins(0), {'MGS341': 4, 'MGS375': 4, 'MGS400': 2});
    expect(state().changed, isFalse);
  });

  test('as in the old app, the bins of an earlier pick are not offered again', () async {
    repo.lines = const [
      PickLine(
        lineNum: 0,
        itemCode: 'A',
        binCode: 'MGS341',
        defaultBin: 'MGS-DEFAULT',
        requiredQty: 10,
        pickedQty: 4,
        pickedByBin: {'MGS341': 4},
        batchesByBin: {
          'MGS341': {'X1': 4},
        },
      ),
    ];
    final c = await open();
    expect(state().chosenBin(0), isNull);

    // Without a bin scan the item comes from the default bin …
    await c.handleScan('A/X1');
    expect(state().scans.single.bin, 'MGS-DEFAULT');
    expect(state().chosenBin(0), isNull);
    // … and moves to the bin scanned next. What was saved stays where it was.
    await c.handleScan('MGS375');
    expect(state().chosenBin(0), 'MGS375');
    await c.save();
    expect(repo.saved!.single.byBin, {'MGS375': 1});
  });

  test('no line is selected when the pick list opens', () async {
    await open();

    expect(state().current, isNull);
    expect(state().binConfirmed, isFalse);
  });

  test('an item scanned without a bin is picked from its planned bin', () async {
    final c = await open();

    expect(await c.handleScan('B'), ScanTone.success);
    expect(state().current, 1);
    expect(state().pickedBins(1), {'MGS9098': 1.0});
  });

  test('a line without a planned bin waits for a bin scan', () async {
    final c = await open();

    expect(await c.handleScan('C'), ScanTone.warning);
    expect(state().current, 2);
    expect(state().notice?.code, NoticeCode.rowLocationMissing);
    expect(state().pickedOf(2), 0);

    await c.handleScan('MGS0101B');
    expect(await c.handleScan('C'), ScanTone.success);
    expect(state().pickedBins(2), {'MGS0101B': 1.0});
  });

  test('a second bin mid-line takes the rest of the line', () async {
    final c = await open();
    await c.handleScan('MGS9099');
    await scanTimes(c, 'A/X1', 5);

    // The locked bin is replaced; the line takes it at its next item scan.
    expect(await c.handleScan('MGS0101B'), ScanTone.success);
    expect(state().sourceBin, 'MGS0101B');

    await scanTimes(c, 'A/X1', 5);
    expect(state().bins[0], 'MGS0101B');
    expect(state().pickedBins(0), {'MGS9099': 5.0, 'MGS0101B': 5.0});
    expect(state().pickedOf(0), 10);
  });

  test('the save sends the quantity of each bin', () async {
    final c = await open();
    await c.handleScan('MGS9099');
    await scanTimes(c, 'A/X1', 4);
    await c.handleScan('MGS0101B');
    await scanTimes(c, 'A/X1', 6);

    await c.save();

    final line0 = repo.saved!.firstWhere((p) => p.lineNum == 0);
    expect(line0.pickedQty, 10);
    expect(line0.byBin, {'MGS9099': 4.0, 'MGS0101B': 6.0});
  });

  test('a bin scan selects no line, even the one planned on it: only an item scan does', () async {
    final c = await open();
    await c.handleScan('MGS9098');

    expect(state().current, isNull);
    expect(state().bins[0], 'MGS9099');

    await c.handleScan('B');
    expect(state().current, 1);
    expect(state().pickedBins(1), {'MGS9098': 1.0});
  });

  test('with a line selected, a bin planned for another line does not switch to it', () async {
    final c = await open();
    c.select(0);
    await c.handleScan('MGS9098');

    expect(state().current, 0);
    expect(state().sourceBin, 'MGS9098');
  });

  test("mid-line, another line's bin becomes the current line's bin", () async {
    final c = await open();
    c.select(0);
    await c.handleScan('MGS9099');
    await scanTimes(c, 'A/X1', 2);
    await c.handleScan('MGS9098');

    expect(state().current, 0);
    expect(state().bins[0], 'MGS9098');
  });

  test('tapping the current line (to edit its quantity) keeps the bin locked', () async {
    final c = await open();
    c.select(0);
    await c.handleScan('MGS9099');

    c.select(0);
    expect(state().binConfirmed, isTrue);

    c.select(1);
    expect(state().binConfirmed, isFalse);
  });

  test('a bin of another warehouse is refused', () async {
    final c = await open();
    await c.handleScan('MGS9099');

    expect(await c.handleScan('OTHER1'), ScanTone.error);
    expect(state().notice?.code, NoticeCode.wrongWarehouse);
    expect(state().bins[0], 'MGS9099');
  });

  group('lines from two warehouses (MGS and FGS), as in the old app', () {
    setUp(() => repo.lines = const [
          PickLine(lineNum: 0, itemCode: 'A', binCode: 'MGS9099', defaultBin: 'MGS9099', requiredQty: 10, warehouseCode: 'MGS'),
          PickLine(lineNum: 1, itemCode: 'C', binCode: 'FGS-90-9-9', defaultBin: 'FGS-90-9-9', requiredQty: 10, warehouseCode: 'FGS'),
        ]);

    test('each line is picked from a bin of its own warehouse', () async {
      final c = await open();
      expect(state().pickList.warehouseLabel, 'MGS, FGS');

      expect(await c.handleScan('FGS-90-9-9'), ScanTone.success);
      expect(state().sourceWarehouse, 'FGS');
      expect(await c.handleScan('C'), ScanTone.success);
      expect(state().pickedBins(1), {'FGS-90-9-9': 1.0});

      // An MGS bin is not "location must be in warehouse MGS/FGS".
      expect(await c.handleScan('MGS9099'), ScanTone.success);
      expect(state().sourceWarehouse, 'MGS');
      expect(await c.handleScan('A/X1'), ScanTone.success);
      expect(state().pickedBins(0), {'MGS9099': 1.0});

      await c.save();
      expect(repo.saved!.firstWhere((p) => p.lineNum == 0).byBin, {'MGS9099': 1.0});
      expect(repo.saved!.firstWhere((p) => p.lineNum == 1).byBin, {'FGS-90-9-9': 1.0});
    });

    test('a locked FGS bin cannot serve the MGS line', () async {
      final c = await open();
      await c.handleScan('FGS-90-9-9');

      expect(await c.handleScan('A/X1'), ScanTone.error);
      expect(state().notice?.code, NoticeCode.wrongWarehouse);
      expect(state().notice?.arg('warehouse'), 'MGS');
      expect(state().pickedOf(0), 0);
    });

    test('mid-line, a bin of the other warehouse is refused for that line', () async {
      final c = await open();
      await c.handleScan('MGS9099');
      await c.handleScan('A/X1');
      // Release the lock, so the next bin is for the selected line.
      await c.handleScan('MGS9099');

      expect(await c.handleScan('FGS-90-9-9'), ScanTone.error);
      expect(state().notice?.code, NoticeCode.wrongWarehouse);
      expect(state().notice?.arg('warehouse'), 'MGS');
      expect(state().bins[0], 'MGS9099');
    });

    test('a warehouse no line uses is still refused', () async {
      final c = await open();
      expect(await c.handleScan('OTHER1'), ScanTone.error);
      expect(state().notice?.arg('warehouse'), 'MGS, FGS');
    });
  });

  group('lock off', () {
    test('items scanned before a bin move to the bin scanned next', () async {
      final c = await open();
      await scanTimes(c, 'A/X1', 3);
      expect(state().pickedBins(0), {'MGS9099': 3.0});

      expect(await c.handleScan('MGS0101B'), ScanTone.success);
      expect(state().pickedBins(0), {'MGS0101B': 3.0});
      expect(state().bins[0], 'MGS0101B');
      expect(state().notice?.code, NoticeCode.rowLocationSet);

      await scanTimes(c, 'A/X1', 2);
      expect(state().pickedBins(0), {'MGS0101B': 5.0});
    });

    test('scanning or choosing a bin never switches the lock on', () async {
      final c = await open();
      await c.handleScan('MGS9099');
      expect(state().locked, isFalse);

      await scanTimes(c, 'A/X1', 2);
      await c.handleScan('MGS0101B');
      expect(state().locked, isFalse);

      await c.changeBin(0, 'MGS0101C');
      expect(state().locked, isFalse);
    });

    test('a line selected and given a quantity takes the bin chosen next', () async {
      final c = await open();
      c.select(1);
      await c.addEntered(1, 4);
      await c.changeBin(1, 'MGS0101B');

      expect(state().pickedBins(1), {'MGS0101B': 4.0});
      expect(state().locked, isFalse);
    });

    test('items picked after a bin scan stay on that bin', () async {
      final c = await open();
      await c.handleScan('MGS9099');
      await scanTimes(c, 'A/X1', 2);
      await c.handleScan('MGS0101B');

      expect(state().pickedBins(0), {'MGS9099': 2.0});
    });

    test('a line completed before its bin is scanned waits for it, then moves on', () async {
      final c = await open();
      await scanTimes(c, 'A/X1', 10);
      expect(state().current, 0);

      await c.handleScan('MGS0101B');
      expect(state().pickedBins(0), {'MGS0101B': 10.0});
      expect(state().current, 1);
    });

    test('a fully picked line drops off the list right away', () async {
      final c = await open();
      expect(state().shownLines.map((l) => l.lineNum), [0, 1, 2]);

      await scanTimes(c, 'A/X1', 9);
      expect(state().shownLines.map((l) => l.lineNum), [0, 1, 2]);

      await c.handleScan('A/X1');
      expect(state().shownLines.map((l) => l.lineNum), [1, 2]);

      await c.addEntered(1, 10);
      expect(state().shownLines.map((l) => l.lineNum), [2]);
    });

    test('items of an earlier line stay on its bin once another item is scanned', () async {
      final c = await open();
      await scanTimes(c, 'A/X1', 2);
      await c.handleScan('B');
      await c.handleScan('MGS0101B');

      expect(state().pickedBins(0), {'MGS9099': 2.0});
      expect(state().pickedBins(1), {'MGS0101B': 1.0});
    });
  });

  test('lock on: a bin scanned mid-line only takes the next picks and keeps the lock', () async {
    final c = await open();
    c.select(0);
    c.toggleBinLock();
    expect(state().locked, isTrue);

    await scanTimes(c, 'A/X1', 2);
    await c.handleScan('MGS0101B');
    await c.handleScan('A/X1');

    expect(state().pickedBins(0), {'MGS9099': 2.0, 'MGS0101B': 1.0});
    expect(state().locked, isTrue);
  });

  group('every scan is its own row (old app)', () {
    List<(String, String?, double)> rows() => [for (final p in state().picksOf(0)) (p.bin, p.batch, p.quantity)];

    test('the same item, batch and bin scanned three times gives three rows', () async {
      final c = await open();
      await c.handleScan('MGS9099');
      await scanTimes(c, 'A/X1', 3);

      expect(rows(), [('MGS9099', 'X1', 1), ('MGS9099', 'X1', 1), ('MGS9099', 'X1', 1)]);
      expect(state().pickedOf(0), 3);
      expect(state().selectedPick, state().picks.last.id);
    });

    test('lowering one row leaves the other bin and batch alone', () async {
      final c = await open();
      await c.handleScan('MGS9099');
      await c.handleScan('A/X1');
      final first = state().picks.last.id;
      await c.setPickQty(first, 5);
      await c.handleScan('MGS0101B');
      await c.handleScan('A/X2');
      final second = state().picks.last.id;
      await c.setPickQty(second, 3);

      await c.setPickQty(second, 1);
      expect(rows(), [('MGS9099', 'X1', 5), ('MGS0101B', 'X2', 1)]);
      await c.setPickQty(first, 2);
      expect(rows(), [('MGS9099', 'X1', 2), ('MGS0101B', 'X2', 1)]);
      expect(state().openOf(0), 7);

      await c.save();
      final saved = repo.saved!.firstWhere((p) => p.lineNum == 0);
      expect(saved.pickedQty, 3);
      expect(saved.byBin, {'MGS9099': 2.0, 'MGS0101B': 1.0});
      expect(saved.batchesByBin, {
        'MGS9099': {'X1': 2.0},
        'MGS0101B': {'X2': 1.0},
      });
    });

    test("lowering a row after the line's bin was changed keeps its bin and batch", () async {
      final c = await open();
      await c.handleScan('MGS9099');
      await c.handleScan('A/X1');
      final id = state().picks.single.id;
      await c.setPickQty(id, 5);
      await c.changeBin(0, 'MGS0202C');

      await c.setPickQty(id, 3);
      expect(rows(), [('MGS9099', 'X1', 3)]);
    });

    test('a saved pick is not listed or changed, and new scans are added to it on save', () async {
      repo.lines = const [
        PickLine(
          lineNum: 0,
          itemCode: 'A',
          binCode: 'MGS1', defaultBin: 'MGS1',
          requiredQty: 20,
          pickedQty: 10,
          pickedByBin: {'MGS1': 4, 'MGS2': 4, 'MGS3': 2},
          batchesByBin: {
            'MGS1': {'X1': 4},
            'MGS2': {'X2': 4},
            'MGS3': {'X7': 2},
          },
        ),
      ];
      final c = await open();
      expect(state().scans, isEmpty);
      expect((state().pickedOf(0), state().openOf(0)), (10, 10));
      expect(state().changed, isFalse);

      // Nothing lowers or removes what SAP holds.
      final saved = [('MGS1', 'X1', 4), ('MGS2', 'X2', 4), ('MGS3', 'X7', 2)];
      await c.setPickQty(state().picks[1].id, 1);
      await c.setPickQty(state().picks[1].id, 0);
      c.removePick(state().picks.first.id);
      c.resetLine(0);
      c.resetAll();
      expect(rows(), saved);
      expect(state().changed, isFalse);

      await c.handleScan('MGS2');
      await scanTimes(c, 'A/X2', 3);
      expect([for (final p in state().scans) (p.bin, p.batch, p.quantity)], List.filled(3, ('MGS2', 'X2', 1)));
      expect(state().changed, isTrue);
      expect(c.maxOf(state().scans.first), 8);

      await c.save();
      expect(repo.saved!.single.pickedQty, 3);
      expect(repo.saved!.single.byBin, {'MGS2': 3});
      expect(repo.saved!.single.batchesByBin, {
        'MGS2': {'X2': 3},
      });
    });

    test('Remove all and Remove selected take away the new scans only', () async {
      repo.lines = const [
        PickLine(
          lineNum: 0,
          itemCode: 'A',
          binCode: 'MGS1', defaultBin: 'MGS1',
          requiredQty: 20,
          pickedQty: 4,
          pickedByBin: {'MGS1': 4},
          batchesByBin: {
            'MGS1': {'X1': 4},
          },
        ),
      ];
      final c = await open();
      await c.handleScan('MGS1');
      await scanTimes(c, 'A/X1', 2);
      c.resetLine(0);
      expect(rows(), [('MGS1', 'X1', 4)]);

      await scanTimes(c, 'A/X1', 2);
      c.resetAll();
      expect(rows(), [('MGS1', 'X1', 4)]);
      expect(state().changed, isFalse);
    });

    test('a saved serial counts and is not picked twice', () async {
      repo.lines = const [
        PickLine(lineNum: 0, itemCode: 'B', binCode: 'MGS1', defaultBin: 'MGS1', requiredQty: 3, pickedQty: 2, serials: ['S1', 'S2']),
      ];
      final c = await open();
      expect([for (final p in state().picks) (p.serial, p.quantity)], [('S1', 1), ('S2', 1)]);
      expect(state().changed, isFalse);

      c.removePick(state().picks.first.id);
      expect(state().serialsOf(0), ['S1', 'S2']);
      expect(state().scans, isEmpty);
    });

    test('a row is raised only up to what the line still needs', () async {
      final c = await open();
      await c.handleScan('MGS9099');
      await scanTimes(c, 'A/X1', 2);
      final id = state().picks.last.id;

      expect(c.maxOf(state().picks.last), 9);
      await c.setPickQty(id, 999);
      expect(rows(), [('MGS9099', 'X1', 1), ('MGS9099', 'X1', 9)]);
    });

    test('a complete line is listed again once a row of it is lowered', () async {
      final c = await open();
      await c.handleScan('MGS9099');
      await scanTimes(c, 'A/X1', 10);
      expect(state().shownLines.map((l) => l.lineNum), isNot(contains(0)));

      await c.setPickQty(state().picks.first.id, 0.5);
      expect(state().shownLines.map((l) => l.lineNum), contains(0));
      expect(state().openOf(0), 0.5);
    });

    test('0 removes the row, and removing one row keeps the rest', () async {
      final c = await open();
      await c.handleScan('MGS9099');
      await scanTimes(c, 'A/X1', 3);

      await c.setPickQty(state().picks.first.id, 0);
      expect(state().picks, hasLength(2));
      c.removePick(state().picks.last.id);
      expect(rows(), [('MGS9099', 'X1', 1)]);
      expect(state().selectedPick, isNull);
    });
  });

  group('stock in the bin is checked at the scan', () {
    test('a bin without stock of the item is refused right away', () async {
      inv.stock['A|MGS0101B'] = 0;
      final c = await open();
      c.select(0);
      await c.handleScan('MGS9099');
      await scanTimes(c, 'A/X1', 2);

      expect(await c.handleScan('MGS0101B'), ScanTone.error);
      expect(state().notice?.code, NoticeCode.notInStock);
      expect(state().notice?.args, {'item': 'A', 'location': 'MGS0101B'});
      expect(state().bins[0], 'MGS9099');
      expect(state().pickedBins(0), {'MGS9099': 2.0});
    });

    test('lock off: items scanned first do not move to a bin without stock', () async {
      inv.stock['A|MGS0101B'] = 0;
      final c = await open();
      await scanTimes(c, 'A/X1', 3);

      expect(await c.handleScan('MGS0101B'), ScanTone.error);
      expect(state().notice?.code, NoticeCode.notInStock);
      expect(state().pickedBins(0), {'MGS9099': 3.0});
      expect(state().unscannedQty, 3);
    });

    test('lock off: items scanned first do not move to a bin holding fewer', () async {
      inv.stock['A|MGS0101B'] = 2;
      final c = await open();
      await scanTimes(c, 'A/X1', 3);

      expect(await c.handleScan('MGS0101B'), ScanTone.error);
      expect(state().notice?.code, NoticeCode.insufficientStock);
      expect(state().pickedBins(0), {'MGS9099': 3.0});
    });

    test('an item scan beyond the stock of the confirmed bin is refused', () async {
      inv.stock['A|MGS0101B'] = 2;
      final c = await open();
      c.select(0);
      await c.handleScan('MGS0101B');
      await scanTimes(c, 'A/X1', 2);

      expect(await c.handleScan('A/X1'), ScanTone.error);
      expect(state().notice?.code, NoticeCode.insufficientStock);
      expect(state().notice?.args['available'], '2');
      expect(state().pickedBins(0), {'MGS0101B': 2.0});
    });

    test("the planned bin's own scan is refused when it holds nothing", () async {
      inv.stock['A|MGS9099'] = 0;
      final c = await open();
      c.select(0);

      expect(await c.handleScan('MGS9099'), ScanTone.error);
      expect(state().binConfirmed, isFalse);
    });

    test('stock of a bin is looked up once while it is enough', () async {
      final c = await open();
      await c.handleScan('MGS9099');
      await scanTimes(c, 'A/X1', 5);

      expect(state().pickedOf(0), 5);
      expect(inv.lookups, 1);
    });
  });

  group('more than the bin holds is refused however it is entered', () {
    /// Nothing beyond the 2 the bin holds was taken, and the picker was told.
    void refused(ScanTone? tone, {String available = '2'}) {
      expect(tone, ScanTone.error);
      expect(state().notice?.code, NoticeCode.insufficientStock);
      expect(state().notice?.args['available'], available);
    }

    test('raising a scanned row', () async {
      inv.stock['A|MGS0101B'] = 2;
      final c = await open();
      await c.handleScan('MGS0101B');
      await c.handleScan('A/X1');

      // + and the keypad stop at what the bin holds, not at the 10 needed.
      expect(c.maxOf(state().picks.single), 2);
      refused(await c.setPickQty(state().picks.single.id, 10));
      expect(state().picks.single.quantity, 1);

      expect(await c.setPickQty(state().picks.single.id, 2), isNull);
      expect(state().picks.single.quantity, 2);
      expect(c.validate().hasErrors, isFalse);
    });

    test('raising one row counts the other rows of the bin', () async {
      inv.stock['A|MGS0101B'] = 5;
      final c = await open();
      await c.handleScan('MGS0101B');
      await scanTimes(c, 'A/X1', 3);

      expect(c.maxOf(state().picks.last), 3);
      refused(await c.setPickQty(state().picks.last.id, 4), available: '5');
      expect(state().pickedOf(0), 3);
      // Lowering is always possible, and gives room to the other rows.
      expect(await c.setPickQty(state().picks.first.id, 0.5), isNull);
      expect(c.maxOf(state().picks.last), 3.5);
    });

    test('a typed quantity', () async {
      inv.stock['B|MGS9098'] = 2;
      final c = await open();
      c.select(1);
      await c.handleScan('MGS9098');

      expect(await c.maxEntry(1), 2);
      refused(await c.addEntered(1, 10));
      expect(state().picks, isEmpty);

      expect(await c.addEntered(1, 2), isNull);
      expect(state().pickedBins(1), {'MGS9098': 2.0});
      // Nothing left to type: said right away, without a keypad.
      expect(await c.maxEntry(1), 0);
      expect(state().notice?.code, NoticeCode.insufficientStock);
    });

    test('items scanned without a bin come from the default bin', () async {
      inv.stock['A|MGS9099'] = 2;
      final c = await open();
      await scanTimes(c, 'A/X1', 2);

      refused(await c.handleScan('A/X1'));
      expect(state().pickedBins(0), {'MGS9099': 2.0});
      // Another bin is scanned for them, and they go on there.
      expect(await c.handleScan('MGS0101B'), ScanTone.success);
      expect(await c.handleScan('A/X1'), ScanTone.success);
      expect(state().pickedBins(0), {'MGS0101B': 3.0});
    });

    test('an empty default bin: the bin is scanned first', () async {
      inv.stock['A|MGS9099'] = 0;
      final c = await open();

      expect(await c.handleScan('A/X1'), ScanTone.error);
      expect(state().notice?.args, {'item': 'A · X1', 'location': 'MGS9099'});
      expect(state().picks, isEmpty);

      expect(await c.handleScan('MGS0101B'), ScanTone.success);
      expect(await c.handleScan('A/X1'), ScanTone.success);
      expect(state().pickedBins(0), {'MGS0101B': 1.0});
    });

    test('a bin chosen in the bin picker', () async {
      inv.stock['A|MGS0101B'] = 2;
      final c = await open();
      await scanTimes(c, 'A/X1', 5);

      refused(await c.changeBin(0, 'MGS0101B'));
      expect(state().bins[0], 'MGS9099');
      expect(state().pickedBins(0), {'MGS9099': 5.0});

      expect(await c.changeBin(0, 'MGS0202C'), ScanTone.success);
      expect(state().pickedBins(0), {'MGS0202C': 5.0});
    });

    test('items kept on the default bin by the lock', () async {
      inv.stock['A|MGS9099'] = 2;
      final c = await open();
      await scanTimes(c, 'A/X1', 5);
      c.toggleBinLock();

      expect(state().pickedBins(0), {'MGS9099': 2.0});
      refused(await c.handleScan('A/X1'));
    });

    test('the lock does not let an item without any bin through', () async {
      final c = await open();
      c.select(2);
      c.toggleBinLock();

      expect(await c.handleScan('C'), ScanTone.warning);
      expect(state().notice?.code, NoticeCode.rowLocationMissing);
      expect(state().picks, isEmpty);
    });

    test('two lines of one item share the stock of the bin', () async {
      repo.lines = const [
        PickLine(lineNum: 0, itemCode: 'B', binCode: 'MGS9098', defaultBin: 'MGS9098', requiredQty: 2),
        PickLine(lineNum: 1, itemCode: 'B', binCode: 'MGS9098', defaultBin: 'MGS9098', requiredQty: 5),
      ];
      inv.stock['B|MGS9098'] = 3;
      final c = await open();
      await c.addEntered(0, 2);

      expect(await c.maxEntry(1), 1);
      refused(await c.addEntered(1, 2), available: '3');
    });

    test('stock put in the bin meanwhile is seen at the next try', () async {
      inv.stock['A|MGS0101B'] = 1;
      final c = await open();
      await c.handleScan('MGS0101B');
      await c.handleScan('A/X1');
      refused(await c.handleScan('A/X1'), available: '1');

      inv.stock['A|MGS0101B'] = 4;
      expect(await c.handleScan('A/X1'), ScanTone.success);
      expect(c.maxOf(state().picks.last), 3);
    });

    test('decimals: exactly what the bin holds may be picked', () async {
      inv.stock['B|MGS9098'] = 0.3;
      final c = await open();
      await c.addEntered(1, 0.1);
      await c.addEntered(1, 0.1);

      expect(c.maxOf(state().picks.last), 0.2);
      expect(await c.setPickQty(state().picks.last.id, 0.2), isNull);
      expect(c.validate().hasErrors, isFalse);
    });
  });

  group('available stock is shown', () {
    test('on a scanned row: what its bin holds of its batch, not less what is picked', () async {
      inv.stock['A|MGS0101B|X1'] = 57;
      inv.stock['A|MGS0101B|X2'] = 8;
      final c = await open();
      await c.handleScan('MGS0101B');
      await scanTimes(c, 'A/X1', 2);
      await c.handleScan('A/X2');

      expect([for (final p in state().scans) c.stockOfPick(p)], [57, 57, 8]);
    });

    test('on a scanned row: follows the row to the bin scanned for it', () async {
      inv.stock['A|MGS9099|X1'] = 5;
      inv.stock['A|MGS0101B|X1'] = 57;
      final c = await open();
      await c.handleScan('A/X1');
      expect(c.stockOfPick(state().scans.single), 5);

      await c.handleScan('MGS0101B');
      expect(c.stockOfPick(state().scans.single), 57);
    });

    test('on a pick line: what its bin holds of the item, once it has one', () async {
      inv.stock['B|MGS9098'] = 7;
      final c = await open();
      c.select(1);
      expect(c.stockOfLine(1), isNull);

      await c.handleScan('MGS9098');
      expect(c.stockOfLine(1), (onHand: 7.0, enough: false));

      // 3 of the 10 picked: the 4 left there do not cover the 7 still open.
      await c.addEntered(1, 3);
      expect(c.stockOfLine(1), (onHand: 7.0, enough: false));
      await c.changeBin(1, 'MGS0101B');
      expect(c.stockOfLine(1), (onHand: 1000.0, enough: true));
    });

    test('on a pick line: after an item scan from a locked bin, over all batches', () async {
      inv.stock['A|MGS0202C|X1'] = 57;
      inv.stock['A|MGS0202C|X2'] = 8;
      inv.stock['A|MGS0202C|X7'] = 0;
      final c = await open();
      await c.handleScan('MGS0202C');
      await c.handleScan('A/X1');

      expect(c.stockOfLine(0), (onHand: 65.0, enough: true));
      expect(inv.lookups, 1);
    });

    test('nothing for a row without a bin', () async {
      final c = await open();
      await c.addEntered(2, 1);

      expect(c.stockOfPick(state().scans.single), isNull);
      expect(c.stockOfLine(2), isNull);
    });
  });

  group('a typed quantity with a bin locked', () {
    test('comes from the locked bin, as a scan does', () async {
      final c = await open();
      await c.handleScan('MGS0202C');
      c.select(1);
      await c.addEntered(1, 4);

      expect(state().pickedBins(1), {'MGS0202C': 4.0});
      expect(state().unscannedQty, 0);
    });

    test('is checked against the locked bin', () async {
      inv.stock['B|MGS0202C'] = 3;
      final c = await open();
      await c.handleScan('MGS0202C');

      expect(await c.maxEntry(1), 3);
      // Asking changes nothing: the line keeps its own bin until it is picked.
      expect(state().bins[1], 'MGS9098');
      expect(await c.addEntered(1, 4), ScanTone.error);
      expect(state().picks, isEmpty);
    });
  });

  group('review', () {
    test('a picked quantity without a bin is an error', () async {
      final c = await open();
      await c.addEntered(2, 4);

      expect([for (final i in c.validate()) if (i.isError) i.code], [IssueCode.missingBin]);
    });

    test('more than the bin holds is an error', () {
      final issues = DocumentValidators.picking(
        PickList(
          absEntry: 3,
          salesOrderNum: 3,
          customer: const BusinessPartner(cardCode: 'C1', name: 'Customer', city: ''),
          shipTo: '',
          pickDate: DateTime(2026),
          warehouseCode: 'MGS',
          lines: repo.lines,
        ),
        {0: 5},
        {},
        _items,
        {'A · X1': 2},
        hasBin: true,
        scanned: {0},
      );

      final error = issues.singleWhere((i) => i.isError);
      expect(error.code, IssueCode.insufficientStock);
      expect(error.args, {'item': 'A · X1', 'available': '2'});
    });

    test('a line SAP holds too much of is a warning and does not block the others', () async {
      repo.lines = [
        const PickLine(
          lineNum: 0,
          itemCode: 'A',
          binCode: 'MGS9099',
          defaultBin: 'MGS9099',
          requiredQty: 4,
          pickedQty: 10,
          pickedByBin: {'MGS9099': 10},
          batchesByBin: {
            'MGS9099': {'X1': 10},
          },
        ),
        ...repo.lines.skip(1),
      ];
      final c = await open();
      await c.addEntered(1, 10);
      expect(await c.handleScan('A/X1'), ScanTone.warning);
      expect(state().notice!.code, NoticeCode.lineComplete);
      final over = c.validate().singleWhere((i) => i.code == IssueCode.overPicked);
      expect(over.isError, isFalse);
      expect(over.args, {'item': 'A', 'picked': '10', 'required': '4'});
      expect(c.validate().hasErrors, isFalse);
      await c.save();
      expect([for (final p in repo.saved!) p.lineNum], [1]);
    });
  });

  group('batches', () {
    test('any batch may be picked on a line that already holds another', () async {
      repo.lines = const [
        PickLine(
          lineNum: 0,
          itemCode: 'A',
          binCode: 'MGS9099', defaultBin: 'MGS9099',
          requiredQty: 10,
          pickedQty: 2,
          batches: ['6900000006'],
          pickedByBin: {'MGS9099': 2},
          batchesByBin: {
            'MGS9099': {'6900000006': 2},
          },
        ),
      ];
      final c = await open();
      await c.handleScan('MGS9099');

      expect(await c.handleScan('A/X1'), ScanTone.success);
      expect(await c.handleScan('A/X1'), ScanTone.success);
      expect(state().pickedBatches(0), {
        'MGS9099': {'6900000006': 2, 'X1': 2},
      });
      expect(state().changed, isTrue);

      await c.save();
      expect(repo.saved!.single.batchesByBin, {
        'MGS9099': {'X1': 2},
      });
    });

    test('pick list 8: batch 6900000008 is added in MGS10802B next to the saved 6900000010', () async {
      repo.lines = const [
        PickLine(
          lineNum: 1,
          itemCode: '02HXX000R2-0518',
          binCode: 'MGS10802B', defaultBin: 'MGS10802B',
          requiredQty: 10,
          pickedQty: 3,
          batches: ['6900000010'],
          pickedByBin: {'MGS10802B': 3},
          batchesByBin: {
            'MGS10802B': {'6900000010': 3},
          },
        ),
      ];
      inv.stock['02HXX000R2-0518|MGS10802B|6900000008'] = 5;
      final c = await open();
      await c.handleScan('MGS10802B');

      expect(await c.handleScan('02HXX000R2-0518/6900000008'), ScanTone.success);
      expect(await c.handleScan('02HXX000R2-0518/6900000008'), ScanTone.success);
      expect(state().pickedOf(1), 5);
      expect(state().pickedBatches(1), {
        'MGS10802B': {'6900000010': 3, '6900000008': 2},
      });

      await c.save();
      expect(repo.saved!.single.pickedQty, 2);
      expect(repo.saved!.single.byBin, {'MGS10802B': 2});
      expect(repo.saved!.single.batchesByBin, {
        'MGS10802B': {'6900000008': 2},
      });
    });

    test('the scanned batch must be in the bin, not just the item', () async {
      inv.stock['A|MGS9099'] = 52;
      inv.stock['A|MGS9099|X7'] = 0;
      inv.stock['A|MGS9099|X1'] = 2;
      final c = await open();
      await c.handleScan('MGS9099');

      expect(await c.handleScan('A/X7'), ScanTone.error);
      expect(state().notice?.code, NoticeCode.notInStock);
      expect(state().notice?.args, {'item': 'A · X7', 'location': 'MGS9099'});

      // Each batch up to what the bin holds of it, whatever else is there.
      await scanTimes(c, 'A/X1', 2);
      expect(await c.handleScan('A/X1'), ScanTone.error);
      expect(state().notice?.code, NoticeCode.insufficientStock);
      expect(state().notice?.args, {'item': 'A · X1', 'available': '2'});
      expect(await c.handleScan('A/X2'), ScanTone.success);
      expect(state().pickedBatches(0), {
        'MGS9099': {'X1': 2, 'X2': 1},
      });
    });

    test('what SAP already holds of the batch counts too', () async {
      repo.lines = const [
        PickLine(
          lineNum: 0,
          itemCode: 'A',
          binCode: 'MGS9099', defaultBin: 'MGS9099',
          requiredQty: 10,
          pickedQty: 2,
          batches: ['X1'],
          pickedByBin: {'MGS9099': 2},
          batchesByBin: {
            'MGS9099': {'X1': 2},
          },
        ),
      ];
      inv.stock['A|MGS9099|X1'] = 3;
      final c = await open();

      expect(await c.handleScan('A/X1'), ScanTone.success);
      expect(await c.handleScan('A/X1'), ScanTone.error);
      expect(state().notice?.code, NoticeCode.insufficientStock);
    });

    test('lock off: batches do not move to a bin without one of them', () async {
      inv.stock['A|MGS0101B|X2'] = 0;
      final c = await open();
      await c.handleScan('A/X1');
      await c.handleScan('A/X2');

      expect(await c.handleScan('MGS0101B'), ScanTone.error);
      expect(state().notice?.args, {'item': 'A · X2', 'location': 'MGS0101B'});
      expect(state().pickedBins(0), {'MGS9099': 2.0});
    });

    test('mid-line, another bin takes the next batch', () async {
      final c = await open();
      await c.handleScan('MGS9099');
      await c.handleScan('A/X1');
      await c.handleScan('MGS0202C');
      await c.handleScan('A/X7');

      expect(state().pickedBatches(0), {
        'MGS9099': {'X1': 1},
        'MGS0202C': {'X7': 1},
      });
      expect(state().pickedBins(0), {'MGS9099': 1, 'MGS0202C': 1});
    });

    test('lock off: batches scanned before a bin move with their items', () async {
      final c = await open();
      await c.handleScan('A/X1');
      await c.handleScan('A/X2');
      await c.handleScan('MGS0101B');

      expect(state().pickedBatches(0), {
        'MGS0101B': {'X1': 1, 'X2': 1},
      });
    });

    test('removing a line clears its batches', () async {
      final c = await open();
      await c.handleScan('A/X1');
      c.resetLine(0);

      expect(state().pickedBatches(0), isEmpty);
    });
  });

  group('bin scanned with no line selected (old app lock-on)', () {
    test('any bin of the warehouse is locked, not refused', () async {
      final c = await open();

      expect(await c.handleScan('MGS0202C'), ScanTone.success);
      expect(state().notice?.code, NoticeCode.sourceSet);
      expect(state().sourceBin, 'MGS0202C');
      expect(state().current, isNull);
    });

    test('every item scanned next is picked from the locked bin, whatever its line', () async {
      final c = await open();
      await c.handleScan('MGS0202C');

      expect(await c.handleScan('A/X1'), ScanTone.success);
      expect(await c.handleScan('B'), ScanTone.success);
      expect(state().pickedBins(0), {'MGS0202C': 1.0});
      expect(state().pickedBins(1), {'MGS0202C': 1.0});
      // Picked from a scanned bin: nothing waits for another bin scan.
      expect(state().unscannedQty, 0);
    });

    test('a line without a planned bin takes the locked bin', () async {
      final c = await open();
      await c.handleScan('MGS0202C');

      expect(await c.handleScan('C'), ScanTone.success);
      expect(state().pickedBins(2), {'MGS0202C': 1.0});
    });

    test('the item must be in stock in the locked bin', () async {
      inv.stock['A|MGS0202C'] = 0;
      final c = await open();
      await c.handleScan('MGS0202C');

      expect(await c.handleScan('A/X1'), ScanTone.error);
      expect(state().notice?.code, NoticeCode.notInStock);
      expect(state().pickedOf(0), 0);
    });

    test('scanning the locked bin again releases it', () async {
      final c = await open();
      await c.handleScan('MGS0202C');
      await c.handleScan('A/X1');

      expect(await c.handleScan('MGS0202C'), ScanTone.info);
      expect(state().notice?.code, NoticeCode.locationUnlocked);
      expect(state().sourceBin, isNull);
      // Back to the planned bin for a line not picked from the locked one.
      await c.handleScan('B');
      expect(state().pickedBins(1), {'MGS9098': 1.0});
    });

    test('another bin takes the place of the locked one', () async {
      final c = await open();
      await c.handleScan('MGS0202C');
      await c.handleScan('A/X1');
      await c.handleScan('MGS0303D');

      expect(state().sourceBin, 'MGS0303D');
      await c.handleScan('A/X1');
      expect(state().pickedBins(0), {'MGS0202C': 1.0, 'MGS0303D': 1.0});
    });

    test("another bin is not checked against the selected line's item, only the next item scanned", () async {
      // MGS0303D holds B but none of A, the line selected after the first pick.
      inv.stock['A|MGS0303D'] = 0;
      final c = await open();
      await c.handleScan('MGS0202C');
      await c.handleScan('A/X1');
      expect(state().current, 0);

      expect(await c.handleScan('MGS0303D'), ScanTone.success);
      expect(state().notice?.code, NoticeCode.sourceSet);
      expect(state().sourceBin, 'MGS0303D');
      expect(state().bins[0], 'MGS0202C');

      expect(await c.handleScan('B'), ScanTone.success);
      expect(state().pickedBins(1), {'MGS0303D': 1.0});

      // A itself is still refused there, at its scan.
      expect(await c.handleScan('A/X1'), ScanTone.error);
      expect(state().notice?.code, NoticeCode.notInStock);
      expect(state().pickedBins(0), {'MGS0202C': 1.0});
    });

    test('the header lock releases a locked bin', () async {
      final c = await open();
      await c.handleScan('MGS0202C');
      c.toggleBinLock();

      expect(state().sourceBin, isNull);
      expect(state().locked, isFalse);
    });
  });

  group('a scanned batch SAP does not hold', () {
    test('is refused at the scan with the not-in-stock message', () async {
      final c = await open();
      await c.handleScan('MGS9099');

      expect(await c.handleScan('A/X9'), ScanTone.error);
      expect(state().notice?.code, NoticeCode.notInStock);
      expect(state().notice?.args, {'item': 'A · X9', 'location': 'MGS9099'});
      expect(state().pickedOf(0), 0);
    });

    test('a batch the bin holds is picked', () async {
      final c = await open();
      await c.handleScan('MGS0202C');

      expect(await c.handleScan('A/X7'), ScanTone.success);
      expect(state().pickedBatches(0), {
        'MGS0202C': {'X7': 1},
      });
    });

    test('is looked up again, so a batch received meanwhile is accepted', () async {
      final c = await open();
      await c.handleScan('MGS9099');
      expect(await c.handleScan('A/X9'), ScanTone.error);

      inv.sapBatches['A']!.add('X9');
      expect(await c.handleScan('A/X9'), ScanTone.success);
    });

    test('a bin is looked up once, whatever the batch', () async {
      final c = await open();
      await c.handleScan('MGS9099');
      await scanTimes(c, 'A/X1', 3);
      await c.handleScan('A/X2');

      expect(inv.lookups, 1);
    });

    test('a label with an empty batch is refused: a batch is required', () async {
      final c = await open();
      await c.handleScan('MGS9099');

      expect(await c.handleScan('A/'), ScanTone.error);
      expect(state().notice?.code, NoticeCode.batchRequired);
      expect(state().pickedOf(0), 0);
      expect(inv.lookups, 0);
    });

    test('a batch-managed item scanned without a batch is refused', () async {
      final c = await open();
      await c.handleScan('MGS9099');

      expect(await c.handleScan('A'), ScanTone.error);
      expect(state().notice?.code, NoticeCode.batchRequired);
      expect(state().pickedOf(0), 0);
    });

    test('an item that is not batch-managed needs no batch', () async {
      final c = await open();

      expect(await c.handleScan('B'), ScanTone.success);
      expect(state().pickedOf(1), 1);
    });

    test('a 2.5 kg tin label picks 2.5 and the keypad steps by 2.5', () async {
      final c = await open();
      await c.handleScan('MGS9099');

      expect(await c.handleScan('A/X1/#25'), ScanTone.success);
      expect(state().pickedOf(0), 2.5);
      expect(state().stepOf(0), 2.5);
      // A line nothing was scanned on keeps the step of 1.
      expect(state().stepOf(1), 1);
    });

    test('a batch-managed line is scanned, not typed; other lines take a typed row', () async {
      final c = await open();
      await c.handleScan('MGS9099');

      expect(c.needsScan(0), isTrue);
      await c.addEntered(0, 5);
      expect(state().picks, isEmpty);
      c.sayScanRequired(0);
      expect(state().notice!.code, NoticeCode.batchRequired);

      expect(c.needsScan(1), isFalse);
      await c.addEntered(1, 4);
      await c.addEntered(1, 999);
      expect([for (final p in state().picksOf(1)) p.quantity], [4, 6]);
    });

    test('lock off, no bin scanned: a raised row waits for the bin with its batch', () async {
      final c = await open();
      await c.handleScan('A/X1');
      await c.setPickQty(state().picks.single.id, 4);
      await c.handleScan('MGS0101B');

      expect(state().pickedBins(0), {'MGS0101B': 4.0});
      expect(state().pickedBatches(0), {
        'MGS0101B': {'X1': 4},
      });
    });
  });

  group('correcting a scanned row (client: "Editing option of wrongly picked lines")', () {
    List<(String, String, double)> rows() =>
        [for (final p in state().scans) (state().line(p.lineNum).itemCode, p.bin, p.quantity)];
    int idOf(String item) => state().scans.firstWhere((p) => state().line(p.lineNum).itemCode == item).id;

    /// 10 of A without a bin: the line is full, on its default bin MGS9099.
    Future<PickingController> fullOnDefaultBin() async {
      final c = await open();
      await c.handleScan('A/X1');
      await c.setPickQty(state().scans.last.id, 10);
      return c;
    }

    test('everything picked: the bin scanned after a tap is the row\'s, and is saved', () async {
      repo.lines = [repo.lines.first];
      final c = await open();
      await c.handleScan('MGS9099');
      await scanTimes(c, 'A/X1', 10);
      expect(state().current, isNull);

      c.awaitRowBin(state().scans.first.id);
      expect(state().notice!.code, NoticeCode.scanRowBin);
      expect(state().notice!.args, {'item': 'A', 'location': 'MGS9099'});
      expect(await c.handleScan('MGS0101B'), ScanTone.success);
      expect(state().notice!.code, NoticeCode.rowLocationSet);
      expect(state().pickedBins(0), {'MGS0101B': 1, 'MGS9099': 9});
      // The locked bin stays, and the next bin is for the next item again.
      expect(state().sourceBin, 'MGS9099');
      await c.handleScan('MGS0202C');
      expect(state().sourceBin, 'MGS0202C');
      expect(state().pickedBins(0), {'MGS0101B': 1, 'MGS9099': 9});

      await c.save();
      expect(repo.saved!.single.byBin, {'MGS0101B': 1, 'MGS9099': 9});
    });

    test('another item waiting for its bin does not get the bin', () async {
      final c = await fullOnDefaultBin();
      await c.handleScan('B');
      c.awaitRowBin(idOf('A'));
      expect(await c.handleScan('MGS0101B'), ScanTone.success);
      expect(rows(), [('A', 'MGS0101B', 10), ('B', 'MGS9098', 1)]);
      // B still waits: the bin scanned next is its own.
      expect(await c.handleScan('MGS0202C'), ScanTone.success);
      expect(rows(), [('A', 'MGS0101B', 10), ('B', 'MGS0202C', 1)]);
    });

    test('a bin that lacks the item, or of another warehouse, is refused; the next one still counts', () async {
      inv.stock['A|MGS0101B'] = 9;
      inv.stock['A|MGS0202C|X1'] = 0;
      final c = await fullOnDefaultBin();
      await c.handleScan('B');
      c.awaitRowBin(idOf('A'));
      expect(await c.handleScan('MGS0101B'), ScanTone.error);
      expect(state().notice!.code, NoticeCode.insufficientStock);
      expect(await c.handleScan('MGS0202C'), ScanTone.error);
      expect(state().notice!.code, NoticeCode.notInStock);
      expect(await c.handleScan('OTHER1'), ScanTone.error);
      expect(state().notice!.code, NoticeCode.wrongWarehouse);
      expect(rows(), [('A', 'MGS9099', 10), ('B', 'MGS9098', 1)]);

      expect(await c.handleScan('MGS0303D'), ScanTone.success);
      expect(rows(), [('A', 'MGS0303D', 10), ('B', 'MGS9098', 1)]);
    });

    test('an item scan, a quantity or a tapped line ends it: the bin is for the next item', () async {
      for (final end in <Future<void> Function(PickingController)>[
        (c) async => c.handleScan('B'),
        (c) async => c.setPickQty(idOf('A'), 9),
        (c) async => c.select(1),
      ]) {
        // Afresh, not resumed.
        await prefs.clear();
        container
          ..invalidate(pickDraftsProvider)
          ..invalidate(pickingControllerProvider(3));
        final c = await fullOnDefaultBin();
        await c.handleScan('B');
        c.awaitRowBin(idOf('A'));
        await end(c);
        await c.handleScan('MGS0101B');
        expect(state().picksOf(0).single.bin, 'MGS9099');
      }
    });

    test('the locked bin scanned for a tapped row moves it and stays locked', () async {
      final c = await fullOnDefaultBin();
      await c.handleScan('B');
      c.select(0);
      await c.handleScan('MGS0101B');
      expect(state().sourceBin, 'MGS0101B');
      c.awaitRowBin(idOf('A'));
      expect(await c.handleScan('MGS0101B'), ScanTone.success);
      expect(rows().first, ('A', 'MGS0101B', 10));
      expect(state().sourceBin, 'MGS0101B');
    });

    test('one of several rows waiting: only that one moves; a single one takes the line along', () async {
      final c = await open();
      await scanTimes(c, 'A/X1', 2);
      c.awaitRowBin(state().scans.first.id);
      await c.handleScan('MGS0101B');
      expect(rows(), [('A', 'MGS0101B', 1), ('A', 'MGS9099', 1)]);
      c.awaitRowBin(state().scans.last.id);
      await c.handleScan('MGS0202C');
      expect(rows(), [('A', 'MGS0101B', 1), ('A', 'MGS0202C', 1)]);
      await c.handleScan('A/X1');
      expect(rows().last, ('A', 'MGS0202C', 1));
    });

    test('the bin chosen from the list is checked the same way', () async {
      inv.stock['A|MGS0101B'] = 9;
      final c = await fullOnDefaultBin();
      await c.handleScan('B');
      expect(await c.changeRowBin(idOf('A'), 'MGS0101B'), ScanTone.error);
      expect(await c.changeRowBin(idOf('A'), 'MGS0202C'), ScanTone.success);
      expect(rows(), [('A', 'MGS0202C', 10), ('B', 'MGS9098', 1)]);
    });

    test('a removed row is picked again from the bin scanned next, not another waiting item', () async {
      final c = await fullOnDefaultBin();
      await c.handleScan('B');
      c.removePick(idOf('A'));
      expect(state().openOf(0), 10);
      expect(await c.handleScan('MGS0101B'), ScanTone.success);
      expect(state().notice!.code, NoticeCode.sourceSet);
      // A bin scanned by mistake can be scanned over.
      expect(await c.handleScan('MGS0202C'), ScanTone.success);
      expect(await c.handleScan('A/X1'), ScanTone.success);
      await c.setPickQty(state().scans.last.id, 10);
      expect(rows(), [('B', 'MGS9098', 1), ('A', 'MGS0202C', 10)]);

      await c.save();
      expect({for (final p in repo.saved!) p.lineNum: p.byBin}, {
        0: {'MGS0202C': 10},
        1: {'MGS9098': 1},
      });
    });

    test('after removing a row the bin already locked stays locked when scanned', () async {
      final c = await fullOnDefaultBin();
      await c.handleScan('B');
      c.select(1);
      c.select(2);
      await c.handleScan('MGS0101B');
      expect(state().sourceBin, 'MGS0101B');
      c.removePick(idOf('A'));
      await c.handleScan('MGS0101B');
      expect(state().sourceBin, 'MGS0101B');
      await c.handleScan('A/X1');
      expect(rows().last, ('A', 'MGS0101B', 1));
      // Scanned again after that, it is released as before.
      await c.handleScan('MGS0101B');
      expect(state().sourceBin, isNull);
    });

    test('one of several waiting rows removed: the bin is for the others', () async {
      final c = await open();
      await scanTimes(c, 'A/X1', 3);
      c.removePick(state().scans.last.id);
      await c.handleScan('MGS0101B');
      expect(rows(), [('A', 'MGS0101B', 1), ('A', 'MGS0101B', 1)]);
    });

    test('what SAP already holds is not corrected here', () async {
      repo.lines = const [
        PickLine(
          lineNum: 0,
          itemCode: 'A',
          binCode: 'MGS9099',
          defaultBin: 'MGS9099',
          requiredQty: 10,
          pickedQty: 4,
          pickedByBin: {'MGS9099': 4},
          batchesByBin: {
            'MGS9099': {'X1': 4},
          },
        ),
      ];
      final c = await open();
      final saved = state().picks.single.id;
      c.awaitRowBin(saved);
      expect(state().binFor, isNull);
      expect(await c.changeRowBin(saved, 'MGS0101B'), isNull);
      expect(state().pickedBins(0), {'MGS9099': 4});
    });
  });

  group('pause and resume', () {
    Map<int, PickDraft> drafts() => container.read(pickDraftsProvider);
    List<(String, String, double, String?)> scans() =>
        [for (final p in state().scans) (state().line(p.lineNum).itemCode, p.bin, p.quantity, p.batch)];

    /// The app is closed and the list opened again.
    Future<PickingController> restart() async {
      container.dispose();
      start();
      return open();
    }

    /// Three scans: 2.5 of A, 1 of A from another bin, 4 of B.
    Future<PickingController> pickThree() async {
      final c = await open();
      await c.handleScan('MGS0101B');
      await c.handleScan('A/X1/#25');
      await c.handleScan('MGS0202B');
      await c.handleScan('A/X2');
      await c.addEntered(1, 4);
      return c;
    }

    const three = [('A', 'MGS0101B', 2.5, 'X1'), ('A', 'MGS0202B', 1.0, 'X2'), ('B', 'MGS0202B', 4.0, null)];

    test('Back and opening the list again brings back every scan', () async {
      final sub = container.listen(pickingControllerProvider(3), (_, _) {});
      final c = await container.read(pickingControllerProvider(3).future).then(
          (_) => container.read(pickingControllerProvider(3).notifier));
      await c.handleScan('MGS0101B');
      await c.handleScan('A/X1/#25');
      sub.close();
      await pumpEventQueue();
      expect(container.exists(pickingControllerProvider(3)), isFalse);

      await open();
      expect(scans(), [('A', 'MGS0101B', 2.5, 'X1')]);
    });

    test('closing the app and opening the list again brings back every scan', () async {
      await pickThree();
      final c = await restart();
      expect(scans(), three);
      expect(state().notice!.code, NoticeCode.scansRestored);
      expect(state().notice!.arg('count'), '3');
      expect(state().picks.map((p) => p.id).toSet(), hasLength(state().picks.length));
      expect(state().openOf(0), 6.5);

      // They are changed, corrected, removed and saved as before.
      final [a, b, d] = state().scans;
      expect(a.step, 2.5);
      expect(await c.setPickQty(a.id, 5), isNull);
      expect(await c.changeRowBin(b.id, 'MGS0303B'), ScanTone.success);
      c.removePick(d.id);
      await c.save();
      expect(repo.saved!.single.byBin, {'MGS0101B': 5, 'MGS0303B': 1});
      expect(repo.saved!.single.batchesByBin, {
        'MGS0101B': {'X1': 5},
        'MGS0303B': {'X2': 1},
      });
    });

    test('changes made after resuming are kept too', () async {
      await pickThree();
      var c = await restart();
      await c.setPickQty(state().scans.first.id, 5);
      c.removePick(state().scans.last.id);
      c = await restart();
      expect(scans(), [('A', 'MGS0101B', 5, 'X1'), ('A', 'MGS0202B', 1, 'X2')]);
    });

    test('a list only opened and left is not paused', () async {
      final c = await open();
      await c.handleScan('MGS0101B');
      c.select(1);
      expect(drafts(), isEmpty);
      expect(prefs.getKeys(), isEmpty);
    });

    test('nothing is kept once it is saved, or removed', () async {
      var c = await pickThree();
      expect(drafts()[3]!.scans, hasLength(3));
      await c.save();
      expect(drafts(), isEmpty);
      expect(prefs.getKeys(), isEmpty);

      c = await restart();
      expect(state().scans, isEmpty);
      await c.handleScan('B');
      expect(drafts()[3]!.scans, hasLength(1));
      c.removePick(state().scans.single.id);
      expect(prefs.getKeys(), isEmpty);

      await c.handleScan('B');
      c.resetAll();
      expect(prefs.getKeys(), isEmpty);
    });

    test('a scan still waiting for its bin takes the bin scanned after resuming', () async {
      var c = await open();
      await c.handleScan('A/X1');
      c = await restart();
      expect(state().current, 0);
      expect(state().scans.single.waiting, isTrue);
      await c.handleScan('MGS0101B');
      expect(scans(), [('A', 'MGS0101B', 1, 'X1')]);
      expect(state().sourceBin, isNull);
    });

    test('also when it waits in another bin than the default one', () async {
      var c = await open();
      await c.handleScan('MGS0101B');
      await c.handleScan('A/X1');
      await c.handleScan('MGS0101B');
      await c.handleScan('A/X1');
      expect(state().scans.last.waiting, isTrue);
      c = await restart();
      await c.handleScan('MGS9099');
      expect(scans(), [('A', 'MGS0101B', 1, 'X1'), ('A', 'MGS9099', 1, 'X1')]);
    });

    test('a quantity typed before any bin is still only missing its bin', () async {
      var c = await open();
      expect(await c.addEntered(2, 4), isNull);
      expect(scans(), [('C', '', 4, null)]);
      inv.stock['C|'] = 0;
      c = await restart();
      expect(c.problemsOf(state().scans.single), isEmpty);
      expect(c.validate().where((i) => i.isError).single.code, IssueCode.missingBin);
      expect(await c.changeRowBin(state().scans.single.id, 'MGS0101B'), ScanTone.success);
      expect(c.validate().hasErrors, isFalse);
    });

    test('a pallet taken in before the break is not taken in again', () async {
      var c = await open();
      await c.handleScan('MGS0101B');
      expect(await c.handleScan('NVE1'), ScanTone.success);
      c = await restart();
      expect(scans(), [('A', 'MGS0101B', 2, 'X1'), ('B', 'MGS0101B', 3, null)]);
      expect(await c.handleScan('NVE1'), ScanTone.warning);
      expect(state().notice!.code, NoticeCode.duplicateBarcode);
      expect(state().scans, hasLength(2));
    });

    test('a pallet refused half way leaves nothing behind', () async {
      final c = await open();
      await c.handleScan('MGS0101B');
      inv.stock['B|MGS0101B'] = 1;
      // Nor does an app closed half way: the pallet is scanned again then.
      final halfWay = <int>[];
      inv.onLookup = (item) {
        if (item == 'B') halfWay.addAll([state().scans.length, prefs.getKeys().length]);
      };
      expect(await c.handleScan('NVE1'), ScanTone.error);
      expect(halfWay, [1, 0]);
      expect(prefs.getKeys(), isEmpty);
    });

    test('more than the line needs by now is marked, and blocks saving until lowered', () async {
      await pickThree();
      repo.lines = [
        const PickLine(
          lineNum: 0,
          itemCode: 'A',
          binCode: 'MGS9099',
          defaultBin: 'MGS9099',
          requiredQty: 10,
          pickedQty: 8,
          pickedByBin: {'MGS9099': 8},
          batchesByBin: {
            'MGS9099': {'X1': 8},
          },
        ),
        ...repo.lines.skip(1),
      ];
      final c = await restart();
      expect(scans(), three);
      expect([for (final p in state().scans) c.problemsOf(p)], [
        [ScanProblem.overLine],
        [ScanProblem.overLine],
        isEmpty,
      ]);
      expect(state().overOf(0), 1.5);
      expect(state().notice!.code, NoticeCode.scansMisfit);
      expect(state().notice!.arg('misfits'), '2');
      expect(c.validate().where((i) => i.isError).single.code, IssueCode.exceedsOpen);

      await c.setPickQty(state().scans.first.id, 1);
      expect(state().scans.expand(c.problemsOf), isEmpty);
      expect(c.validate().hasErrors, isFalse);
    });

    test('stock moved meanwhile is marked, and blocks saving until the bin is corrected', () async {
      await pickThree();
      inv.stock.addAll({'A|MGS0101B|X1': 2, 'B|MGS0202B': 0});
      final c = await restart();
      expect(scans(), three);
      expect([for (final p in state().scans) c.problemsOf(p)], [
        [ScanProblem.binShort],
        isEmpty,
        [ScanProblem.notInBin],
      ]);
      expect([
        for (final i in c.validate())
          if (i.isError) (i.code, i.args['item'], i.args['available']),
      ], [
        (IssueCode.insufficientStock, 'A · X1', '2'),
        (IssueCode.insufficientStock, 'B', '0'),
      ]);

      expect(await c.changeRowBin(state().scans.first.id, 'MGS0303B'), ScanTone.success);
      expect(await c.changeRowBin(state().scans.last.id, 'MGS0303B'), ScanTone.success);
      expect(c.validate().hasErrors, isFalse);
    });

    test('scans of a line SAP removed or changed are shown before they are dropped', () async {
      await pickThree();
      repo.lines = const [
        PickLine(lineNum: 0, itemCode: 'C', binCode: 'MGS9099', defaultBin: 'MGS9099', requiredQty: 10),
        PickLine(lineNum: 1, itemCode: 'B', binCode: 'MGS9098', defaultBin: 'MGS9098', requiredQty: 10),
      ];
      await restart();
      expect([for (final g in state().gone) (g.itemCode, g.pick.quantity)], [('A', 2.5), ('A', 1.0)]);
      expect(scans(), [('B', 'MGS0202B', 4, null)]);
      // Not seen yet: they are shown again.
      final c = await restart();
      expect(state().gone, hasLength(2));
      c.dropGone();
      expect(state().gone, isEmpty);
      expect(drafts()[3]!.scans, hasLength(1));
    });

    test('a serial SAP holds by now is not picked again', () async {
      Pick serial(int id, String serial) => Pick(id: id, lineNum: 0, bin: 'MGS1', quantity: 1, serial: serial);
      await container.read(pickDraftsProvider.notifier).put(
            container.read(scanDraftOwnerProvider),
            PickDraft(
              absEntry: 3,
              customer: 'Customer',
              changedAt: DateTime(2026, 12, 27, 12, 31),
              scans: [serial(1, 'S1'), serial(2, 'S2')],
              items: const {0: 'C'},
            ),
          );
      repo.lines = const [
        PickLine(
          lineNum: 0,
          itemCode: 'C',
          binCode: 'MGS1',
          defaultBin: 'MGS1',
          requiredQty: 5,
          pickedQty: 1,
          serials: ['S1'],
          pickedByBin: {'MGS1': 1},
          serialsByBin: {
            'MGS1': ['S1'],
          },
        ),
      ];
      final c = await restart();
      expect(state().scans.single.serial, 'S2');
      expect(state().pickedOf(0), 2);
      expect(state().notice!.code, NoticeCode.scansMisfit);
      // The fake stock holds no serials, so S2 is not in its bin.
      expect(c.problemsOf(state().scans.single), [ScanProblem.notInBin]);
      expect(c.validate().where((i) => i.isError).single.args, {'item': 'C · S2', 'available': '0'});
    });

    test('scans belong to the user and company they were made in', () async {
      Session as(String user, [String db = 'DB1']) => Session(
            user: UserProfile(
                userCode: user, displayName: user, role: '', defaultWarehouse: '', shiftName: '', shiftStart: 0, shiftEnd: 0),
            company: Company(dbName: db, name: db, country: ''),
            startedAt: DateTime(2026),
          );
      Future<int> rowsFor(Session s) async {
        container.dispose();
        start(session: s);
        await open();
        return state().scans.length;
      }

      container.dispose();
      start(session: as('anna'));
      await pickThree();
      expect(await rowsFor(as('ben')), 0);
      expect(await rowsFor(as('anna', 'DB2')), 0);
      expect(await rowsFor(as('ANNA')), 3);

      // Signing in as somebody else in the running app.
      expect(drafts(), hasLength(1));
      container.read(sessionProvider.notifier).start(as('ben'));
      expect(drafts(), isEmpty);
    });

    test('a user SAP does not let read stock still gets the scans back', () async {
      await pickThree();
      inv.stockError = const SapException('No permission', code: -3000, status: 403);
      final c = await restart();
      expect(scans(), three);
      expect(state().scans.expand(c.problemsOf), isEmpty);
    });

    test('without an answer from SAP the list does not open, and the scans stay', () async {
      await pickThree();
      inv.stockError = const SapException('No answer', failure: 'timeout@wait');
      container.dispose();
      start();
      container.listen(pickingControllerProvider(3), (_, _) {});
      await pumpEventQueue();
      expect(container.read(pickingControllerProvider(3)).error, isA<SapException>());
      inv.stockError = null;
      await restart();
      expect(scans(), three);
    });

    test('a draft that can not be read is left alone', () async {
      await prefs.setString('mwm.pick_draft.v1|||3', '{"list":3}');
      await restart();
      expect(state().scans, isEmpty);
      expect(state().notice!.code, NoticeCode.ready);
    });
  });
}
