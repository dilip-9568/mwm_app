import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
import 'package:mwm_app/shared/repositories/providers.dart';
import 'package:mwm_app/shared/repositories/service_layer/local_activity_repository.dart';
import 'package:mwm_app/shared/repositories/service_layer/service_layer_client.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_document_repositories.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_inventory_repository.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_session.dart';
import 'package:mwm_app/shared/repositories/settings_repository.dart';
import 'package:mwm_app/shared/state/session_controller.dart';
import 'package:mwm_app/shared/state/scan_drafts.dart';
import 'package:mwm_app/shared/state/settings_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef _Json = Map<String, dynamic>;

/// Bins of the fake company: MGS1–MGS3 in MGS, FGS1–FGS2 in FGS.
const _bins = {'MGS1': 11, 'MGS2': 12, 'MGS3': 13, 'FGS1': 21, 'FGS2': 22};

/// Items: K is batch-managed, S serial-managed, P neither.
_Json _item(String code) => {
      'ItemCode': code,
      'ItemName': code,
      'ManageBatchNumbers': code == 'K' ? 'tYES' : 'tNO',
      'ManageSerialNumbers': code == 'S' ? 'tYES' : 'tNO',
      'InventoryItem': 'tYES',
      'Valid': 'tYES',
    };

/// How SAP takes a pick list save: [lost] is saved but its answer never comes,
/// [unsent] never reaches SAP, [refused] gets SAP's own error.
enum _Save { ok, lost, unsent, refused }

/// A fake Service Layer holding [docs] (path -> document). Records what is
/// written; a PATCH of a counting is stored as SAP is expected to store it:
/// batches and serials that do not name their line are dropped without an
/// error, as the device log of 2026-12-23 suggests.
class _FakeSl {
  _FakeSl(this.docs);
  final Map<String, _Json> docs;
  final written = <({String path, _Json body, bool replace})>[];

  /// Whether a PATCH is lost on the way, for the read-back check.
  bool ignorePatch = false;

  /// Whether SAP answers 204 but keeps no batches or serials.
  bool dropDetails = false;

  /// Whether SAP rounds quantities to two decimals.
  bool rounds = false;

  /// How the next pick list saves go; [_Save.ok] once empty.
  final saves = <_Save>[];

  /// Called when a pick list save arrives, before it is stored.
  void Function()? onPickSave;

  /// `$batch` requests answered.
  int batches = 0;

  /// Paths read one by one, and how many documents each `$batch` asked for.
  final reads = <String>[];
  final batchSizes = <int>[];

  /// Waited for before the `$batch` of that number (from 1) is answered.
  Future<void> Function(int number)? onBatch;
  late final HttpServer _server;

  Future<SlSession> open() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => _server.close(force: true));
    _server.listen(_handle);
    final client = ServiceLayerClient(
        baseUrl: 'http://${_server.address.host}:${_server.port}/b1s/v1', retryDelay: Duration.zero);
    await client.login(companyDb: 'SBODEMO', user: 'u', password: 'p');
    return SlSession.open(client, companyDb: 'SBODEMO');
  }

  Future<void> _handle(HttpRequest req) async {
    final path = req.uri.path.replaceFirst('/b1s/v1/', '');
    final body = await utf8.decoder.bind(req).join();
    final filter = req.uri.queryParameters[r'$filter'] ?? '';
    Object reply = {'value': <Object>[]};
    if (req.method == 'GET') reads.add(path);
    if (path == 'Login') {
      req.response.headers.add(HttpHeaders.setCookieHeader, 'B1SESSION=abc; path=/b1s');
      reply = {'SessionId': 'abc', 'SessionTimeout': 30};
    } else if (path == 'Warehouses') {
      reply = {
        'value': [
          for (final w in ['MGS', 'FGS']) {'WarehouseCode': w, 'WarehouseName': w, 'EnableBinLocations': 'tYES'},
        ],
      };
    } else if (path == 'BinLocations') {
      reply = {
        'value': [
          for (final b in _bins.entries)
            if (filter.contains("'${b.key}'") || filter.contains('AbsEntry eq ${b.value}'))
              {'AbsEntry': b.value, 'BinCode': b.key, 'Warehouse': b.key.substring(0, 3), 'Inactive': 'tNO'},
        ],
      };
    } else if (path == 'Items') {
      reply = {'value': [for (final c in ['K', 'P', 'S']) if (filter.contains("'$c'")) _item(c)]};
    } else if (path.startsWith("Items('")) {
      reply = _item(path.substring(7, 8));
    } else if (path.startsWith('SQLQueries(')) {
      // Stock: 100 of P and of one batch of K in each MGS bin.
      reply = {
        'value': [
          for (final (bin, batch) in [('MGS1', 'X1'), ('MGS2', 'X2'), ('MGS3', 'X7')])
            for (final item in ['K', 'P'])
              {
                'Lvl': 'B',
                'ItemCode': item,
                'WhsCode': 'MGS',
                'BinCode': bin,
                'Qty': 100,
                'Batch': item == 'K' ? batch : '',
                'Serial': '',
              },
        ],
      };
    } else if (path == 'InventoryCountings') {
      // As SAP: a list of countings comes without their lines.
      reply = {'value': [for (final d in docs.values) {...d}..remove('InventoryCountingLines')]};
    } else if (path == r'$batch') {
      batches++;
      await onBatch?.call(batches);
      req.response.statusCode = 202;
      req.response.headers.set(HttpHeaders.contentTypeHeader, 'multipart/mixed;boundary=b');
      // A changeset: documents added together.
      for (final m in RegExp(r'POST \S*?(\w+) HTTP/1\.1\r\nContent-Type: application/json\r\n\r\n(.*)\r\n').allMatches(body)) {
        written.add((path: '\$batch ${m[1]}', body: jsonDecode(m[2]!) as _Json, replace: false));
        req.response.write('--b\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\n\r\n'
            'HTTP/1.1 201 Created\r\nContent-Type: application/json\r\n\r\n{"DocEntry":1,"DocNum":${6 + written.length}}\r\n');
      }
      final asked = RegExp(r'GET \S*?((?:InventoryCountings|Orders|Invoices|InventoryTransferRequests)\(\d+\))').allMatches(body);
      batchSizes.add(asked.length);
      for (final m in asked) {
        // SAP stops at the first document it does not hold.
        if (docs[m[1]] == null) {
          req.response.write('--b\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\n\r\n'
              'HTTP/1.1 404 Not Found\r\nContent-Type: application/json\r\n\r\n'
              '{"error":{"code":-2028,"message":{"value":"No matching records found (ODBC -2028)"}}}\r\n');
          break;
        }
        req.response.write('--b\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\n\r\n'
            'HTTP/1.1 200 OK\r\nContent-Type: application/json\r\n\r\n${jsonEncode(docs[m[1]])}\r\n');
      }
      req.response.write('--b--\r\n');
      return req.response.close().then((_) {});
    } else if (docs[path] case final doc? when req.method == 'GET') {
      reply = doc;
    } else if (req.method == 'GET' && RegExp(r'^(Orders|Invoices|InventoryTransferRequests)\(').hasMatch(path)) {
      req.response.statusCode = 404;
      reply = {
        'error': {
          'code': -2028,
          'message': {'value': 'No matching records found (ODBC -2028)'},
        },
      };
    } else if (req.method == 'PATCH') {
      final patch = jsonDecode(body) as _Json;
      final save = path.startsWith('PickLists(') && saves.isNotEmpty ? saves.removeAt(0) : _Save.ok;
      if (path.startsWith('PickLists(')) onPickSave?.call();
      if (save == _Save.unsent || save == _Save.refused) {
        req.response.statusCode = save == _Save.unsent ? 502 : 400;
        if (save == _Save.refused) {
          req.response.write(jsonEncode({
            'error': {
              'code': -2039,
              'message': {'value': 'Refused by SAP'},
            },
          }));
        }
        return req.response.close().then((_) {});
      }
      final replace = req.headers.value('B1S-ReplaceCollectionsOnPatch') == 'true';
      written.add((path: path, body: patch, replace: replace));
      if (!ignorePatch) _store(docs[path]!, patch, replace);
      req.response.statusCode = save == _Save.lost ? 502 : 204;
      return req.response.close().then((_) {});
    } else if (req.method == 'POST') {
      written.add((path: path, body: jsonDecode(body) as _Json, replace: false));
      reply = {'DocEntry': 1, 'DocNum': 7};
    }
    req.response.headers.contentType = ContentType.json;
    req.response.write(jsonEncode(reply));
    await req.response.close();
  }

  num _qty(Object? q) => rounds ? num.parse((q! as num).toStringAsFixed(2)) : q! as num;

  void _store(_Json doc, _Json patch, bool replace) {
    for (final (key, id) in [
      ('PickListsLines', 'LineNumber'),
      ('DocumentLines', 'LineNum'),
      ('StockTransferLines', 'LineNum'),
    ]) {
      if (patch[key] is! List) continue;
      // Replacing the lines drops those that are not sent.
      final old = (doc[key] as List).cast<_Json>();
      doc[key] = [
        for (final l in (patch[key] as List).cast<_Json>()) {...old.firstWhere((x) => x[id] == l[id]), ...l},
      ];
      return;
    }
    final lines = (doc['InventoryCountingLines'] as List).cast<_Json>();
    for (final l in (patch['InventoryCountingLines'] as List).cast<_Json>()) {
      final at = lines.where((x) => x['LineNumber'] == l['LineNumber']).firstOrNull;
      final n = at?['LineNumber'] ?? lines.length + 1;
      final stored = {
        ...l,
        if (l['CountedQuantity'] case final num q) 'CountedQuantity': _qty(q),
        'LineNumber': n,
        for (final key in ['InventoryCountingBatchNumbers', 'InventoryCountingSerialNumbers'])
          if (l[key] case final List<dynamic> d) key: [
              for (final x in d)
                if (!dropDetails && x['BaseLineNumber'] == n) {...x as _Json, 'Quantity': _qty(x['Quantity'])},
            ],
      };
      at == null ? lines.add(stored) : at.addAll(stored);
    }
  }
}

Future<LocalActivityRepository> _activity() async {
  SharedPreferences.setMockInitialValues({});
  return LocalActivityRepository(await SharedPreferences.getInstance(), companyDb: 'test');
}

