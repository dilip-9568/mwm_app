import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/core/scanner/scan_notice.dart';
import 'package:mwm_app/features/stock_transfer/application/transfer_from_request_controller.dart';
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
import 'package:mwm_app/shared/state/settings_controller.dart';
import 'package:mwm_app/shared/validation/validators.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _items = {
  'K': Item(code: 'K', description: 'K', group: '', uom: 'Kg', gtin: '', management: ItemManagement.batch),
  'P': Item(code: 'P', description: 'P', group: '', uom: 'Kg', gtin: ''),
  'S': Item(code: 'S', description: 'S', group: '', uom: 'Pc', gtin: '', management: ItemManagement.serial),
};

Warehouse _whs(String code, {bool bins = true, String? defaultBin}) =>
    Warehouse(code: code, name: code, city: '', country: '', binManaged: bins, defaultBin: defaultBin);

/// Codes starting with MGS / FGS / QGS are bins; "K/X1" is item K of batch X1,
/// "K/X1*4" a label of 4 of it, "S#7" item S with serial 7.
class _Inventory implements InventoryRepository {
  static StockRecord _k(String bin, String batch) =>
      StockRecord(itemCode: 'K', warehouseCode: 'MGS', binCode: bin, quantity: 10, batch: batch);
  static StockRecord _s(String serial) =>
      StockRecord(itemCode: 'S', warehouseCode: 'MGS', binCode: 'MGS2', quantity: 1, serial: serial);

  final stock = {
    'K': [_k('MGS1', 'X1'), _k('MGS2', 'X1'), _k('MGS1', 'X2'), _k('MGS1', 'X5'), _k('MGS1', 'X9')],
    'P': const [
      StockRecord(itemCode: 'P', warehouseCode: 'MGS', binCode: 'MGS1', quantity: 30),
      StockRecord(itemCode: 'P', warehouseCode: 'MGS', binCode: 'MGS2', quantity: 20),
      StockRecord(itemCode: 'P', warehouseCode: 'FGS', binCode: 'FGS1', quantity: 100),
    ],
    'S': [_s('7'), _s('8'), _s('9')],
  };

  /// FGS and QGS have bins but no default one.
  List<Warehouse> all = [_whs('MGS', defaultBin: 'MGS-DEF'), _whs('FGS'), _whs('QGS')];

  @override
  Future<List<Warehouse>> warehouses() async => all;
  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async {
    ParsedBarcode parsed([List<Gs1Element> elements = const []]) => ParsedBarcode(
        raw: raw, normalized: raw, format: BarcodeFormat.plain, symbology: '', elements: elements);
    if (raw.contains('GS')) {
      return ScanResolution(
        parsed: parsed(),
        target: ScanTarget.bin,
        bin: BinLocation(code: raw, warehouseCode: raw.substring(0, 3), zone: ''),
      );
    }
    return ScanResolution(
      parsed: parsed([
        if (raw.contains('/')) Gs1Element('10', raw.split('/')[1].split('*').first),
        if (raw.contains('*')) Gs1Element('30', raw.split('*')[1]),
        if (raw.contains('#')) Gs1Element('21', raw.split('#')[1]),
      ]),
      target: ScanTarget.item,
      item: _items[raw[0]],
    );
  }

  @override
  Future<Map<String, Item>> items(Iterable<String> codes) async => _items;
  @override
  Future<List<StockRecord>> stockForItem(String itemCode) async => stock[itemCode]!;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

RequestRow _row(double quantity, {double? open, int docNum = 90, String to = 'FGS', bool closed = false}) =>
    RequestRow(docNum: docNum, toWarehouse: to, quantity: quantity, openQty: open ?? quantity, closed: closed);

/// Pick list 4: K, P and S picked for transfer request 90, and K also for a
/// sales order.
List<PickLine> _lines() => [
      PickLine(
        lineNum: 0,
        itemCode: 'K',
        binCode: 'MGS1',
        requiredQty: 10,
        pickedQty: 7,
        pickedByBin: const {'MGS1': 5, 'MGS2': 2},
        batchesByBin: const {
          'MGS1': {'X1': 3, 'X2': 2},
          'MGS2': {'X1': 2},
        },
        request: _row(10),
      ),
      PickLine(
        lineNum: 1,
        itemCode: 'P',
        binCode: 'MGS1',
        requiredQty: 5,
        pickedQty: 5,
        pickedByBin: const {'MGS1': 3, 'MGS2': 2},
        request: _row(5),
      ),
      PickLine(
        lineNum: 2,
        itemCode: 'S',
        binCode: 'MGS2',
        requiredQty: 2,
        pickedQty: 2,
        serials: const ['7', '9'],
        pickedByBin: const {'MGS2': 2},
        serialsByBin: const {
          'MGS2': ['7', '9'],
        },
        request: _row(2),
      ),
      const PickLine(
        lineNum: 3,
        itemCode: 'K',
        binCode: 'MGS1',
        requiredQty: 4,
        pickedQty: 4,
        pickedByBin: {'MGS1': 4},
        batchesByBin: {
          'MGS1': {'X9': 4},
        },
      ),
    ];

class _PickLists implements PickListRepository {
  _PickLists(this.lines);
  final List<PickLine> lines;

