import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/core/scanner/scan_notice.dart';
import 'package:mwm_app/features/picking/application/picking_controller.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/item.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/scan_resolution.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/repositories/document_repositories.dart';
import 'package:mwm_app/shared/repositories/inventory_repository.dart';
import 'package:mwm_app/shared/repositories/providers.dart';
import 'package:mwm_app/shared/state/data_providers.dart';
import 'package:mwm_app/shared/state/settings_controller.dart';

const _itemA = Item(code: 'A', description: 'Item A', group: '', uom: 'Kg', gtin: '');
const _itemB = Item(code: 'B', description: 'Item B', group: '', uom: 'Kg', gtin: '');
const _itemC = Item(code: 'C', description: 'Item C', group: '', uom: 'Kg', gtin: '');

/// Bins are codes starting with "MGS" (OTHER… is another warehouse);
/// anything else is the item of that code.
class _Scans implements InventoryRepository {
  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async {
    final parsed = ParsedBarcode(raw: raw, normalized: raw, format: BarcodeFormat.plain, symbology: '');
    if (raw.startsWith('MGS') || raw.startsWith('OTHER')) {
      return ScanResolution(
        parsed: parsed,
        target: ScanTarget.bin,
        bin: BinLocation(code: raw, warehouseCode: raw.startsWith('MGS') ? 'MGS' : 'OTH', zone: ''),
      );
    }
    return ScanResolution(parsed: parsed, target: ScanTarget.item, item: {'A': _itemA, 'B': _itemB, 'C': _itemC}[raw]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PickLists implements PickListRepository {
  List<PickInput>? saved;

  @override
  Future<PickList> pickList(int absEntry) async => PickList(
        absEntry: absEntry,
        salesOrderNum: 3,
        customer: const BusinessPartner(cardCode: 'C1', name: 'Customer', city: ''),
        shipTo: '',
        pickDate: DateTime(2026),
        warehouseCode: 'MGS',
        lines: const [
          PickLine(lineNum: 0, itemCode: 'A', binCode: 'MGS9099', requiredQty: 10),
          PickLine(lineNum: 1, itemCode: 'B', binCode: 'MGS9098', requiredQty: 10),
          // No allocation and no warehouse default bin.
          PickLine(lineNum: 2, itemCode: 'C', binCode: '', requiredQty: 10),
        ],
      );

  @override
  Future<PostingResult> savePick(int absEntry, List<PickInput> picks, {required String user}) async {
    saved = picks;
    return PostingResult(object: SapObject.pickList, docNum: absEntry, postedAt: DateTime(2026), lineCount: 1, quantity: 1);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late ProviderContainer container;
  late _PickLists repo;

  setUp(() {
    repo = _PickLists();
    container = ProviderContainer(overrides: [
      inventoryRepositoryProvider.overrideWithValue(_Scans()),
      pickListRepositoryProvider.overrideWithValue(repo),
      itemCatalogProvider.overrideWith((_) async => {'A': _itemA, 'B': _itemB, 'C': _itemC}),
      barcodeParserProvider.overrideWithValue(const BarcodeParser()),
    ]);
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
    await scanTimes(c, 'A', 5);

    expect(await c.handleScan('MGS0101B'), ScanTone.success);
    expect(state().bins[0], 'MGS0101B');
    expect(state().binConfirmed, isTrue);

    await scanTimes(c, 'A', 5);
    expect(state().pickedBins(0), {'MGS9099': 5.0, 'MGS0101B': 5.0});
    expect(state().pickedOf(0), 10);
  });

  test('the save sends the quantity of each bin', () async {
    final c = await open();
    await c.handleScan('MGS9099');
    await scanTimes(c, 'A', 4);
    await c.handleScan('MGS0101B');
    await scanTimes(c, 'A', 6);

    await c.save();

    final line0 = repo.saved!.firstWhere((p) => p.lineNum == 0);
    expect(line0.pickedQty, 10);
    expect(line0.byBin, {'MGS9099': 4.0, 'MGS0101B': 6.0});
  });

  test("another line's bin still selects that line before anything is picked", () async {
    final c = await open();
    await c.handleScan('MGS9098');

    expect(state().current, 1);
    expect(state().bins[0], 'MGS9099');
  });

  test("mid-line, another line's bin becomes the current line's bin", () async {
    final c = await open();
    await c.handleScan('MGS9099');
    await scanTimes(c, 'A', 2);
    await c.handleScan('MGS9098');

    expect(state().current, 0);
    expect(state().bins[0], 'MGS9098');
  });

  test('tapping the current line (to edit its quantity) keeps the bin locked', () async {
    final c = await open();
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

  group('lock off', () {
    test('items scanned before a bin move to the bin scanned next', () async {
      final c = await open();
      await scanTimes(c, 'A', 3);
      expect(state().pickedBins(0), {'MGS9099': 3.0});

      expect(await c.handleScan('MGS0101B'), ScanTone.success);
      expect(state().pickedBins(0), {'MGS0101B': 3.0});
      expect(state().bins[0], 'MGS0101B');
      expect(state().notice?.code, NoticeCode.rowLocationSet);

      await scanTimes(c, 'A', 2);
      expect(state().pickedBins(0), {'MGS0101B': 5.0});
    });

    test('scanning or choosing a bin never switches the lock on', () async {
      final c = await open();
      await c.handleScan('MGS9099');
      expect(state().locked, isFalse);

      await scanTimes(c, 'A', 2);
      await c.handleScan('MGS0101B');
      expect(state().locked, isFalse);

      c.changeBin(0, 'MGS0101C');
      expect(state().locked, isFalse);
    });

    test('a line selected and given a quantity takes the bin chosen next', () async {
      final c = await open();
      c.select(1);
      c.setPicked(1, 4);
      c.changeBin(1, 'MGS0101B');

      expect(state().pickedBins(1), {'MGS0101B': 4.0});
      expect(state().locked, isFalse);
    });

    test('items picked after a bin scan stay on that bin', () async {
      final c = await open();
      await c.handleScan('MGS9099');
      await scanTimes(c, 'A', 2);
      await c.handleScan('MGS0101B');

      expect(state().pickedBins(0), {'MGS9099': 2.0});
    });

    test('a line completed before its bin is scanned waits for it, then moves on', () async {
      final c = await open();
      await scanTimes(c, 'A', 10);
      expect(state().current, 0);

      await c.handleScan('MGS0101B');
      expect(state().pickedBins(0), {'MGS0101B': 10.0});
      expect(state().current, 1);
    });

    test('items of an earlier line stay on its bin once another item is scanned', () async {
      final c = await open();
      await scanTimes(c, 'A', 2);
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

    await scanTimes(c, 'A', 2);
    await c.handleScan('MGS0101B');
    await c.handleScan('A');

    expect(state().pickedBins(0), {'MGS9099': 2.0, 'MGS0101B': 1.0});
    expect(state().locked, isTrue);
  });

  test('editing the total keeps the other bin and adjusts the current one', () async {
    final c = await open();
    await c.handleScan('MGS9099');
    await scanTimes(c, 'A', 5);
    await c.handleScan('MGS0101B');
    await scanTimes(c, 'A', 3);

    c.setPicked(0, 7);
    expect(state().pickedBins(0), {'MGS9099': 5.0, 'MGS0101B': 2.0});

    c.setPicked(0, 4);
    expect(state().pickedBins(0), {'MGS0101B': 4.0});
  });
}