/// Bins by their code; anything else is a batch of K.
class _Scans extends SlInventoryRepository {
  _Scans(super.session);

  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async {
    final bin = _bins.containsKey(raw);
    return ScanResolution(
      parsed: ParsedBarcode(
        raw: raw,
        normalized: raw,
        format: BarcodeFormat.plain,
        symbology: '',
        elements: [if (!bin) Gs1Element('10', raw)],
      ),
      target: bin ? ScanTarget.bin : ScanTarget.item,
      bin: bin ? BinLocation(code: raw, warehouseCode: raw.substring(0, 3), zone: '') : null,
      item: bin
          ? null
          : const Item(code: 'K', description: 'K', group: '', uom: 'Kg', gtin: '', management: ItemManagement.batch),
    );
  }
}

/// One device with pick list 8 open.
class _Device {
  _Device(this._container, this.prefs);
  final ProviderContainer _container;

  /// What is stored on it.
  final SharedPreferences prefs;

  PickingController get _picking => _container.read(pickingControllerProvider(8).notifier);
  PickingState get _state => _container.read(pickingControllerProvider(8)).requireValue;

  /// Waits until the list was read again after a save.
  Future<void> opened() => _container.read(pickingControllerProvider(8).future);

  /// Scans [bin] and a batch of K, then sets the row to [qty].
  Future<void> pick(String bin, String batch, double qty) async {
    if (_state.sourceBin != bin) await _picking.handleScan(bin);
    await _picking.handleScan(batch);
    await setLast(qty);
    expect((_state.scans.last.bin, _state.scans.last.batch), (bin, batch));
  }

  Future<void> setLast(double qty) async {
    await _picking.setPickQty(_state.scans.last.id, qty);
    expect(_state.scans.last.quantity, qty);
  }

  /// Types [qty] of [lineNum] in [bin].
  Future<void> enter(int lineNum, String bin, double qty) async {
    await _picking.handleScan(bin);
    await _picking.addEntered(lineNum, qty);
    expect((_state.scans.last.bin, _state.scans.last.quantity), (bin, qty));
  }

  Future<PostingResult> save() => _picking.save();

  /// What is kept of the scans, as stored.
  String? get kept => prefs.getString('mwm.pick_draft.v1|||8');
}