  @override
  Future<PickList> pickList(int absEntry) async => PickList(
        absEntry: absEntry,
        salesOrderNum: 5,
        customer: const BusinessPartner(cardCode: 'C1', name: 'Customer', city: ''),
        shipTo: '',
        pickDate: DateTime(2026),
        warehouseCode: 'MGS',
        lines: lines,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Transfers implements PickedTransferRepository {
  int? pickList;
  List<PickedTransferInput>? posted;

  @override
  Future<PostingResult> postTransfer(int absEntry, List<PickedTransferInput> rows,
      {required String user, Future<void> Function(Map<int, double> open)? onSend}) async {
    pickList = absEntry;
    posted = rows;
    return PostingResult(object: SapObject.stockTransfer, docNum: 1, postedAt: DateTime(2026), lineCount: 1, quantity: 1);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Stock Transfer from Picklist as in the old app: what was picked is scanned
/// again, one row per scan, and goes from where it was picked to the target
/// bin.
void main() {
  late _Inventory inventory;
  late _Transfers transfers;
  late TransferFromRequestController c;
  late TfrState Function() s;
  late ProviderContainer container;

  Future<void> open([List<PickLine>? lines, List<Warehouse>? warehouses]) async {
    inventory = _Inventory();
    if (warehouses != null) inventory.all = warehouses;
    transfers = _Transfers();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      inventoryRepositoryProvider.overrideWithValue(inventory),
      pickListRepositoryProvider.overrideWithValue(_PickLists(lines ?? _lines())),
      pickedTransferRepositoryProvider.overrideWithValue(transfers),
      barcodeParserProvider.overrideWithValue(const BarcodeParser()),
    ]);
    addTearDown(container.dispose);
    final provider = transferFromRequestProvider(4);
    container.listen(provider, (_, _) {});
    await container.read(provider.future);
    c = container.read(provider.notifier);
    s = () => container.read(provider).requireValue;
  }

  setUp(open);

  List<(String?, String, String?, double)> rows() =>
      [for (final r in s().rows) (r.batch ?? r.serial, r.fromBin, r.to?.binCode, r.quantity)];

  /// What is still to be scanned: item, batch or serial, bin and quantity.
  List<(String, String?, String, double)> toScan() => [
        for (final p in s().toScan) (p.line.itemCode, p.pick.batch ?? p.pick.serial, p.pick.bin, s().leftOf(p)),
      ];

  Future<void> refused(String code, NoticeCode why, [Map<String, String>? args]) async {
    final before = s().rows;
    expect(await c.handleScan(code), isNot(ScanTone.success), reason: code);
    expect(s().notice!.code, why, reason: code);
    if (args != null) expect(s().notice!.args, args, reason: code);
    expect(s().rows, before, reason: code);
  }

  test('lists what was picked for the request, one per bin and batch, and nothing of the sales order', () async {
    expect(toScan(), [
      ('K', 'X1', 'MGS1', 3),
      ('K', 'X2', 'MGS1', 2),
      ('K', 'X1', 'MGS2', 2),
      ('P', null, 'MGS1', 3),
      ('P', null, 'MGS2', 2),
      ('S', '7', 'MGS2', 1),
      ('S', '9', 'MGS2', 1),
    ]);
    expect(s().pickList.requestNums, [90]);
    expect(s().destination, const LocationRef('FGS'));
    // Scanned in full, a pick leaves the list.
    await c.handleScan('K/X2*2');
    await c.handleScan('K/X1');
    expect(toScan().take(3), [('K', 'X1', 'MGS1', 2), ('K', 'X1', 'MGS2', 2), ('P', null, 'MGS1', 3)]);
  });

  test('every scan is its own row, from where it was picked, and is posted so', () async {
    await c.handleScan('FGS1');
    expect(await c.handleScan('K/X1'), ScanTone.success);
    expect(await c.handleScan('K/X1'), ScanTone.success);
    await c.handleScan('FGS2');
    expect(await c.handleScan('S#7'), ScanTone.success);

    expect(rows(), [('X1', 'MGS1', 'FGS1', 1), ('X1', 'MGS1', 'FGS1', 1), ('7', 'MGS2', 'FGS2', 1)]);
    expect(s().qtyOf(0), 2);
    expect(c.validate(), isEmpty);

    await c.post();
    expect(transfers.pickList, 4);
    expect([for (final i in transfers.posted!) (i.lineNum, i.batch, i.serial, i.fromBin, i.toBin, i.quantity)], [
      (0, 'X1', null, 'MGS1', 'FGS1', 1),
      (0, 'X1', null, 'MGS1', 'FGS1', 1),
      (2, null, '7', 'MGS2', 'FGS2', 1),
    ]);
  });

  test('what was not picked for the request is refused, though it is in stock', () async {
    await refused('K/X5', NoticeCode.notPicked, {'item': 'K · X5'});
    // Picked, but for the sales order.
    await refused('K/X9', NoticeCode.notPicked, {'item': 'K · X9'});
    await refused('S#8', NoticeCode.notPicked, {'item': 'S · 8'});
    await refused('K', NoticeCode.batchRequired);
    await refused('S', NoticeCode.serialRequired);
  });

  test('more than was picked is refused', () async {
    await refused('K/X2*3', NoticeCode.exceedsOpen, {'item': 'K · X2', 'open': '2'});
    await refused('K/X1*6', NoticeCode.exceedsOpen, {'item': 'K · X1', 'open': '5'});
    await c.handleScan('K/X2*2');
    await refused('K/X2', NoticeCode.exceedsOpen, {'item': 'K · X2', 'open': '0'});
  });

  test('a label picked from two bins is one row per bin; a bin that has it all goes first', () async {
    await c.handleScan('K/X1*4');
    expect(rows(), [('X1', 'MGS1', null, 3), ('X1', 'MGS2', null, 1)]);
    c.clearAll();
    // MGS1 has 1 left of its 3, MGS2 both.
    await c.handleScan('K/X1*2');
    await c.handleScan('K/X1*2');
    expect(rows(), [('X1', 'MGS1', null, 2), ('X1', 'MGS2', null, 2)]);
  });

  test('goods no longer in the bin they were picked from are refused', () async {
    inventory.stock['K']!
      ..removeWhere((r) => r.batch == 'X2')
      ..removeWhere((r) => r.batch == 'X1' && r.binCode == 'MGS2');
    await refused('K/X2', NoticeCode.notInStock, {'item': 'K · X2', 'location': 'MGS1'});
    await refused('K/X1*4', NoticeCode.insufficientStock, {'item': 'K · X1', 'available': '3'});
    expect(await c.handleScan('K/X1*3'), ScanTone.success);
  });

  test('no more than the request has open can go, however much is picked', () async {
    await open([
      PickLine(
        lineNum: 0,
        itemCode: 'P',
        binCode: 'MGS1',
        requiredQty: 4,
        pickedQty: 10,
        pickedByBin: const {'MGS1': 6, 'MGS2': 4},
        request: _row(10, open: 4),
      ),
      PickLine(
        lineNum: 1,
        itemCode: 'K',
        binCode: 'MGS1',
        requiredQty: 3,
        pickedQty: 3,
        pickedByBin: const {'MGS1': 3},
        batchesByBin: const {
          'MGS1': {'X1': 3},
        },
        request: _row(3, closed: true),
      ),
    ]);
    // SAP closed the row of K: nothing of it is to be transferred.
    expect({for (final p in s().toScan) p.line.itemCode}, {'P'});
    await refused('K/X1', NoticeCode.itemNotOnDocument);
    await refused('P*5', NoticeCode.exceedsOpen, {'item': 'P', 'open': '4'});
    await c.handleScan('P*3');
    await c.handleScan('P');
    expect(s().toScan, isEmpty);
    await refused('P', NoticeCode.exceedsOpen, {'item': 'P', 'open': '0'});
    expect(rows(), [(null, 'MGS1', null, 3), (null, 'MGS1', null, 1)]);
  });

  test('lowering or removing one row keeps the others', () async {
    for (final code in ['K/X1', 'K/X2', 'K/X2']) {
      await c.handleScan(code);
    }
    c.setRowQty(s().rows[1].id, 0.5);
    expect([for (final r in rows()) (r.$1, r.$4)], [('X1', 1), ('X2', 0.5), ('X2', 1)]);
    // Up to what was picked of that batch in that bin.
    c.setRowQty(s().rows[0].id, 99);
    expect(rows().first, ('X1', 'MGS1', null, 3));
    c.setRowQty(s().rows[1].id, 0);
    expect([for (final r in rows()) (r.$1, r.$4)], [('X1', 3), ('X2', 1)]);
    c.removeRow(s().rows.first.id);
    expect(rows(), [('X2', 'MGS1', null, 1)]);
  });

  test('rows scanned before the target bin get it; later bins are for the next scans', () async {
    await c.handleScan('K/X1');
    await c.handleScan('K/X2');
    expect(c.validate().map((i) => i.code), [IssueCode.missingBin]);
    await c.handleScan('FGS1');
    expect(s().notice!.code, NoticeCode.rowsTargetSet);
    await c.handleScan('FGS2');
    await c.handleScan('K/X2');
    expect([for (final r in rows()) r.$3], ['FGS1', 'FGS1', 'FGS2']);
  });

  test('with the target released, a bin goes to the selected row only', () async {
    await c.handleScan('FGS1');
    await c.handleScan('K/X1');
    await c.handleScan('K/X2');
    await c.handleScan('FGS1');
    expect(s().destinationLocked, isFalse);
    c.selectRow(s().rows.first.id);
    await c.handleScan('FGS2');
    expect([for (final r in rows()) r.$3], ['FGS2', 'FGS1']);
    expect(s().destinationLocked, isFalse);
  });

  test('the target cannot be locked before a bin was scanned', () async {
    c.toggleLock();
    expect((s().destinationLocked, s().notice!.code), (false, NoticeCode.scanTargetFirst));
    await c.handleScan('K/X1');
    expect(rows().single.$3, isNull);
    expect(c.validate().map((i) => i.code), [IssueCode.missingBin]);
  });

  test('the bin the goods come from is not scanned: only one of the target warehouse is taken', () async {
    await c.handleScan('K/X1');
    await refused('MGS2', NoticeCode.wrongWarehouse, {'warehouse': 'FGS'});
    await refused('QGS1', NoticeCode.wrongWarehouse, {'warehouse': 'FGS'});
    expect(rows(), [('X1', 'MGS1', null, 1)]);
  });

  test('requests to two warehouses on one pick list: every row goes to its own', () async {
    await open([
      _lines()[0],
      PickLine(
        lineNum: 1,
        itemCode: 'P',
        binCode: 'MGS1',
        requiredQty: 5,
        pickedQty: 5,
        pickedByBin: const {'MGS1': 5},
        request: _row(5, docNum: 91, to: 'QGS'),
      ),
    ]);
    expect(s().pickList.requestNums, [90, 91]);
    await refused('MGS1', NoticeCode.wrongWarehouse, {'warehouse': 'FGS, QGS'});
    await c.handleScan('FGS1');
    await c.handleScan('K/X1');
    // The bin in the header is not in the warehouse P goes to.
    await c.handleScan('P');
    expect([for (final r in rows()) r.$3], ['FGS1', null]);
    await c.handleScan('QGS1');
    expect([for (final r in rows()) r.$3], ['FGS1', 'QGS1']);
    // Nor can a row be sent to the other one.
    await c.handleScan('QGS1');
    c.selectRow(s().rows.first.id);
    await refused('QGS1', NoticeCode.wrongWarehouse, {'warehouse': 'FGS'});
  });

  /// P picked for a transfer request to each of [to].
  List<PickLine> requestedTo(List<String> to) => [
        for (final (i, whs) in to.indexed)
          PickLine(
            lineNum: i,
            itemCode: i == 0 ? 'K' : 'P',
            binCode: 'MGS1',
            requiredQty: 3,
            pickedQty: 3,
            pickedByBin: const {'MGS1': 3},
            batchesByBin: i == 0
                ? const {
                    'MGS1': {'X1': 3},
                  }
                : const {},
            request: _row(3, docNum: 90 + i, to: whs),
          ),
      ];

  test('a target warehouse without bins (GIT, consignment) asks for no bin', () async {
    await open(requestedTo(['GIT']), [_whs('MGS', defaultBin: 'MGS-DEF'), _whs('GIT', bins: false)]);
    expect(s().destination.label, 'GIT');
    expect(await c.handleScan('K/X1'), ScanTone.success);
    expect(s().rows.single.to, const LocationRef('GIT', 'GIT'));
    expect(c.validate(), isEmpty);
    await c.post();
    expect([for (final r in transfers.posted!) (r.batch, r.quantity, r.fromBin, r.toBin)], [('X1', 1.0, 'MGS1', 'GIT')]);
  });

  test('the default bin of the target warehouse is used until another is scanned', () async {
    await open(requestedTo(['FGS', 'FGS']), [_whs('MGS'), _whs('FGS', defaultBin: 'FGS-DEF')]);
    expect((s().destination.label, s().destinationLocked), ('FGS-DEF', false));
    await c.handleScan('K/X1');
    await c.handleScan('P');
    expect([for (final r in rows()) r.$3], ['FGS-DEF', 'FGS-DEF']);
    expect(c.validate(), isEmpty);
    // As in the old app: a bin scanned now is for the last row only ...
    await c.handleScan('FGS1');
    expect([for (final r in rows()) r.$3], ['FGS-DEF', 'FGS1']);
    // ... and one scanned with no row selected is for the next scans.
    await c.handleScan('FGS2');
    expect(s().destinationLocked, isTrue);
    await c.handleScan('K/X1');
    expect([for (final r in rows()) r.$3], ['FGS-DEF', 'FGS1', 'FGS2']);
  });

  test('requests to two warehouses: each row gets the default of its own', () async {
    await open(requestedTo(['FGS', 'GIT']), [_whs('FGS', defaultBin: 'FGS-DEF'), _whs('GIT', bins: false)]);
    await c.handleScan('P');
    await c.handleScan('K/X1');
    expect([for (final r in rows()) r.$3], ['GIT', 'FGS-DEF']);
    expect(c.validate(), isEmpty);
  });

  test('a row kept without a target by an earlier version gets the default when it is opened again', () async {
    await open(requestedTo(['GIT']), [_whs('GIT')]);
    await c.handleScan('K/X1');
    expect(rows().single.$3, isNull);
    inventory.all = [_whs('GIT', bins: false)];
    container.invalidate(transferFromRequestProvider(4));
    await container.read(transferFromRequestProvider(4).future);
    expect(rows(), [('X1', 'MGS1', 'GIT', 1)]);
    expect(s().destination.label, 'GIT');
  });

  test('a serial is taken once', () async {
    expect(await c.handleScan('S#7'), ScanTone.success);
    expect(rows(), [('7', 'MGS2', null, 1)]);
    await refused('S#7', NoticeCode.duplicateSerial);
  });

  test('Fill available adds all that was picked and is not scanned yet', () async {
    await c.handleScan('K/X1');
    c.fillAll();
    expect(rows(), [
      ('X1', 'MGS1', null, 1),
      ('X1', 'MGS1', null, 2),
      ('X2', 'MGS1', null, 2),
      ('X1', 'MGS2', null, 2),
      (null, 'MGS1', null, 3),
      (null, 'MGS2', null, 2),
      ('7', 'MGS2', null, 1),
      ('9', 'MGS2', null, 1),
    ]);
    expect(s().toScan, isEmpty);
  });

  test('a quantity is typed only on a pick without batches or serials', () async {
    final [k, _, _, p, ...] = s().toScan;
    c.addEntered(k, 2);
    expect(s().rows, isEmpty);
    c.addEntered(p, 99);
    expect(rows(), [(null, 'MGS1', null, 3)]);
  });
}
