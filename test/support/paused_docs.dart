import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/item.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/scan_resolution.dart';
import 'package:mwm_app/shared/models/stock.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/repositories/document_repositories.dart';
import 'package:mwm_app/shared/repositories/inventory_repository.dart';
import 'package:mwm_app/shared/repositories/providers.dart';
import 'package:mwm_app/shared/repositories/service_layer/service_layer_client.dart';
import 'package:mwm_app/shared/repositories/settings_repository.dart';
import 'package:mwm_app/shared/state/settings_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What becomes of a document sent to SAP.
enum Reply {
  ok,

  /// SAP says no.
  refused,

  /// SAP saves it, but its answer does not arrive.
  savedSilently,

  /// It never reaches SAP.
  lost,
}

/// Purchase orders, and pick lists of transfer requests that are picked in
/// full, as SAP holds them, all with the same lines, and what was posted of
/// them.
class Sap {
  static const catalog = {
    'K': Item(code: 'K', description: 'Offset ink 2.5 kg tin', group: '', uom: 'Kg', gtin: '', management: ItemManagement.batch),
    'P': Item(code: 'P', description: 'Empty can', group: '', uom: 'Pcs', gtin: ''),
    'S': Item(code: 'S', description: 'Doctor blade', group: '', uom: 'Pcs', gtin: '', management: ItemManagement.serial),
  };

  /// Per line: its item, how much of it is ordered or requested, and how much
  /// of that is open.
  final items = {0: 'K', 1: 'P', 2: 'S'};
  final ordered = <int, double>{0: 10, 1: 5, 2: 3};
  final open = <int, double>{0: 10, 1: 5, 2: 3};

  /// What the pick lists hold as picked, all from MGS1. SAP keeps it when it is
  /// transferred: only what the request has [open] goes down.
  final picked = <int, List<SavedPick>>{
    0: const [(bin: 'MGS1', quantity: 10, batch: 'X1', serial: null)],
    1: const [(bin: 'MGS1', quantity: 5, batch: null, serial: null)],
    2: const [(bin: 'MGS1', quantity: 1, batch: null, serial: '7')],
  };

  /// The documents SAP offers in the overviews.
  var listed = [7, 8];

  /// On hand in the source warehouse MGS.
  final stock = <String, List<StockRecord>>{
    'K': const [StockRecord(itemCode: 'K', warehouseCode: 'MGS', binCode: 'MGS1', quantity: 100, batch: 'X1')],
    'P': const [StockRecord(itemCode: 'P', warehouseCode: 'MGS', binCode: 'MGS1', quantity: 100)],
    'S': const [StockRecord(itemCode: 'S', warehouseCode: 'MGS', binCode: 'MGS1', quantity: 1, serial: '7')],
  };
  var reply = Reply.ok;
  bool offline = false;

  /// Item and quantity of every row SAP saved, per document.
  final posted = <List<(String, double)>>[];

  List<Override> overrides(SharedPreferences prefs) => [
        sharedPreferencesProvider.overrideWithValue(prefs),
        inventoryRepositoryProvider.overrideWithValue(_Inventory(this)),
        purchaseOrderRepositoryProvider.overrideWithValue(_Orders(this)),
        pickListRepositoryProvider.overrideWithValue(_PickLists(this)),
        pickedTransferRepositoryProvider.overrideWithValue(_Transfers(this)),
        transferRequestRepositoryProvider.overrideWithValue(_Requests(this)),
        transactionRepositoryProvider.overrideWithValue(_Transactions(this)),
        barcodeParserProvider.overrideWithValue(const BarcodeParser()),
      ];

  void _reach() {
    if (offline) throw const SapException('Service Layer is not reachable', failure: 'dns@connect');
  }

  Future<void> _post(List<(int, double)> rows, Future<void> Function(Map<int, double> open)? onSend) async {
    _reach();
    final wanted = <int, double>{};
    for (final (n, qty) in rows) {
      wanted[n] = (wanted[n] ?? 0) + qty;
    }
    if (wanted.entries.any((e) => e.value > open[e.key]!)) throw const SapException('has only … open');
    await onSend?.call({for (final n in wanted.keys) n: open[n]!});
    if (reply == Reply.refused) throw const SapException('Posting period locked', code: -1);
    if (reply != Reply.lost) {
      posted.add([for (final (n, qty) in rows) (items[n]!, qty)]);
      wanted.forEach((n, qty) => open[n] = open[n]! - qty);
    }
    if (reply != Reply.ok) throw const SapException('Service Layer did not answer in time.', failure: 'timeout@wait');
  }
}

PostingResult _result(SapObject object) =>
    PostingResult(object: object, docNum: 4711, postedAt: DateTime(2026), lineCount: 1, quantity: 1);

/// "MGS…" and "FGS…" are bins, "NVE…" a pallet with 1 of K/X1 and 1 of P,
/// "K/X1*3" is 3 of item K in batch X1, "S#7" item S with serial 7.
class _Inventory implements InventoryRepository {
  _Inventory(this.sap);
  final Sap sap;

  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async {
    ParsedBarcode parsed([List<Gs1Element> elements = const []]) =>
        ParsedBarcode(raw: raw, normalized: raw, format: BarcodeFormat.plain, symbology: '', elements: elements);
    if (raw.startsWith('MGS') || raw.startsWith('FGS')) {
      return ScanResolution(
        parsed: parsed(),
        target: ScanTarget.bin,
        bin: BinLocation(code: raw, warehouseCode: raw.substring(0, 3), zone: ''),
      );
    }
    if (raw.startsWith('NVE')) {
      const rows = [PalletLine(itemCode: 'K', quantity: 1, batch: 'X1'), PalletLine(itemCode: 'P', quantity: 1)];
      return ScanResolution(
        parsed: parsed(),
        target: ScanTarget.pallet,
        pallet: Pallet(sscc: raw, lines: rows),
        contents: [
          for (final r in rows) ScanResolution.palletLine(parsed: parsed(), item: Sap.catalog[r.itemCode], palletLine: r),
        ],
      );
    }
    final [code, ...qty] = raw.split('*');
    return ScanResolution(
      parsed: parsed([
        if (code.contains('/')) Gs1Element('10', code.split('/')[1]),
        if (code.contains('#')) Gs1Element('21', code.split('#')[1]),
        for (final q in qty) Gs1Element('30', q),
      ]),
      target: ScanTarget.item,
      item: Sap.catalog[raw[0]],
    );
  }

