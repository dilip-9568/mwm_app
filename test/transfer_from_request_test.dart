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

/// Codes starting with MGS / FGS are bins; "K/X1" is item K of batch X1,
/// "S#7" item S with serial 7.
class _Inventory implements InventoryRepository {
  static StockRecord _k(String bin, String batch, double qty, int year) => StockRecord(
      itemCode: 'K', warehouseCode: 'MGS', binCode: bin, quantity: qty, batch: batch, expiry: DateTime(year));

  final stock = {
    'K': [_k('MGS1', 'X1', 3, 2028), _k('MGS1', 'X2', 4, 2027), _k('MGS2', 'X3', 2, 2029)],
    'P': const [
      StockRecord(itemCode: 'P', warehouseCode: 'MGS', binCode: 'MGS1', quantity: 3),
      StockRecord(itemCode: 'P', warehouseCode: 'MGS', binCode: 'MGS2', quantity: 2),
      StockRecord(itemCode: 'P', warehouseCode: 'FGS', binCode: 'FGS1', quantity: 100),
    ],
    'S': const [StockRecord(itemCode: 'S', warehouseCode: 'MGS', binCode: 'MGS2', quantity: 1, serial: '7')],
  };

  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async {
    ParsedBarcode parsed([List<Gs1Element> elements = const []]) => ParsedBarcode(
        raw: raw, normalized: raw, format: BarcodeFormat.plain, symbology: '', elements: elements);
    if (raw.startsWith('MGS') || raw.startsWith('FGS')) {
      return ScanResolution(
        parsed: parsed(),
        target: ScanTarget.bin,
        bin: BinLocation(code: raw, warehouseCode: raw.substring(0, 3), zone: ''),
      );
    }
    return ScanResolution(
      parsed: parsed([
        if (raw.contains('/')) Gs1Element('10', raw.split('/')[1]),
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

class _Requests implements TransferRequestRepository {
  List<RequestTransferInput>? posted;

  @override
  Future<TransferRequest> request(int docEntry) async => TransferRequest(
        docEntry: docEntry,
        docNum: 1,
        fromWarehouse: 'MGS',
        toWarehouse: 'FGS',
        docDate: DateTime(2026),
        dueDate: DateTime(2026),
        requester: '',
        lines: const [
          TransferRequestLine(lineNum: 0, itemCode: 'K', quantity: 6),
          TransferRequestLine(lineNum: 1, itemCode: 'P', quantity: 5),
          TransferRequestLine(lineNum: 2, itemCode: 'S', quantity: 2),
        ],
      );

  @override
  Future<PostingResult> transferFromRequest(int docEntry, String destinationBin, List<RequestTransferInput> lines,
      {required String user, Future<void> Function(Map<int, double> open)? onSend}) async {
    posted = lines;
    return PostingResult(object: SapObject.stockTransfer, docNum: 1, postedAt: DateTime(2026), lineCount: 1, quantity: 1);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Transfer from Request, one row per scan with its own batch and bins, as
/// the old app's pick list transfer had.
void main() {
  late _Requests requests;
  late TransferFromRequestController c;
  late TfrState Function() s;

  setUp(() async {
    requests = _Requests();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      inventoryRepositoryProvider.overrideWithValue(_Inventory()),
      transferRequestRepositoryProvider.overrideWithValue(requests),
      barcodeParserProvider.overrideWithValue(const BarcodeParser()),
    ]);
    addTearDown(container.dispose);
    final provider = transferFromRequestProvider(4);
    container.listen(provider, (_, _) {});
    await container.read(provider.future);
    c = container.read(provider.notifier);
    s = () => container.read(provider).requireValue;
  });

  List<(String?, String, String?, double)> rows() =>
      [for (final r in s().rows) (r.batch ?? r.serial, r.fromBin, r.to?.binCode, r.quantity)];

  test('every scan is its own row with its batch, source and target bin, and is posted so', () async {
    await c.handleScan('FGS1');
    expect(await c.handleScan('K/X1'), ScanTone.success);
    expect(await c.handleScan('K/X1'), ScanTone.success);
    await c.handleScan('FGS2');
    // X3 is not in the line's bin: it is taken from the bin that holds it.
    expect(await c.handleScan('K/X3'), ScanTone.success);

    expect(rows(), [('X1', 'MGS1', 'FGS1', 1), ('X1', 'MGS1', 'FGS1', 1), ('X3', 'MGS2', 'FGS2', 1)]);
    expect(s().qtyOf(0), 3);
    expect(c.validate(), isEmpty);

    await c.post();
    expect([for (final i in requests.posted!) (i.lineNum, i.batch, i.fromBin, i.toBin, i.quantity)], [
      (0, 'X1', 'MGS1', 'FGS1', 1),
      (0, 'X1', 'MGS1', 'FGS1', 1),
      (0, 'X3', 'MGS2', 'FGS2', 1),
    ]);
  });

  test('lowering or removing one row keeps the others', () async {
    for (final code in ['K/X1', 'K/X2', 'K/X2']) {
      await c.handleScan(code);
    }
    c.setRowQty(s().rows[1].id, 0.5);
    expect([for (final r in rows()) (r.$1, r.$4)], [('X1', 1), ('X2', 0.5), ('X2', 1)]);
    // Up to what the line needs and the bin holds of that batch.
    c.setRowQty(s().rows[0].id, 99);
    expect(rows().first.$4, 3);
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

  test('a batch is required, must be in stock and is not taken beyond its stock', () async {
    expect(await c.handleScan('K'), ScanTone.error);
    expect(s().notice!.code, NoticeCode.batchRequired);
    expect(await c.handleScan('K/NOPE'), ScanTone.error);
    expect(s().notice!.code, NoticeCode.notInStock);
    await c.handleScan('K/X3');
    await c.handleScan('K/X3');
    expect(await c.handleScan('K/X3'), ScanTone.error);
    expect(s().rows, hasLength(2));
  });

  test('a scanned source bin is where the last scan came from, and the next ones', () async {
    await c.handleScan('P');
    expect(rows().last.$2, 'MGS1');
    await c.handleScan('MGS2');
    expect(s().notice!.code, NoticeCode.rowLocationSet);
    await c.handleScan('P');
    expect([for (final r in rows()) r.$2], ['MGS2', 'MGS2']);
    // MGS2 holds 2 of P: only that bin serves the line now.
    expect(await c.handleScan('P'), ScanTone.error);

    // Back to MGS1 for the rest: rows from MGS2 stay there.
    await c.handleScan('MGS1');
    await c.handleScan('P');
    expect([for (final r in rows()) r.$2], ['MGS2', 'MGS2', 'MGS1']);
  });

  test('a serial is taken from its own bin, once', () async {
    expect(await c.handleScan('S#7'), ScanTone.success);
    expect(rows(), [('7', 'MGS2', null, 1)]);
    expect(await c.handleScan('S#7'), ScanTone.error);
    expect(s().notice!.code, NoticeCode.duplicateSerial);
    expect(await c.handleScan('S#8'), ScanTone.error);
    expect(s().notice!.code, NoticeCode.serialNotInSource);
  });

  test('Fill available adds rows from the source bin, first expiry first', () async {
    await c.handleScan('K/X1');
    c.fillAll();
    expect(rows(), [
      ('X1', 'MGS1', null, 1),
      ('X2', 'MGS1', null, 4),
      ('X1', 'MGS1', null, 1),
      (null, 'MGS1', null, 3),
      ('7', 'MGS2', null, 1),
    ]);
    expect(s().toScanLines.map((l) => l.lineNum), [1, 2]);
  });

  test('a quantity is typed only on a line without batches or serials', () async {
    c.addEntered(0, 2);
    expect(s().rows, isEmpty);
    c.addEntered(1, 99);
    expect(rows(), [(null, 'MGS1', null, 3)]);
  });
}