/// What the scanned rows of a document become in SAP: rows of one base line
/// go on one document line, with their batches and bins.
void main() {
  test('GR from Order: one order line in two batches and two bins', () async {
    final sl = _FakeSl({
      'PurchaseOrders(5)': {
        'DocEntry': 5,
        'DocNum': 50,
        'CardCode': 'V1',
        'CardName': 'Vendor',
        'DocumentLines': [
          {
            'LineNum': 0,
            'ItemCode': 'K',
            'Quantity': 20,
            'RemainingOpenQuantity': 20,
            'WarehouseCode': 'MGS',
            'Price': 3,
            'LineStatus': 'bost_Open',
          },
        ],
      },
    });
    final session = await sl.open();
    await SlPurchaseOrderRepository(session, await _activity(), SlInventoryRepository(session)).postReceipt(
      5,
      const LocationRef('MGS', 'MGS3'),
      const [
        ReceiptLineInput(lineNum: 0, quantity: 2, batch: 'X1', to: LocationRef('MGS', 'MGS1')),
        ReceiptLineInput(lineNum: 0, quantity: 3, batch: 'X1', to: LocationRef('MGS', 'MGS2')),
        ReceiptLineInput(lineNum: 0, quantity: 1, batch: 'X1', to: LocationRef('MGS', 'MGS1')),
        ReceiptLineInput(lineNum: 0, quantity: 4, batch: 'X2', to: LocationRef('MGS', 'MGS2')),
      ],
      user: 'test',
      // Told what is open right before the receipt is sent.
      onSend: (open) async => expect((open[0], open.length, sl.written.length), (20, 1, 0)),
    );

    final line = (sl.written.single.body['DocumentLines'] as List).single as _Json;
    expect(line['Quantity'], 10);
    expect(line['WarehouseCode'], 'MGS');
    expect(line['BatchNumbers'], [
      {'BatchNumber': 'X1', 'Quantity': 6},
      {'BatchNumber': 'X2', 'Quantity': 4},
    ]);
    expect(line['DocumentLinesBinAllocations'], [
      {'BinAbsEntry': 11, 'Quantity': 3, 'SerialAndBatchNumbersBaseLine': 0},
      {'BinAbsEntry': 12, 'Quantity': 3, 'SerialAndBatchNumbersBaseLine': 0},
      {'BinAbsEntry': 12, 'Quantity': 4, 'SerialAndBatchNumbersBaseLine': 1},
    ]);
  });

  test('GR from Order: a batch split over two order lines is on both, each with its own part', () async {
    final sl = _FakeSl({
      'PurchaseOrders(5)': {
        'DocEntry': 5,
        'DocNum': 50,
        'CardCode': 'V1',
        'CardName': 'Vendor',
        'DocumentLines': [
          // The client's order of 2027-01-01: batch and serial items in turn.
          for (var n = 0; n < 6; n++)
            {
              'LineNum': n,
              'ItemCode': n.isEven ? 'K' : 'S',
              'Quantity': n.isEven ? 1000 : 1,
              'RemainingOpenQuantity': n.isEven ? 1000 : 1,
              'WarehouseCode': 'MGS',
              'LineStatus': 'bost_Open',
            },
        ],
      },
    });
    final session = await sl.open();
    const bin = LocationRef('MGS', 'MGS1');
    await SlPurchaseOrderRepository(session, await _activity(), SlInventoryRepository(session)).postReceipt(
      5,
      bin,
      const [
        ReceiptLineInput(lineNum: 0, quantity: 1000, batch: 'B1', to: bin),
        ReceiptLineInput(lineNum: 2, quantity: 800, batch: 'B2', to: bin),
        ReceiptLineInput(lineNum: 2, quantity: 200, batch: 'B3', to: bin),
        ReceiptLineInput(lineNum: 4, quantity: 800, batch: 'B3', to: bin),
        ReceiptLineInput(lineNum: 1, quantity: 1, serials: ['S1'], to: bin),
      ],
      user: 'test',
    );

    final lines = (sl.written.single.body['DocumentLines'] as List).cast<_Json>();
    expect([for (final l in lines) (l['BaseLine'], l['Quantity'])], [(0, 1000), (2, 1000), (4, 800), (1, 1)]);
    expect([for (final l in lines.take(3)) l['BatchNumbers']], [
      [{'BatchNumber': 'B1', 'Quantity': 1000}],
      [{'BatchNumber': 'B2', 'Quantity': 800}, {'BatchNumber': 'B3', 'Quantity': 200}],
      [{'BatchNumber': 'B3', 'Quantity': 800}],
    ]);
    expect(lines[1]['DocumentLinesBinAllocations'], [
      {'BinAbsEntry': 11, 'Quantity': 800, 'SerialAndBatchNumbersBaseLine': 0},
      {'BinAbsEntry': 11, 'Quantity': 200, 'SerialAndBatchNumbersBaseLine': 1},
    ]);
  });

  test('Pick list: every saved pick is read with its own bin, batch and serial', () async {
    _Json at(String bin, double qty, int row) =>
        {'BinAbsEntry': _bins[bin], 'Quantity': qty, 'SerialAndBatchNumbersBaseLine': row};
    _Json pickLine(int n, double picked, List<_Json> bins, {List<_Json> batches = const [], List<_Json> serials = const []}) => {
          'LineNumber': n,
          'BaseObjectType': 17,
          'OrderEntry': 5,
          'OrderRowID': n,
          'PickedQuantity': picked,
          'ReleasedQuantity': 1,
          'BatchNumbers': batches,
          'SerialNumbers': serials,
          'DocumentLinesBinAllocations': bins,
        };
    final sl = _FakeSl({
      'PickLists(3)': {
        'Absoluteentry': 3,
        'PickListsLines': [
          pickLine(0, 9, [at('MGS2', 4, 1), at('MGS1', 3, 0), at('MGS2', 2, 0)], batches: [
            {'BatchNumber': 'X1', 'Quantity': 5},
            {'BatchNumber': 'X2', 'Quantity': 4},
          ]),
          // The first serial lies in the second bin.
          pickLine(1, 2, [at('MGS1', 1, 1), at('MGS2', 1, 0)], serials: [
            {'InternalSerialNumber': 'S1'},
            {'InternalSerialNumber': '', 'ManufacturerSerialNumber': 'S2'},
          ]),
          // No batch or serial: the bins only.
          pickLine(2, 5, [at('MGS1', 2, -1), at('MGS3', 3, -1)]),
          pickLine(3, 0, const []),
        ],
      },
      'Orders(5)': {
        'DocEntry': 5,
        'DocNum': 50,
        'CardCode': 'C1',
        'CardName': 'Customer',
        'DocumentLines': [
          for (final (i, c) in ['K', 'P', 'P', 'P'].indexed) {'LineNum': i, 'ItemCode': c, 'WarehouseCode': 'MGS'},
        ],
      },
    });
    final session = await sl.open();
    final pl =
        await SlPickListRepository(session, await _activity(), SlInventoryRepository(session)).pickList(3);
    expect([
      for (final l in pl.lines) [for (final p in l.savedPicks) (p.bin, p.quantity, p.batch, p.serial)],
    ], [
      [('MGS2', 4.0, 'X2', null), ('MGS2', 2.0, 'X1', null), ('MGS1', 3.0, 'X1', null)],
      [('MGS1', 1.0, null, 'S2'), ('MGS2', 1.0, null, 'S1')],
      [('MGS1', 2.0, null, null), ('MGS3', 3.0, null, null)],
      <Object>[],
    ]);
  });

  group('What a pick list line still requires', () {
    double required({
      double picked = 0,
      double released = 100,
      double? ordered = 100,
      double? open = 100,
      bool closed = false,
      double? stocked,
      Object type = 17,
    }) =>
        pickRequired({
          'BaseObjectType': type,
          'PickedQuantity': picked,
          'ReleasedQuantity': released - picked,
          'PreviouslyReleasedQuantity': released,
        }, {
          'Quantity': ?ordered,
          'RemainingOpenQuantity': ?open,
          'InventoryQuantity': ?stocked,
          'LineStatus': closed ? 'bost_Close' : 'bost_Open',
        });

    test('is what was released, unless the sales order needs less', () {
      expect(required(), 100);
      expect(required(released: 60), 60);
      expect(required(ordered: 80, open: 80), 80);
      expect(required(ordered: 80, open: 80, picked: 30), 80);
      expect(required(ordered: 80, open: 80, picked: 90), 80);
      // Raised: the rest has to be released first.
      expect(required(ordered: 150, open: 150), 100);
    });

    test('counts what was delivered', () {
      // 40 picked here and delivered; then lowered to 80.
      expect(required(picked: 40, open: 60), 100);
      expect(required(picked: 40, ordered: 80, open: 40), 80);
      // 60 delivered without this list; then lowered to 80.
      expect(required(released: 40, open: 40), 40);
      expect(required(released: 40, ordered: 80, open: 20), 20);
      expect(required(open: 0), 0);
    });

    test('is nothing more once the row is closed', () {
      expect(required(closed: true), 0);
      expect(required(closed: true, picked: 40), 40);
    });

    test('is what was released where SAP does not tell or allow anything else', () {
      expect(required(ordered: null, open: null), 100);
      expect(required(ordered: 80, open: null), 80);
      expect(required(type: 13, ordered: 80, open: 0, closed: true), 100);
      expect(required(type: '17', ordered: 80, open: 80), 80);
      expect(required(type: 1250000001, ordered: 80, open: 80), 80);
      // 5 boxes of 20: never less than what may be 100 pieces.
      expect(required(ordered: 5, open: 5, stocked: 100), 100);
      expect(required(ordered: 80, open: 80, stocked: 0), 80);
    });
  });

  test('Open pick lists: one without anything left is not offered, one with too much picked is', () async {
    _Json list(int n, double picked, int row) => {
          'Absoluteentry': n,
          'PickListsLines': [
            {
              'LineNumber': 0,
              'BaseObjectType': 17,
              'OrderEntry': 5,
              'OrderRowID': row,
              'PickedQuantity': picked,
              'ReleasedQuantity': 10 - picked,
              'PreviouslyReleasedQuantity': 10,
            },
          ],
        };
    _Json row(int n, double qty, {bool closed = false}) => {
          'LineNum': n,
          'ItemCode': 'P',
          'WarehouseCode': 'MGS',
          'Quantity': qty,
          'RemainingOpenQuantity': qty,
          'LineStatus': closed ? 'bost_Close' : 'bost_Open',
        };
    final sl = _FakeSl({
      'PickLists': {
        // Lowered; closed; picked in full; lowered to what is picked; below it.
        'value': [list(1, 0, 0), list(2, 0, 1), list(3, 10, 2), list(4, 4, 0), list(5, 6, 0)],
      },
      'Orders(5)': {
        'DocEntry': 5,
        'DocNum': 50,
        'CardCode': 'C1',
        'CardName': 'Customer',
        'DocumentLines': [row(0, 4), row(1, 10, closed: true), row(2, 10)],
      },
    });
    final session = await sl.open();
    final open = await SlPickListRepository(session, await _activity(), SlInventoryRepository(session)).openPickLists();
    expect([for (final p in open) (p.absEntry, p.requiredTotal, p.overPicked)], [(1, 4, false), (5, 4, true)]);
  });

  group('Loading the open pick lists', () {
    /// [n] lists of one line, list i released from order 100 + i.
    Map<String, _Json> company(int n) => {
          'PickLists': {
            'value': [
              for (var i = 1; i <= n; i++)
                {
                  'Absoluteentry': i,
                  'PickListsLines': [
                    {
                      'LineNumber': 0,
                      'BaseObjectType': i == 2 ? 13 : 17,
                      'OrderEntry': 100 + i,
                      'OrderRowID': 0,
                      'PickedQuantity': 4,
                      'ReleasedQuantity': 6,
                      'PreviouslyReleasedQuantity': 10,
                    },
                  ],
                },
            ],
          },
          for (var i = 1; i <= n; i++)
            '${i == 2 ? 'Invoices' : 'Orders'}(${100 + i})': {
              'DocEntry': 100 + i,
              'DocNum': 1000 + i,
              'CardCode': 'C$i',
              'CardName': 'Customer $i',
              'DocumentLines': [
                {
                  'LineNum': 0,
                  'ItemCode': 'P',
                  'WarehouseCode': 'MGS',
                  'Quantity': 10,
                  'RemainingOpenQuantity': 10,
                  'LineStatus': 'bost_Open',
                },
              ],
            },
        };

    Future<(SlPickListRepository, SlDeliveryRepository)> repositories(_FakeSl sl) async {
      final session = await sl.open();
      final (activity, inv) = (await _activity(), SlInventoryRepository(session));
      return (SlPickListRepository(session, activity, inv), SlDeliveryRepository(session, activity, inv));
    }

    int listReads(_FakeSl sl) => sl.reads.where((p) => p == 'PickLists').length;

    test('reads the orders in groups, each list with its own order', () async {
      final sl = _FakeSl(company(38));
      final (picking, _) = await repositories(sl);
      final open = await picking.openPickLists();
      expect([for (final p in open) (p.absEntry, p.salesOrderNum, p.customer.name)],
          [for (var i = 1; i <= 38; i++) (i, 1000 + i, 'Customer $i')]);
      expect(open[1].reserveInvoiceNum, 1002);
      expect(sl.batchSizes, [20, 18]);
      expect(sl.reads.where((p) => p.startsWith('Orders(') || p.startsWith('Invoices(')), isEmpty);
    });

    test('opened again while loading, in Picking or Delivery, waits for the same load', () async {
      final sl = _FakeSl(company(3));
      final (picking, delivery) = await repositories(sl);
      final lists = await Future.wait([picking.openPickLists(), picking.openPickLists(), delivery.deliverable()]);
      expect([for (final l in lists) l.length], [3, 3, 3]);
      expect([listReads(sl), ...sl.batchSizes], [1, 3]);
      // Once loaded, the list is read again.
      await picking.openPickLists();
      expect(listReads(sl), 2);
    });

    test('a failed load is not kept', () async {
      final sl = _FakeSl(company(3));
      final (picking, _) = await repositories(sl);
      final lists = sl.docs.remove('PickLists')!;
      sl.docs['PickLists'] = {'value': 'broken'};
      await expectLater(picking.openPickLists(), throwsA(anything));
      sl.docs['PickLists'] = lists;
      expect(await picking.openPickLists(), hasLength(3));
    });

    test('after a delivery, a load that began before it is not used', () async {
      final sl = _FakeSl(company(78));
      final (picking, delivery) = await repositories(sl);
      sl.docs['PickLists(1)'] = (sl.docs['PickLists']!['value'] as List).first as _Json;
      // The first load still waits for its last group when SAP has saved.
      final last = Completer<void>();
      sl.onBatch = (n) async => n == 4 ? last.future : null;
      final posted = delivery.postDelivery(1, user: 'u');
      final before = picking.openPickLists();
      await posted;
      final after = picking.openPickLists();
      last.complete();
      await Future.wait([before, after]);
      expect(listReads(sl), 2);
    });
  });

  group('Pick lists released from a transfer request (client, 2026-12-29)', () {
    _Json line(int n, int type, int entry, {int row = 0, double picked = 0}) => {
          'LineNumber': n,
          'BaseObjectType': type,
          'OrderEntry': entry,
          'OrderRowID': row,
          'PickedQuantity': picked,
          'ReleasedQuantity': 20 - picked,
          'PreviouslyReleasedQuantity': 20,
          'BatchNumbers': [
            if (picked > 0) {'BatchNumber': 'X1', 'Quantity': picked},
          ],
          'SerialNumbers': <Object>[],
          'DocumentLinesBinAllocations': [
            if (picked > 0) {'BinAbsEntry': 11, 'Quantity': picked, 'SerialAndBatchNumbersBaseLine': 0},
          ],
        };
    _Json list(int n, List<_Json> lines) => {'Absoluteentry': n, 'PickListsLines': lines};

    /// Sales order 5 and transfer request 5: the same DocEntry, nothing else
    /// in common. Lists 1 (order), 2 (request), 3 (both), 4 (production
    /// order 5), 5 (request 6, which SAP does not hold) and 6 (order and
    /// production order).
    Future<(_FakeSl, SlPickListRepository, SlDeliveryRepository)> company({double picked = 0}) async {
      final lists = [
        list(1, [line(0, 17, 5, picked: picked)]),
        list(2, [line(0, 1250000001, 5, picked: picked)]),
        list(3, [line(0, 1250000001, 5, picked: picked), line(1, 17, 5, picked: picked)]),
        list(4, [line(0, 202, 5)]),
        list(5, [line(0, 1250000001, 6)]),
        list(6, [line(0, 17, 5), line(1, 202, 5, picked: 3)]),
      ];
      final sl = _FakeSl((jsonDecode(jsonEncode({
        'PickLists': {'value': lists},
        for (final l in lists) 'PickLists(${l['Absoluteentry']})': l,
        'Orders(5)': {
          'DocEntry': 5,
          'DocNum': 1005,
          'CardCode': 'C1',
          'CardName': 'Customer',
          'DocumentLines': [
            {'LineNum': 0, 'ItemCode': 'P', 'WarehouseCode': 'MGS', 'Quantity': 50, 'RemainingOpenQuantity': 50},
          ],
        },
        'InventoryTransferRequests(5)': {
          'DocEntry': 5,
          'DocNum': 9005,
          'FromWarehouse': 'MGS',
          'ToWarehouse': 'FGS',
          'StockTransferLines': [
            {
              'LineNum': 0,
              'ItemCode': 'K',
              'FromWarehouseCode': 'MGS',
              'WarehouseCode': 'FGS',
              'Quantity': 20,
              'RemainingOpenQuantity': 20,
              'BatchNumbers': <Object>[],
              'StockTransferLinesBinAllocations': [
                {
                  'BinAbsEntry': 21,
                  'Quantity': 20,
                  'SerialAndBatchNumbersBaseLine': -1,
                  'BinActionType': 'batToWarehouse',
                },
              ],
            },
          ],
        },
      })) as _Json).cast<String, _Json>());
      final session = await sl.open();
      final (activity, inv) = (await _activity(), SlInventoryRepository(session));
      return (sl, SlPickListRepository(session, activity, inv), SlDeliveryRepository(session, activity, inv));
    }

    const pick = PickInput(
      lineNum: 0,
      pickedQty: 10,
      binCode: 'MGS1',
      byBin: {'MGS1': 10},
      batchesByBin: {
        'MGS1': {'X1': 10},
      },
    );

    test('show the request, not the sales order of the same DocEntry', () async {
      final (sl, picking, _) = await company();
      final p = await picking.pickList(2);
      expect((p.source, p.title, p.toWarehouse), ((SapObject.transferRequest, 9005), 'MGS → FGS', 'FGS'));
      expect([for (final l in p.lines) (l.itemCode, l.requiredQty, l.warehouseCode)], [('K', 20, 'MGS')]);
      expect(sl.reads, contains('InventoryTransferRequests(5)'));
      expect(sl.reads, isNot(contains('Orders(5)')));
      expect((await picking.pickList(1)).source, (SapObject.salesOrder, 1005));
    });

    test('no list keeps the others from being shown', () async {
      final (_, picking, _) = await company();
      expect([
        for (final p in await picking.openPickLists()) (p.absEntry, p.source.$2, p.lines.map((l) => l.itemCode).join(' ')),
      ], [
        (1, 1005, 'P'),
        (2, 9005, 'K'),
        // Named after its sales order, both lines to be picked.
        (3, 1005, 'K P'),
        // 4 and 5 hold nothing that can be picked here.
        (6, 1005, 'P'),
      ]);
      // Opened by itself, such a list says why.
      await expectLater(picking.pickList(5), throwsA(isA<SapException>()));
    });

    test('save the picked batch on the request and never touch the sales order', () async {
      final (sl, picking, _) = await company();
      final result = await picking.savePick(2, [pick], user: 'u');
      expect(result.summary, 'MGS → FGS');
      expect([for (final w in sl.written) (w.path, w.replace)],
          [('InventoryTransferRequests(5)', true), ('PickLists(2)', true)]);
      expect(sl.written.first.body, {
        'StockTransferLines': [
          {
            'LineNum': 0,
            'ItemCode': 'K',
            'Quantity': 20,
            'FromWarehouseCode': 'MGS',
            'WarehouseCode': 'FGS',
            'BatchNumbers': [
              {'BatchNumber': 'X1', 'Quantity': 10},
            ],
            'StockTransferLinesBinAllocations': [
              {
                'BinAbsEntry': 11,
                'Quantity': 10,
                'AllowNegativeQuantity': 'tNO',
                'SerialAndBatchNumbersBaseLine': 0,
                'BaseLineNumber': 0,
                'BinActionType': 'batFromWarehouse',
              },
              // Where it goes stays as it was.
              {
                'BinAbsEntry': 21,
                'Quantity': 20,
                'AllowNegativeQuantity': 'tNO',
                'SerialAndBatchNumbersBaseLine': -1,
                'BaseLineNumber': 0,
                'BinActionType': 'batToWarehouse',
              },
            ],
          },
        ],
      });
      final saved = await picking.pickList(2);
      expect(saved.lines.single.batchesByBin, {
        'MGS1': {'X1': 10},
      });
    });

    test('a line of a production order is sent back as SAP holds it', () async {
      final (sl, picking, _) = await company();
      await picking.savePick(
          6, [const PickInput(lineNum: 0, pickedQty: 5, binCode: 'MGS1', byBin: {'MGS1': 5})], user: 'u');
      final lines = (sl.written.single.body['PickListsLines'] as List).cast<_Json>();
      expect([for (final l in lines) (l['LineNumber'], l['PickedQuantity'])], [(0, 5), (1, 3)]);
      expect(lines[1]['BatchNumbers'], [
        {'BatchNumber': 'X1', 'Quantity': 3, 'BaseLineNumber': 1},
      ]);
    });

    test('are not offered for delivery, and never delivered', () async {
      final (sl, _, delivery) = await company(picked: 4);
      // Of the mixed list 3, only the sales order's line.
      expect({
        for (final p in await delivery.deliverable()) p.absEntry: [for (final l in p.lines) l.itemCode],
      }, {
        1: ['P'],
        3: ['P'],
      });
      await delivery.postDelivery(3, user: 'u');
      final posted = sl.written.singleWhere((w) => w.path == 'DeliveryNotes');
      expect([for (final l in (posted.body['DocumentLines'] as List).cast<_Json>()) (l['BaseType'], l['Quantity'])],
          [(17, 4)]);
      await expectLater(delivery.postDelivery(2, user: 'u'), throwsA(isA<SapException>()));
    });
  });

  group('Pick list save adds to what SAP holds at that moment', () {
    late _FakeSl sl;
    late SlSession session;
    late LocalActivityRepository activity;

    /// Pick list 8: 50 of K, then 50 of P, nothing picked.
    setUp(() async {
      sl = _FakeSl((jsonDecode(jsonEncode({
        'PickLists(8)': {
          'Absoluteentry': 8,
          'PickListsLines': [
            for (final n in [0, 1])
              {
                'LineNumber': n,
                'BaseObjectType': 17,
                'OrderEntry': 5,
                'OrderRowID': n,
                'PickedQuantity': 0,
                'ReleasedQuantity': 50,
                'PreviouslyReleasedQuantity': 50,
                'BatchNumbers': <Object>[],
                'SerialNumbers': <Object>[],
                'DocumentLinesBinAllocations': <Object>[],
              },
          ],
        },
        'Orders(5)': {
          'DocEntry': 5,
          'DocNum': 50,
          'CardCode': 'C1',
          'CardName': 'Customer',
          'DocumentLines': [
            for (final (n, item) in ['K', 'P'].indexed)
              {'LineNum': n, 'ItemCode': item, 'WarehouseCode': 'MGS', 'Quantity': 50},
          ],
        },
      })) as _Json).cast<String, _Json>());
      session = await sl.open();
      activity = await _activity();
    });

    _Json pickLine(int n) => ((sl.docs['PickLists(8)']!['PickListsLines'] as List)[n] as _Json);

    /// What SAP holds on a line: the total, then its batch and bin rows.
    void expectHeld(num total, Map<String, num> batches, Map<int, num> bins, {int line = 0}) {
      final l = pickLine(line);
      expect(l['PickedQuantity'], total);
      expect({for (final b in (l['BatchNumbers'] as List).cast<_Json>()) b['BatchNumber']: b['Quantity']}, batches);
      expect({for (final b in (l['DocumentLinesBinAllocations'] as List).cast<_Json>()) b['BinAbsEntry']: b['Quantity']}, bins);
    }

    /// The pick list opened on a device of its own, or on [again], where the
    /// app was closed.
    Future<_Device> open({_Device? again}) async {
      final inv = _Scans(session);
      if (again == null) SharedPreferences.setMockInitialValues({});
      final prefs = again?.prefs ?? await SharedPreferences.getInstance();
      final container = ProviderContainer(overrides: [
        inventoryRepositoryProvider.overrideWithValue(inv),
        pickListRepositoryProvider.overrideWithValue(SlPickListRepository(session, activity, inv)),
        barcodeParserProvider.overrideWithValue(const BarcodeParser()),
        currentUserNameProvider.overrideWithValue('test'),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ]);
      addTearDown(container.dispose);
      container.listen(pickingControllerProvider(8), (_, _) {});
      await container.read(pickingControllerProvider(8).future);
      return _Device(container, prefs);
    }

    Future<String> refusal(Future<Object?> save) =>
        save.then((_) => 'saved', onError: (Object e) => (e as SapException).message);

    test('40 from one bin, saved, then 10 from another (client, observation of 2026-12)', () async {
      final a = await open();
      await a.pick('MGS1', 'X1', 40);
      expect((await a.save()).partial, isTrue);
      expectHeld(40, {'X1': 40}, {11: 40});

      final again = await open();
      await again.pick('MGS2', 'X2', 10);
      final result = await again.save();
      expectHeld(50, {'X1': 40, 'X2': 10}, {11: 40, 12: 10});
      // Only the new pick is reported; line 2 is still open.
      expect((result.lineCount, result.quantity, result.partial), (1, 10, true));
      expectHeld(0, {}, {}, line: 1);
    });

    test('two devices with the list open at the same time', () async {
      final a = await open(), b = await open();
      await a.pick('MGS1', 'X1', 40);
      await a.save();
      await b.pick('MGS2', 'X2', 10);
      await b.save();
      expectHeld(50, {'X1': 40, 'X2': 10}, {11: 40, 12: 10});
    });

    test('the same bin and batch on both devices adds up', () async {
      final a = await open(), b = await open();
      await a.pick('MGS1', 'X1', 5);
      await b.pick('MGS1', 'X1', 5);
      await a.save();
      await b.save();
      expectHeld(10, {'X1': 10}, {11: 10});
    });

    test('the last device completing the list is not told it is partial', () async {
      final a = await open(), b = await open();
      await a.pick('MGS1', 'X1', 50);
      await a.save();
      await b.enter(1, 'MGS3', 50);
      expect((await b.save()).partial, isFalse);
      expectHeld(50, {'X1': 50}, {11: 50});
      expectHeld(50, {}, {13: 50}, line: 1);
    });

    test('more than the line requires is refused, and can be lowered and saved', () async {
      final a = await open(), b = await open();
      await a.pick('MGS1', 'X1', 40);
      await a.save();
      await b.pick('MGS2', 'X2', 20);
      sl.written.clear();
      expect(
        await refusal(b.save()),
        allOf(contains('• K\n   In SAP 40 of 50 · Still open 10 · Picked here 20'), contains('Nothing was saved.')),
      );
      expect(sl.written, isEmpty);

      await b.setLast(10);
      await b.save();
      expectHeld(50, {'X1': 40, 'X2': 10}, {11: 40, 12: 10});
    });

    group('the sales order lowered after the release', () {
      late _Json order;
      setUp(() => order = sl.docs['Orders(5)']!);
      void lower(int n, num qty) => ((order['DocumentLines'] as List)[n] as _Json)
          .addAll({'Quantity': qty, 'RemainingOpenQuantity': qty});

      test('is all that is asked for and taken (client, Observation 2)', () async {
        lower(0, 20);
        final a = await open();
        expect([for (final l in a._state.pickList.lines) l.requiredQty], [20, 50]);
        await a.pick('MGS1', 'X1', 5);
        expect(a._state.openOf(0), 15);
        await a._picking.setPickQty(a._state.scans.last.id, 50);
        expect(a._state.scans.last.quantity, 20);
        await a.save();
        expectHeld(20, {'X1': 20}, {11: 20});
      });

      test('while the list is open here, the save is refused; opened again, the scan is marked', () async {
        final a = await open();
        await a.pick('MGS1', 'X1', 40);
        lower(0, 30);
        sl.written.clear();
        expect(
          await refusal(a.save()),
          allOf(contains('or its sales order was lowered'),
              contains('• K\n   In SAP 0 of 30 · Still open 30 · Picked here 40')),
        );
        expect(sl.written, isEmpty);

        final again = await open(again: a);
        expect(again._picking.problemsOf(again._state.scans.single), [ScanProblem.overLine]);
        expect(again._state.overOf(0), 10);
        await again.setLast(30);
        await again.save();
        expectHeld(30, {'X1': 30}, {11: 30});
      });

      test('below what is picked: the other lines are saved, that one stays as SAP has it', () async {
        ((order['DocumentLines'] as List)[1] as _Json)['ItemCode'] = 'K';
        final a = await open();
        await a.pick('MGS1', 'X1', 40);
        await a.save();
        lower(0, 10);
        // The row can't hold 40 of the batch any more.
        ((order['DocumentLines'] as List)[0] as _Json)['BatchNumbers'] = <Object>[];

        final b = await open();
        expect(b._state.pickList.lines.first.overPicked, 30);
        await b.pick('MGS2', 'X2', 7);
        expect((await b.save()).partial, isTrue);
        expectHeld(40, {'X1': 40}, {11: 40});
        expectHeld(7, {'X2': 7}, {12: 7}, line: 1);
        final rows = (order['DocumentLines'] as List).cast<_Json>();
        expect([for (final r in rows) (r['BatchNumbers'] as List).length], [0, 1]);
      });
    });

    test('a line taken off the list meanwhile is named', () async {
      final a = await open();
      await a.pick('MGS1', 'X1', 5);
      (sl.docs['PickLists(8)']!['PickListsLines'] as List).removeAt(0);
      expect(await refusal(a.save()), startsWith('Line 1 is no longer on this pick list in SAP.'));
      expect(sl.written, isEmpty);
    });

    group('after a save without an answer', () {
      // The client itself sends such a save twice.
      test('that SAP did save, the same picks are not added twice', () async {
        final a = await open();
        await a.pick('MGS1', 'X1', 20);
        sl.saves.addAll([_Save.lost, _Save.lost]);
        expect(await refusal(a.save()), isNot('saved'));
        expect(pickLine(0)['PickedQuantity'], 20);
        await a.save();
        expectHeld(20, {'X1': 20}, {11: 20});
        // The next picks are added again.
        await a.opened();
        await a.pick('MGS1', 'X1', 5);
        await a.save();
        expectHeld(25, {'X1': 25}, {11: 25});
      });

      test('that SAP did save, picks changed since are saved as they are now', () async {
        final a = await open();
        await a.pick('MGS1', 'X1', 20);
        sl.saves.addAll([_Save.lost, _Save.lost, _Save.lost, _Save.lost]);
        await refusal(a.save());
        await a.pick('MGS2', 'X2', 7);
        await refusal(a.save());
        expect(pickLine(0)['PickedQuantity'], 27);
        await a.setLast(3);
        await a.save();
        expectHeld(23, {'X1': 20, 'X2': 3}, {11: 20, 12: 3});
      });

      test('that never reached SAP, the picks are added once', () async {
        final a = await open();
        await a.pick('MGS1', 'X1', 20);
        sl.saves.addAll([_Save.unsent, _Save.unsent]);
        await refusal(a.save());
        expect(pickLine(0)['PickedQuantity'], 0);
        await a.save();
        expectHeld(20, {'X1': 20}, {11: 20});
      });

      test('whose repeat SAP refused, the picks are not added twice', () async {
        final a = await open();
        await a.pick('MGS1', 'X1', 20);
        sl.saves.addAll([_Save.lost, _Save.refused]);
        expect(await refusal(a.save()), 'Refused by SAP');
        await a.save();
        expectHeld(20, {'X1': 20}, {11: 20});
      });

      test('and a change by another device, it stops instead of guessing', () async {
        final a = await open(), b = await open();
        await a.pick('MGS1', 'X1', 20);
        sl.saves.addAll([_Save.lost, _Save.lost]);
        await refusal(a.save());
        await b.pick('MGS2', 'X2', 5);
        await b.save();
        sl.written.clear();
        expect(await refusal(a.save()), contains('It is not certain whether that save is in SAP.'));
        expect(sl.written, isEmpty);
        expectHeld(25, {'X1': 20, 'X2': 5}, {11: 20, 12: 5});
      });
    });

    group('resumed after a save without an answer', () {
      List<(String, double)> scans(_Device d) => [for (final p in d._state.scans) (p.batch ?? '', p.quantity)];

      test('that SAP did save, nothing is left to save', () async {
        final a = await open();
        await a.pick('MGS1', 'X1', 20);
        sl.saves.addAll([_Save.lost, _Save.lost]);
        await refusal(a.save());

        final again = await open(again: a);
        expect(scans(again), isEmpty);
        expect((again._state.notice!.code, again._state.notice!.arg('saved')), (NoticeCode.scansInSap, '1'));
        expect(again.kept, isNull);
        await again.pick('MGS1', 'X1', 5);
        await again.save();
        expectHeld(25, {'X1': 25}, {11: 25});
      });

      test('that SAP did save, scans added since are saved with it', () async {
        final a = await open();
        await a.pick('MGS1', 'X1', 20);
        sl.saves.addAll([_Save.lost, _Save.lost]);
        await refusal(a.save());
        await a.pick('MGS2', 'X2', 7);

        final again = await open(again: a);
        expect(scans(again), [('X1', 20), ('X2', 7)]);
        expect(again._state.pickedOf(0), 27);
        await again.save();
        expectHeld(27, {'X1': 20, 'X2': 7}, {11: 20, 12: 7});
      });

      test('that SAP did save, only the scans of other lines are left', () async {
        final a = await open();
        await a.pick('MGS1', 'X1', 20);
        sl.saves.addAll([_Save.lost, _Save.lost]);
        await refusal(a.save());
        await a.enter(1, 'MGS3', 4);

        // Twice: what the first one found out is kept.
        final again = await open(again: await open(again: a));
        expect(scans(again), [('', 4)]);
        expect(again._state.pickedOf(0), 20);
        await again.save();
        expectHeld(20, {'X1': 20}, {11: 20});
        expectHeld(4, {}, {13: 4}, line: 1);
      });

      test('that never reached SAP, the scans are saved once', () async {
        final a = await open();
        await a.pick('MGS1', 'X1', 20);
        sl.saves.addAll([_Save.unsent, _Save.unsent]);
        await refusal(a.save());

        final again = await open(again: a);
        expect(scans(again), [('X1', 20)]);
        expect(again._state.notice!.code, NoticeCode.scansRestored);
        await again.save();
        expectHeld(20, {'X1': 20}, {11: 20});
      });

      for (final landed in [true, false]) {
        test('because the app died, SAP ${landed ? 'has' : 'does not have'} it', () async {
          final a = await open();
          await a.pick('MGS1', 'X1', 20);
          // What the device holds when the save goes out is what is left.
          String? kept;
          sl.onPickSave = () => kept ??= a.kept;
          if (!landed) sl.saves.addAll([_Save.unsent, _Save.unsent]);
          await refusal(a.save());
          sl.onPickSave = null;
          await a.prefs.setString('mwm.pick_draft.v1|||8', kept!);

          final again = await open(again: a);
          expect(scans(again), landed ? isEmpty : [('X1', 20)]);
          if (!landed) await again.save();
          expectHeld(20, {'X1': 20}, {11: 20});
        });
      }

      group('and a change by another device,', () {
        late _Device a;
        setUp(() async {
          a = await open();
          final b = await open();
          await a.pick('MGS1', 'X1', 20);
          sl.saves.addAll([_Save.lost, _Save.lost]);
          await refusal(a.save());
          await b.pick('MGS2', 'X2', 5);
          await b.save();
        });

        test('the picker says they are in SAP', () async {
          final again = await open(again: a);
          expect(again._state.unsure, {0});
          expect(scans(again), [('X1', 20)]);
          again._picking.settleUnsure(inSap: true);
          expect(scans(again), isEmpty);
          expect(again._state.unsure, isEmpty);
          expect(again.kept, isNull);
          await again.pick('MGS1', 'X1', 1);
          await again.save();
          expectHeld(26, {'X1': 21, 'X2': 5}, {11: 21, 12: 5});
        });

        test('the picker says they are not', () async {
          var again = await open(again: a);
          // Not answered yet: asked again.
          again = await open(again: again);
          expect(again._state.unsure, {0});
          again._picking.settleUnsure(inSap: false);
          again = await open(again: again);
          expect(again._state.unsure, isEmpty);
          expect(scans(again), [('X1', 20)]);
          await again.save();
          expectHeld(45, {'X1': 40, 'X2': 5}, {11: 40, 12: 5});
        });

        test('a line without scans is not asked about and stays as SAP has it', () async {
          a._picking.removePick(a._state.scans.single.id);
          await a.enter(1, 'MGS3', 4);
          final again = await open(again: a);
          expect(again._state.unsure, isEmpty);
          await again.save();
          expectHeld(25, {'X1': 20, 'X2': 5}, {11: 20, 12: 5});
          expectHeld(4, {}, {13: 4}, line: 1);
        });
      });
    });

    test('resumed after a save SAP refused, the picks are added to those of another device', () async {
      final a = await open(), b = await open();
      await b.pick('MGS1', 'X1', 5);
      sl.saves.add(_Save.refused);
      await refusal(b.save());
      expect((jsonDecode(b.kept!) as _Json)['unanswered'], isNull);
      await a.pick('MGS1', 'X1', 5);
      await a.save();
      final again = await open(again: b);
      expect(again._state.unsure, isEmpty);
      await again.save();
      expectHeld(10, {'X1': 10}, {11: 10});
    });

    test('after a save SAP refused, the picks are added to those of another device', () async {
      final a = await open(), b = await open();
      await b.pick('MGS1', 'X1', 5);
      sl.saves.add(_Save.refused);
      expect(await refusal(b.save()), 'Refused by SAP');
      await a.pick('MGS1', 'X1', 5);
      await a.save();
      await b.save();
      expectHeld(10, {'X1': 10}, {11: 10});
    });

    group('picks SAP does not describe in full', () {
      setUp(() async {
        final a = await open();
        await a.pick('MGS1', 'X1', 40);
        await a.save();
        sl.written.clear();
      });

      test('are not overwritten with a guess', () async {
        pickLine(0)['DocumentLinesBinAllocations'] = <Object>[];
        final a = await open();
        await a.pick('MGS2', 'X2', 10);
        expect(await refusal(a.save()), contains('all of the 40 already picked of K came from'));
        expect(sl.written, isEmpty);
      });

      test('are not overwritten with a guess for an item without batches either', () async {
        final a = await open();
        await a.enter(1, 'MGS3', 4);
        await a.save();
        pickLine(1)['DocumentLinesBinAllocations'] = <Object>[];
        final b = await open();
        await b.enter(1, 'MGS2', 5);
        sl.written.clear();
        expect(await refusal(b.save()), contains('all of the 4 already picked of P came from'));
        expect(sl.written, isEmpty);
      });

      test('go back as they are when only another line is picked', () async {
        pickLine(0)['DocumentLinesBinAllocations'] = <Object>[];
        final a = await open();
        await a.enter(1, 'MGS3', 4);
        await a.save();
        expectHeld(40, {'X1': 40}, {});
        expectHeld(4, {}, {13: 4}, line: 1);
      });

      test('a bin SAP lists for the open quantity is not taken for a pick', () async {
        (pickLine(0)['DocumentLinesBinAllocations'] as List)
            .add({'BinAbsEntry': 13, 'Quantity': 10, 'SerialAndBatchNumbersBaseLine': -1});
        final a = await open();
        await a.pick('MGS2', 'X2', 10);
        await a.save();
        expectHeld(50, {'X1': 40, 'X2': 10}, {11: 40, 12: 10});
      });
    });

    test('a serial another device saved counts once, wherever it lies', () {
      const now = PickLine(
        lineNum: 0,
        itemCode: 'S',
        binCode: 'MGS1',
        requiredQty: 5,
        pickedQty: 2,
        serials: ['S1', 'S2'],
        pickedByBin: {'MGS1': 2},
        serialsByBin: {
          'MGS1': ['S1', 'S2'],
        },
      );
      final whole = withPicks(now, now.savedPicks,
          const PickInput(lineNum: 0, pickedQty: 2, binCode: 'MGS2', byBin: {'MGS2': 2}, serials: ['S2', 'S3']));
      expect(whole.pickedQty, 3);
      expect(whole.serials, ['S1', 'S2', 'S3']);

      const attempts = PickAttempts(held: {0: []}, sent: [
        {
          0: [
            (bin: 'MGS1', quantity: 1, batch: null, serial: 'S1'),
            (bin: 'MGS2', quantity: 1, batch: null, serial: 'S2'),
          ],
        },
      ]);
      expect(picksBefore(now, attempts), isEmpty);
    });
  });

  group('Stock Transfer from Picklist', () {
    /// A pick list line of row [row] of transfer request [entry], or of a
    /// sales order, with [picks]: (bin, batch, quantity).
    _Json line(int n, int entry, int row, List<(String, String?, num)> picks, {int type = 1250000001}) => {
          'LineNumber': n,
          'BaseObjectType': '$type',
          'OrderEntry': entry,
          'OrderRowID': row,
          'PickedQuantity': picks.fold<num>(0, (s, p) => s + p.$3),
          'ReleasedQuantity': 0,
          'PreviouslyReleasedQuantity': 10,
          'BatchNumbers': [
            for (final (_, batch, qty) in picks)
              if (batch != null) {'BatchNumber': batch, 'Quantity': qty},
          ],
          'SerialNumbers': <Object>[],
          'DocumentLinesBinAllocations': [
            for (final (i, (bin, batch, qty)) in picks.indexed)
              {'BinAbsEntry': _bins[bin], 'Quantity': qty, 'SerialAndBatchNumbersBaseLine': batch == null ? -1 : i},
          ],
        };

    _Json row(int n, String item, num quantity, {num? open, String to = 'FGS', String? destination, bool closed = false}) => {
          'LineNum': n,
          'ItemCode': item,
          'Quantity': quantity,
          'RemainingOpenQuantity': open ?? quantity,
          'FromWarehouseCode': 'MGS',
          'WarehouseCode': to,
          'LineStatus': closed ? 'bost_Close' : 'bost_Open',
          'U_dWhsCode': ?destination,
        };

    /// [lists]: pick list number -> its lines; [requests]: DocEntry -> type
    /// and rows. Request 9 has number 90.
    Future<(_FakeSl, SlPickedTransferRepository)> company(
        Map<int, List<_Json>> lists, Map<int, (String?, List<_Json>)> requests,
        {bool withType = false}) async {
      final raws = [for (final e in lists.entries) {'Absoluteentry': e.key, 'PickListsLines': e.value}];
      final sl = _FakeSl({
        'PickLists': {'value': raws},
        for (final l in raws) 'PickLists(${l['Absoluteentry']})': l,
        if (withType)
          'UserFieldsMD': {
            'value': [
              {'TableName': 'OWTQ', 'Name': 'stType'},
            ],
          },
        for (final MapEntry(key: entry, value: (type, rows)) in requests.entries)
          'InventoryTransferRequests($entry)': {
            'DocEntry': entry,
            'DocNum': entry * 10,
            'FromWarehouse': 'MGS',
            'ToWarehouse': rows.first['WarehouseCode'],
            'U_stType': type,
            'StockTransferLines': rows,
          },
        'Orders(5)': {
          'DocEntry': 5,
          'DocNum': 50,
          'CardCode': 'C1',
          'CardName': 'Customer',
          'DocumentLines': [
            {'LineNum': 0, 'ItemCode': 'P', 'WarehouseCode': 'MGS', 'Quantity': 5, 'RemainingOpenQuantity': 5},
          ],
        },
      });
      final session = await sl.open();
      return (sl, SlPickedTransferRepository(session, await _activity(), SlInventoryRepository(session)));
    }

    List<_Json> linesOf(_Json doc) => (doc['StockTransferLines'] as List).cast<_Json>();

    test('lists the pick lists with something picked for a request and not transferred', () async {
      final (_, repo) = await company({
        1: [line(0, 9, 0, [('MGS1', 'X1', 4)])],
        // Nothing picked yet.
        2: [line(0, 9, 0, [])],
        // Of a list that also holds a sales order, only the request's lines.
        3: [
          line(0, 5, 0, [('MGS1', null, 5)], type: 17),
          line(1, 9, 1, [('MGS1', null, 2), ('MGS2', null, 1)]),
        ],
        4: [line(0, 5, 0, [('MGS1', null, 5)], type: 17)],
        // Row 2 is transferred in full, though SAP still shows it as picked;
        // row 3 was closed.
        5: [line(0, 9, 2, [('MGS1', 'X1', 6)])],
        6: [line(0, 9, 3, [('MGS1', 'X1', 6)])],
        // Row 4 has less open than is picked.
        7: [line(0, 9, 4, [('MGS1', 'X1', 6)])],
      }, {
        9: (
          null,
          [
            row(0, 'K', 10),
            row(1, 'P', 5),
            row(2, 'K', 6, open: 0),
            row(3, 'K', 6, closed: true),
            row(4, 'K', 6, open: 2),
          ]
        ),
      });
      expect([
        for (final p in await repo.transferable())
          (p.absEntry, p.source, p.title, [for (final l in p.lines) (l.itemCode, l.toTransfer)].join()),
      ], [
        (1, (SapObject.transferRequest, 90), 'MGS → FGS', '(K, 4.0)'),
        (3, (SapObject.transferRequest, 90), 'MGS → FGS', '(P, 3.0)'),
        (7, (SapObject.transferRequest, 90), 'MGS → FGS', '(K, 2.0)'),
      ]);
    });

    test('posts the scanned batches, source and target bins, based on the request', () async {
      final (sl, repo) = await company({
        8: [
          line(0, 9, 3, [('MGS1', 'X1', 3), ('MGS2', 'X2', 4)]),
          line(1, 9, 5, [('MGS3', null, 5)]),
        ],
      }, {
        9: (null, [row(3, 'K', 10), row(5, 'P', 6)]),
      });
      await repo.postTransfer(
        8,
        const [
          PickedTransferInput(lineNum: 0, quantity: 2, fromBin: 'MGS1', toBin: 'FGS1', batch: 'X1'),
          PickedTransferInput(lineNum: 1, quantity: 5, fromBin: 'MGS3', toBin: 'FGS1'),
          PickedTransferInput(lineNum: 0, quantity: 4, fromBin: 'MGS2', toBin: 'FGS2', batch: 'X2'),
          PickedTransferInput(lineNum: 0, quantity: 1, fromBin: 'MGS1', toBin: 'FGS2', batch: 'X1'),
        ],
        user: 'test',
        // What the request rows have open, which is sure to go down.
        onSend: (open) async => expect((open[0], open[1], sl.written.length), (10, 6, 0)),
      );

      final posted = sl.written.single;
      expect((posted.path, posted.body['Comments']), ('StockTransfers', 'MWM · Pick list 8 · Request 90'));
      expect((posted.body['FromWarehouse'], posted.body['ToWarehouse']), ('MGS', 'FGS'));
      final [k, p] = linesOf(posted.body);
      expect((k['BaseType'], k['BaseEntry'], k['BaseLine'], k['Quantity']), ('InventoryTransferRequest', 9, 3, 7));
      expect(k['BatchNumbers'], [
        {'BatchNumber': 'X1', 'Quantity': 3},
        {'BatchNumber': 'X2', 'Quantity': 4},
      ]);
      const from = 'batFromWarehouse', to = 'batToWarehouse';
      List<(Object?, Object?, Object?, Object?)> bins(_Json line) => [
            for (final b in (line['StockTransferLinesBinAllocations'] as List).cast<_Json>())
              (b['BinActionType'], b['BinAbsEntry'], b['Quantity'], b['SerialAndBatchNumbersBaseLine']),
          ];
      expect(bins(k), [(from, 11, 3, 0), (from, 12, 4, 1), (to, 21, 2, 0), (to, 22, 1, 0), (to, 22, 4, 1)]);
      expect((p['BaseEntry'], p['BaseLine'], p['Quantity']), (9, 5, 5));
      expect(bins(p), [(from, 13, 5, -1), (to, 21, 5, -1)]);
    });

    test('what is no longer picked in SAP is refused before anything is sent', () async {
      final (sl, repo) = await company({
        8: [
          line(0, 9, 0, [('MGS1', 'X1', 3), ('MGS2', 'X2', 4)]),
          line(1, 5, 0, [('MGS1', null, 5)], type: 17),
        ],
      }, {
        9: (null, [row(0, 'K', 10)]),
      });
      Future<String> refusal(List<PickedTransferInput> rows) async {
        try {
          await repo.postTransfer(8, rows, user: 'test', onSend: (_) async => fail('nothing is sent'));
        } on SapException catch (e) {
          expect(e.failure, isNull);
          return e.message;
        }
        fail('posted');
      }

      expect(
          await refusal(const [
            PickedTransferInput(lineNum: 0, quantity: 2, fromBin: 'MGS1', batch: 'X1'),
            PickedTransferInput(lineNum: 0, quantity: 2, fromBin: 'MGS1', batch: 'X1'),
            PickedTransferInput(lineNum: 0, quantity: 1, fromBin: 'MGS1', batch: 'X2'),
            PickedTransferInput(lineNum: 0, quantity: 1, fromBin: 'MGS2', batch: 'X2'),
          ]),
          allOf(contains('K · X1\n   Bin MGS1 · Picked 3 · Scanned 4'), contains('K · X2\n   Bin MGS1 · Picked 0 · Scanned 1'),
              isNot(contains('MGS2')), contains('Nothing was saved')));
      // A line of the sales order is never transferred.
      expect(await refusal(const [PickedTransferInput(lineNum: 1, quantity: 1, fromBin: 'MGS1')]), contains('Pick list 8'));
      expect(sl.written, isEmpty);
    });

    const both = [
      PickedTransferInput(lineNum: 0, quantity: 4, fromBin: 'MGS1', toBin: 'FGS1', batch: 'X1'),
      PickedTransferInput(lineNum: 1, quantity: 3, fromBin: 'MGS2', toBin: 'FGS2'),
    ];
    final twoRequests = {
      8: [
        line(0, 9, 0, [('MGS1', 'X1', 4)]),
        line(1, 10, 0, [('MGS2', null, 3)]),
      ],
    };

    test('two requests on one pick list go on one transfer, each line based on its own', () async {
      final (sl, repo) = await company(twoRequests, {
        9: ('I', [row(0, 'K', 4)]),
        10: ('I', [row(0, 'P', 3)]),
      }, withType: true);
      await repo.postTransfer(8, both, user: 'test');
      final body = sl.written.single.body;
      expect((body['U_stType'], body['Comments']), ('I', 'MWM · Pick list 8 · Request 90, 100'));
      expect([for (final l in linesOf(body)) (l['BaseEntry'], l['BaseLine'], l['ItemCode'], l['Quantity'])],
          [(9, 0, 'K', 4), (10, 0, 'P', 3)]);
    });

    test('requests of different transfer types are transferred one after the other', () async {
      final (sl, repo) = await company(twoRequests, {
        9: ('B', [row(0, 'K', 4, destination: 'DE1')]),
        10: ('I', [row(0, 'P', 3)]),
      }, withType: true);
      await expectLater(
          repo.postTransfer(8, both, user: 'test', onSend: (_) async => fail('nothing is sent')),
          throwsA(isA<SapException>()
              .having((e) => e.message, 'message', contains('Transfer the items of one request first'))));
      expect(sl.written, isEmpty);

      // The one through the transit warehouse, with its onward request.
      await repo.postTransfer(8, [both.first], user: 'test');
      expect([for (final w in sl.written) w.path], [r'$batch StockTransfers', r'$batch InventoryTransferRequests']);
      final [transfer, onward] = [for (final w in sl.written) w.body];
      expect((transfer['U_stType'], linesOf(transfer).single['BaseEntry']), ('B', 9));
      expect((onward['U_stType'], onward['FromWarehouse'], onward['ToWarehouse']), ('T', 'FGS', 'DE1'));
      expect(linesOf(onward).single['BatchNumbers'], [
        {'BatchNumber': 'X1', 'Quantity': 4},
      ]);
      sl.written.clear();
      await repo.postTransfer(8, [both.last], user: 'test');
      expect((sl.written.single.path, sl.written.single.body['U_stType']), ('StockTransfers', 'I'));
    });
  });

  test('more than SAP has open by now is refused before anything is sent', () async {
    final sl = _FakeSl({
      'PurchaseOrders(5)': {
        'DocEntry': 5,
        'DocNum': 50,
        'CardCode': 'V1',
        'DocumentLines': [
          {'LineNum': 0, 'ItemCode': 'P', 'Quantity': 10, 'RemainingOpenQuantity': 2, 'WarehouseCode': 'MGS'},
        ],
      },
      'PickLists(8)': {
        'Absoluteentry': 8,
        'PickListsLines': [
          {
            'LineNumber': 0,
            'BaseObjectType': '1250000001',
            'OrderEntry': 9,
            'OrderRowID': 0,
            'PickedQuantity': 10,
            'DocumentLinesBinAllocations': [
              {'BinAbsEntry': 11, 'Quantity': 10, 'SerialAndBatchNumbersBaseLine': -1},
            ],
          },
        ],
      },
      'InventoryTransferRequests(9)': {
        'DocEntry': 9,
        'DocNum': 90,
        'FromWarehouse': 'MGS',
        'ToWarehouse': 'FGS',
        'StockTransferLines': [
          {
            'LineNum': 0,
            'ItemCode': 'P',
            'Quantity': 10,
            'RemainingOpenQuantity': 2,
            'FromWarehouseCode': 'MGS',
            'WarehouseCode': 'FGS',
          },
        ],
      },
    });
    final session = await sl.open();
    final inventory = SlInventoryRepository(session);
    Matcher refused(String doc) => throwsA(isA<SapException>()
        .having((e) => e.message, 'message', startsWith('$doc line 1 (P) has only 2 open, not 3.'))
        // So that the scans are not taken for a posting SAP never answered.
        .having((e) => e.failure, 'failure', isNull));
    await expectLater(
        SlPurchaseOrderRepository(session, await _activity(), inventory).postReceipt(
            5, const LocationRef('MGS', 'MGS1'), const [
          ReceiptLineInput(lineNum: 0, quantity: 2),
          ReceiptLineInput(lineNum: 0, quantity: 1),
        ], user: 'test', onSend: (_) async => fail('nothing is sent')),
        refused('PO 50'));
    await expectLater(
        SlPickedTransferRepository(session, await _activity(), inventory).postTransfer(8, const [
          PickedTransferInput(lineNum: 0, quantity: 2, fromBin: 'MGS1', toBin: 'FGS1'),
          PickedTransferInput(lineNum: 0, quantity: 1, fromBin: 'MGS1', toBin: 'FGS1'),
        ], user: 'test', onSend: (_) async => fail('nothing is sent')),
        refused('Pick list 8'));
    expect(sl.written, isEmpty);
  });

  group('Inventory Count', () {
    _Json line(int n, String item, {double? counted, Map<String, double> batches = const {}, List<String> serials = const [], String bin = 'MGS1'}) => {
          'LineNumber': n,
          'ItemCode': item,
          'WarehouseCode': 'MGS',
          'BinEntry': _bins[bin],
          'InWarehouseQuantity': 10,
          'Counted': counted == null ? 'tNO' : 'tYES',
          'CountedQuantity': counted ?? 0,
          'InventoryCountingBatchNumbers': [
            for (final b in batches.entries) {'BatchNumber': b.key, 'Quantity': b.value, 'Notes': null},
          ],
          'InventoryCountingSerialNumbers': [for (final s in serials) {'InternalSerialNumber': s, 'Quantity': 1}],
        };

    Future<(_FakeSl, SlCountingRepository)> open(List<_Json> lines) async {
      final sl = _FakeSl({
        'InventoryCountings(3)': {'DocumentEntry': 3, 'DocumentNumber': 30, 'InventoryCountingLines': lines},
      });
      final session = await sl.open();
      return (sl, SlCountingRepository(session, await _activity(), SlInventoryRepository(session)));
    }

    test('counting the last bin only updates the document: nothing is posted or closed', () async {
      final (sl, repo) = await open([line(1, 'P', counted: 4), line(2, 'K')]);
      await repo.saveBinCount(3, 'MGS1', const [
        CountInput(lineNum: 1, itemCode: 'P', quantity: 4),
        CountInput(lineNum: 2, itemCode: 'K', quantity: 5, batches: {'X1': 5}),
      ]);
      expect(sl.written.map((w) => w.path).toSet(), {'InventoryCountings(3)'});
      expect(sl.written.expand((w) => w.body.keys).toSet(), {'InventoryCountingLines'});
      final after = await repo.counting(3);
      expect((after.lines.every((l) => l.isCounted), after.completed), (true, false));
    });

    test('sends the quantity of each batch, and a new line for an item not listed', () async {
      final (sl, repo) = await open([line(1, 'K'), line(2, 'P')]);
      await repo.saveBinCount(3, 'MGS1', [
        CountInput(
            lineNum: 1, itemCode: 'K', quantity: 5, batches: {'X1': 2, 'X2': 3}, expiry: {'X2': DateTime(2027, 5, 1)}),
        const CountInput(lineNum: 2, itemCode: 'P', quantity: 0),
        const CountInput(itemCode: 'K', quantity: 1, batches: {'X9': 1}),
      ]);

      // The new line gets its batches once SAP has numbered it.
      final [sent, details] = sl.written;
      expect((sent.replace, details.replace), (false, false));
      expect(sent.body['InventoryCountingLines'], [
        {
          'LineNumber': 1,
          'CountedQuantity': 5,
          'Counted': 'tYES',
          'InventoryCountingBatchNumbers': [
            {'BatchNumber': 'X1', 'Quantity': 2, 'BaseLineNumber': 1},
            {'BatchNumber': 'X2', 'Quantity': 3, 'ExpiryDate': '2027-05-01', 'BaseLineNumber': 1},
          ],
        },
        {'LineNumber': 2, 'CountedQuantity': 0, 'Counted': 'tYES'},
        {
          'ItemCode': 'K',
          'WarehouseCode': 'MGS',
          'BinEntry': 11,
          'CountedQuantity': 1,
          'Counted': 'tYES',
        },
      ]);
      expect(details.body['InventoryCountingLines'], [
        {
          'LineNumber': 3,
          'CountedQuantity': 1,
          'Counted': 'tYES',
          'InventoryCountingBatchNumbers': [
            {'BatchNumber': 'X9', 'Quantity': 1, 'BaseLineNumber': 3},
          ],
        },
      ]);
      final lines = (await repo.counting(3)).lines;
      expect([lines.first.batches, lines.last.batches], [{'X1': 2, 'X2': 3}, {'X9': 1}]);
    });

    test('serials name their line and are read back', () async {
      final (sl, repo) = await open([line(1, 'P'), line(2, 'S')]);
      await repo.saveBinCount(3, 'MGS1', const [
        CountInput(lineNum: 1, itemCode: 'P', quantity: 1),
        CountInput(lineNum: 2, itemCode: 'S', quantity: 2, serials: ['A1', 'A2']),
      ]);
      expect((sl.written.single.body['InventoryCountingLines'] as List).last['InventoryCountingSerialNumbers'], [
        {'InternalSerialNumber': 'A1', 'Quantity': 1, 'BaseLineNumber': 2},
        {'InternalSerialNumber': 'A2', 'Quantity': 1, 'BaseLineNumber': 2},
      ]);
      expect((await repo.counting(3)).lines.last.serials, ['A1', 'A2']);
    });

    test('batches or serials SAP drops with a 204 are reported; saving again completes the count', () async {
      final (sl, repo) = await open([line(1, 'K'), line(2, 'S')]);
      const counts = [
        CountInput(lineNum: 1, itemCode: 'K', quantity: 5, batches: {'X1': 5}),
        CountInput(lineNum: 2, itemCode: 'S', quantity: 1, serials: ['A1']),
        CountInput(itemCode: 'P', quantity: 4),
      ];
      sl.dropDetails = true;
      await expectLater(
        repo.saveBinCount(3, 'MGS1', counts),
        throwsA(isA<SapException>().having((e) => e.message, 'message', contains('did not store the new count of K, S as sent'))),
      );
      sl.dropDetails = false;
      await repo.saveBinCount(3, 'MGS1', counts, retry: true);
      final lines = (await repo.counting(3)).lines;
      // P, not listed, has one line although it was saved twice.
      expect([for (final l in lines) (l.itemCode, l.countedQty)], [('K', 5), ('S', 1), ('P', 4)]);
      expect([lines[0].batches, lines[1].serials], [{'X1': 5}, ['A1']]);
    });

    test('the list shows the same counted bins as the opened document', () async {
      final sl = _FakeSl({
        for (var n = 1; n <= 21; n++)
          'InventoryCountings($n)': {
            'DocumentEntry': n,
            'DocumentNumber': n,
            'DocumentStatus': 'cdsOpen',
            'InventoryCountingLines': [line(1, 'K', counted: 1), if (n == 2) line(2, 'P', bin: 'MGS2')],
          },
      });
      final session = await sl.open();
      final repo = SlCountingRepository(session, await _activity(), SlInventoryRepository(session));
      final list = await repo.countings();
      expect([for (final c in list) c.docNum], [for (var n = 21; n >= 1; n--) n]);
      (int, int, int, String) card(InventoryCounting c) =>
          (c.countedBins.length, c.bins.length, c.lines.length, c.warehouseCode);
      expect(card(list.last), (1, 1, 1, 'MGS'));
      expect(card(list[19]), (1, 2, 2, 'MGS'));
      expect(card(list[19]), card(await repo.counting(2)));
      // 21 documents in two round trips.
      expect(sl.batches, 2);
    });

    test('a line not sent stays not counted; a count taken back loses its batches', () async {
      final (sl, repo) = await open([line(1, 'K', counted: 5, batches: {'X1': 5}), line(2, 'P', counted: 0), line(3, 'S')]);
      await repo.saveBinCount(3, 'MGS1', const [
        CountInput(lineNum: 1, itemCode: 'K', quantity: null),
        CountInput(lineNum: 2, itemCode: 'P', quantity: null),
      ]);
      final sent = (sl.written.single.body['InventoryCountingLines'] as List).cast<_Json>();
      expect([for (final l in sent) (l['LineNumber'], l['Counted'], l['CountedQuantity'])],
          [(1, 'tNO', 0), (2, 'tNO', 0), (3, null, null)]);
      final after = await repo.counting(3);
      expect([for (final l in after.lines) l.countedQty], [null, null, null]);
      expect(after.lines.first.batches, isEmpty);
    });

    test('with only an item not listed, the bin tells the warehouse', () async {
      final (sl, repo) = await open([
        {...line(1, 'P', bin: 'FGS1'), 'WarehouseCode': 'FGS'},
        line(2, 'P'),
      ]);
      await repo.saveBinCount(3, 'MGS1', const [CountInput(itemCode: 'K', quantity: 1, batches: {'X1': 1})]);
      final added = (sl.written.first.body['InventoryCountingLines'] as List).single;
      expect((added['WarehouseCode'], added['BinEntry']), ('MGS', 11));
      expect((await repo.counting(3)).countedBins, isEmpty);
    });

    test('a count SAP holds without its batch gets it when scanned again', () async {
      final (sl, repo) = await open([line(1, 'K', counted: 290), line(2, 'P')]);
      await repo.saveBinCount(3, 'MGS1', const [
        CountInput(lineNum: 1, itemCode: 'K', quantity: 290, batches: {'X1': 290}),
      ]);
      expect(sl.written.single.replace, isFalse);
      expect((await repo.counting(3)).lines.first.batches, {'X1': 290});
    });

    test('a quantity SAP rounds is not reported as lost', () async {
      final (sl, repo) = await open([line(1, 'K')]);
      sl.rounds = true;
      await repo.saveBinCount(3, 'MGS1', const [
        CountInput(lineNum: 1, itemCode: 'K', quantity: 1.234, batches: {'X1': 1.234}),
      ]);
      expect((await repo.counting(3)).lines.single.batches, {'X1': 1.23});
    });

    test('saved again unchanged, the batches SAP holds are not sent a second time', () async {
      final (sl, repo) = await open([line(1, 'K', counted: 5, batches: {'X1': 5}), line(2, 'P')]);
      await repo.saveBinCount(3, 'MGS1', const [
        CountInput(lineNum: 1, itemCode: 'K', quantity: 5, batches: {'X1': 5}),
      ]);
      expect(sl.written.single.replace, isFalse);
      expect(sl.written.single.body['InventoryCountingLines'], [
        {'LineNumber': 1, 'CountedQuantity': 5, 'Counted': 'tYES'},
      ]);
    });

    test('counted again with other batches, they are replaced and the other lines kept', () async {
      final (sl, repo) = await open([
        line(1, 'K', counted: 5, batches: {'X1': 5}),
        line(2, 'K', counted: 4, batches: {'X7': 4}, bin: 'MGS2'),
        line(3, 'P'),
      ]);
      await repo.saveBinCount(3, 'MGS1', const [
        CountInput(lineNum: 1, itemCode: 'K', quantity: 3, batches: {'X2': 3}),
      ]);

      expect(sl.written.single.replace, isTrue);
      expect(sl.written.single.body['InventoryCountingLines'], [
        {
          'LineNumber': 1,
          'CountedQuantity': 3,
          'Counted': 'tYES',
          'InventoryCountingBatchNumbers': [
            {'BatchNumber': 'X2', 'Quantity': 3, 'BaseLineNumber': 1},
          ],
          'InventoryCountingSerialNumbers': <Object>[],
        },
        {
          'LineNumber': 2,
          'CountedQuantity': 4,
          'Counted': 'tYES',
          'InventoryCountingBatchNumbers': [
            {'BaseLineNumber': 2, 'BatchNumber': 'X7', 'Quantity': 4},
          ],
          'InventoryCountingSerialNumbers': <Object>[],
        },
        {'LineNumber': 3, 'InventoryCountingBatchNumbers': <Object>[], 'InventoryCountingSerialNumbers': <Object>[]},
      ]);
    });

    test('a bin counted meanwhile is not overwritten, unless a failed save is repeated', () async {
      final (sl, repo) = await open([
        line(1, 'K', counted: 5, batches: {'X1': 5}),
        line(2, 'P', counted: 0),
        line(3, 'P', bin: 'MGS2'),
      ]);
      const counts = [CountInput(lineNum: 1, itemCode: 'K', quantity: 3, batches: {'X1': 3})];
      await expectLater(repo.saveBinCount(3, 'MGS1', counts), throwsA(isA<BinCountedException>()));
      expect(sl.written, isEmpty);
      // The other bins of the document are counted as before.
      await repo.saveBinCount(3, 'MGS2', const [CountInput(lineNum: 3, itemCode: 'P', quantity: 1)]);
      expect(sl.written.length, 1);
      await repo.saveBinCount(3, 'MGS1', counts, retry: true);
      expect((await repo.counting(3)).lines.first.countedQty, 3);
    });

    test('a bin set to zero in SAP is counted again; batches left there are replaced', () async {
      final (sl, repo) = await open([line(1, 'K', counted: 0, batches: {'X1': 5}), line(2, 'P', counted: 0)]);
      expect(((await repo.counting(3)).isLocked('MGS1'), (await repo.counting(3)).isZero('MGS1')), (false, true));
      await repo.saveBinCount(3, 'MGS1', const [
        CountInput(lineNum: 1, itemCode: 'K', quantity: 3, batches: {'X2': 3}),
        CountInput(lineNum: 2, itemCode: 'P', quantity: null),
      ]);
      expect(sl.written.single.replace, isTrue);
      final lines = (await repo.counting(3)).lines;
      expect([for (final l in lines) (l.countedQty, l.batches.toString())], [(3, '{X2: 3.0}'), (null, '{}')]);
    });

    test('a recount SAP did not store as sent is reported', () async {
      final (sl, repo) = await open([line(1, 'K', counted: 5, batches: {'X1': 5}), line(2, 'P')]);
      sl.ignorePatch = true;
      await expectLater(
        repo.saveBinCount(3, 'MGS1', const [
          CountInput(lineNum: 1, itemCode: 'K', quantity: 3, batches: {'X2': 3}),
        ]),
        throwsA(isA<SapException>().having((e) => e.message, 'message', contains('did not store the new count of K'))),
      );
    });
  });
}