  @override
  Future<Map<String, Item>> items(Iterable<String> codes) async => Sap.catalog;
  @override
  Future<List<StockRecord>> stockForItem(String itemCode) async => sap.stock[itemCode]!;
  @override
  Future<double> available(String itemCode, LocationRef location, {String? batch, String? serial}) async => 100;
  @override
  Future<double?> warehouseCost(String itemCode, String warehouseCode) async => 3;
  @override
  Future<List<Warehouse>> warehouses() async => const [
        Warehouse(code: 'MGS', name: 'Main store', city: '', country: '', defaultBin: 'MGS-REC'),
        Warehouse(code: 'FGS', name: 'Finished goods', city: '', country: '', defaultBin: 'FGS-REC'),
      ];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Transactions implements TransactionRepository {
  _Transactions(this.sap);
  final Sap sap;

  @override
  Future<PostingResult> post(TxDraft draft, {required String user}) async {
    sap.posted.add([for (final l in draft.lines) (l.item.code, l.quantity)]);
    return _result(draft.kind.sapObject);
  }
}

class _Orders implements PurchaseOrderRepository {
  _Orders(this.sap);
  final Sap sap;

  @override
  Future<List<PurchaseOrder>> openOrders() async => [for (final n in sap.listed) await order(n)];
  @override
  Future<PurchaseOrder> order(int docEntry) async {
    sap._reach();
    return PurchaseOrder(
      docEntry: docEntry,
      docNum: 500 + docEntry,
      vendor: BusinessPartner(cardCode: 'V$docEntry', name: 'Farbenwerk Nr. $docEntry', city: ''),
      docDate: DateTime(2026),
      dueDate: DateTime(2027),
      warehouseCode: 'FGS',
      lines: [
        for (final MapEntry(key: n, value: item) in sap.items.entries)
          PoLine(lineNum: n, itemCode: item, orderedQty: sap.ordered[n]!, receivedQty: sap.ordered[n]! - sap.open[n]!, warehouseCode: 'FGS'),
      ],
    );
  }

  @override
  Future<PostingResult> postReceipt(int docEntry, LocationRef destination, List<ReceiptLineInput> lines,
      {required String user, Future<void> Function(Map<int, double> open)? onSend}) async {
    await sap._post([for (final l in lines) (l.lineNum, l.quantity)], onSend);
    return _result(SapObject.goodsReceiptPo);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PickLists implements PickListRepository {
  _PickLists(this.sap);
  final Sap sap;

  @override
  Future<PickList> pickList(int absEntry) async {
    sap._reach();
    return PickList(
      absEntry: absEntry,
      salesOrderNum: 0,
      transferRequestNum: 500 + absEntry,
      toWarehouse: 'FGS',
      customer: const BusinessPartner(cardCode: '', name: '', city: ''),
      shipTo: '',
      pickDate: DateTime(2026),
      warehouseCode: 'MGS',
      lines: [
        for (final MapEntry(key: n, value: item) in sap.items.entries)
          if (sap.picked[n]! case final picks)
            PickLine(
              lineNum: n,
              itemCode: item,
              binCode: 'MGS1',
              warehouseCode: 'MGS',
              requiredQty: sap.ordered[n]!,
              pickedQty: picks.fold(0, (s, p) => s + p.quantity),
              pickedByBin: {
                for (final p in picks)
                  p.bin: picks.where((x) => x.bin == p.bin).fold(0, (s, x) => s + x.quantity),
              },
              batchesByBin: {
                for (final p in picks)
                  if (p.batch != null) p.bin: {for (final x in picks) if (x.bin == p.bin) x.batch!: x.quantity},
              },
              serials: [for (final p in picks) ?p.serial],
              serialsByBin: {
                for (final p in picks)
                  if (p.serial != null) p.bin: [for (final x in picks) if (x.bin == p.bin) x.serial!],
              },
              request: RequestRow(
                  docNum: 500 + absEntry, toWarehouse: 'FGS', quantity: sap.ordered[n]!, openQty: sap.open[n]!),
            ),
      ],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Transfers implements PickedTransferRepository {
  _Transfers(this.sap);
  final Sap sap;

  @override
  Future<List<PickList>> transferable() async => [for (final n in sap.listed) await _PickLists(sap).pickList(n)];

  @override
  Future<PostingResult> postTransfer(int absEntry, List<PickedTransferInput> rows,
      {required String user, Future<void> Function(Map<int, double> open)? onSend}) async {
    await sap._post([for (final r in rows) (r.lineNum, r.quantity)], onSend);
    return _result(SapObject.stockTransfer);
  }
}

class _Requests implements TransferRequestRepository {
  _Requests(this.sap);
  final Sap sap;

  @override
  Future<PostingResult> create(TxDraft draft, {required String user}) => _Transactions(sap).post(draft, user: user);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
