import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/repositories/document_repositories.dart';
import 'package:mwm_app/shared/repositories/service_layer/local_activity_repository.dart';
import 'package:mwm_app/shared/repositories/service_layer/service_layer_client.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_document_repositories.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_inventory_repository.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef _Json = Map<String, dynamic>;

/// Bins of the fake company: MGS1–MGS3 in MGS, FGS1–FGS2 in FGS.
const _bins = {'MGS1': 11, 'MGS2': 12, 'MGS3': 13, 'FGS1': 21, 'FGS2': 22};

/// Items: K is batch-managed, P is not.
_Json _item(String code) => {
      'ItemCode': code,
      'ItemName': code,
      'ManageBatchNumbers': code == 'K' ? 'tYES' : 'tNO',
      'ManageSerialNumbers': 'tNO',
      'InventoryItem': 'tYES',
      'Valid': 'tYES',
    };

/// A fake Service Layer holding [docs] (path -> document). Records what is
/// written; a PATCH of a counting is stored as SAP is expected to store it.
class _FakeSl {
  _FakeSl(this.docs);
  final Map<String, _Json> docs;
  final written = <({String path, _Json body, bool replace})>[];

  /// Whether a PATCH is lost on the way, for the read-back check.
  bool ignorePatch = false;
  late final HttpServer _server;

  Future<SlSession> open() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => _server.close(force: true));
    _server.listen(_handle);
    final client = ServiceLayerClient(baseUrl: 'http://${_server.address.host}:${_server.port}/b1s/v1');
    await client.login(companyDb: 'SBODEMO', user: 'u', password: 'p');
    return SlSession.open(client, companyDb: 'SBODEMO');
  }

  Future<void> _handle(HttpRequest req) async {
    final path = req.uri.path.replaceFirst('/b1s/v1/', '');
    final body = await utf8.decoder.bind(req).join();
    final filter = req.uri.queryParameters[r'$filter'] ?? '';
    Object reply = {'value': <Object>[]};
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
      reply = {'value': [for (final c in ['K', 'P']) if (filter.contains("'$c'")) _item(c)]};
    } else if (path.startsWith("Items('")) {
      reply = _item(path.substring(7, 8));
    } else if (docs[path] case final doc? when req.method == 'GET') {
      reply = doc;
    } else if (req.method == 'PATCH') {
      final patch = jsonDecode(body) as _Json;
      final replace = req.headers.value('B1S-ReplaceCollectionsOnPatch') == 'true';
      written.add((path: path, body: patch, replace: replace));
      if (!ignorePatch) _store(docs[path]!, patch, replace);
      req.response.statusCode = 204;
      return req.response.close().then((_) {});
    } else if (req.method == 'POST') {
      written.add((path: path, body: jsonDecode(body) as _Json, replace: false));
      reply = {'DocEntry': 1, 'DocNum': 7};
    }
    req.response.headers.contentType = ContentType.json;
    req.response.write(jsonEncode(reply));
    await req.response.close();
  }

  static void _store(_Json doc, _Json patch, bool replace) {
    final lines = (doc['InventoryCountingLines'] as List).cast<_Json>();
    for (final l in (patch['InventoryCountingLines'] as List).cast<_Json>()) {
      final at = lines.where((x) => x['LineNumber'] == l['LineNumber']).firstOrNull;
      at == null ? lines.add({...l, 'LineNumber': lines.length + 1}) : at.addAll(l);
    }
  }
}

Future<LocalActivityRepository> _activity() async {
  SharedPreferences.setMockInitialValues({});
  return LocalActivityRepository(await SharedPreferences.getInstance(), companyDb: 'test');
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

  test('Transfer from Request: the scanned batches, source and target bins', () async {
    final sl = _FakeSl({
      'InventoryTransferRequests(9)': {
        'DocEntry': 9,
        'DocNum': 90,
        'FromWarehouse': 'MGS',
        'ToWarehouse': 'FGS',
        'StockTransferLines': [
          {'LineNum': 0, 'ItemCode': 'K', 'Quantity': 10, 'RemainingOpenInventoryQuantity': 10},
          {'LineNum': 1, 'ItemCode': 'P', 'Quantity': 5, 'RemainingOpenInventoryQuantity': 5},
        ],
      },
    });
    final session = await sl.open();
    await SlTransferRequestRepository(session, await _activity(), SlInventoryRepository(session)).transferFromRequest(
      9,
      'FGS1',
      const [
        RequestTransferInput(lineNum: 0, quantity: 2, fromBin: 'MGS1', toBin: 'FGS1', batch: 'X1'),
        RequestTransferInput(lineNum: 1, quantity: 5, fromBin: 'MGS3'),
        RequestTransferInput(lineNum: 0, quantity: 4, fromBin: 'MGS2', toBin: 'FGS2', batch: 'X2'),
        RequestTransferInput(lineNum: 0, quantity: 1, fromBin: 'MGS1', toBin: 'FGS2', batch: 'X1'),
      ],
      user: 'test',
    );

    final [k, p] = (sl.written.single.body['StockTransferLines'] as List).cast<_Json>();
    expect((k['BaseLine'], k['Quantity']), (0, 7));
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
    // Without a bin of its own a row goes to the transfer's destination.
    expect((p['BaseLine'], p['Quantity']), (1, 5));
    expect(bins(p), [(from, 13, 5, -1), (to, 21, 5, -1)]);
  });

  group('Inventory Count', () {
    _Json line(int n, String item, {double? counted, Map<String, double> batches = const {}, String bin = 'MGS1'}) => {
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
          'InventoryCountingSerialNumbers': <Object>[],
        };

    Future<(_FakeSl, SlCountingRepository)> open(List<_Json> lines) async {
      final sl = _FakeSl({
        'InventoryCountings(3)': {'DocumentEntry': 3, 'DocumentNumber': 30, 'InventoryCountingLines': lines},
      });
      final session = await sl.open();
      return (sl, SlCountingRepository(session, await _activity(), SlInventoryRepository(session)));
    }

    test('sends the quantity of each batch, and a new line for an item not listed', () async {
      final (sl, repo) = await open([line(1, 'K'), line(2, 'P')]);
      await repo.saveBinCount(3, 'MGS1', [
        CountInput(
            lineNum: 1, itemCode: 'K', quantity: 5, batches: {'X1': 2, 'X2': 3}, expiry: {'X2': DateTime(2027, 5, 1)}),
        const CountInput(lineNum: 2, itemCode: 'P', quantity: 0),
        const CountInput(itemCode: 'K', quantity: 1, batches: {'X9': 1}),
      ]);

      final sent = sl.written.single;
      expect(sent.replace, isFalse);
      expect(sent.body['InventoryCountingLines'], [
        {
          'LineNumber': 1,
          'CountedQuantity': 5,
          'Counted': 'tYES',
          'InventoryCountingBatchNumbers': [
            {'BatchNumber': 'X1', 'Quantity': 2},
            {'BatchNumber': 'X2', 'Quantity': 3, 'ExpiryDate': '2027-05-01'},
          ],
        },
        {'LineNumber': 2, 'CountedQuantity': 0, 'Counted': 'tYES'},
        {
          'ItemCode': 'K',
          'WarehouseCode': 'MGS',
          'BinEntry': 11,
          'CountedQuantity': 1,
          'Counted': 'tYES',
          'InventoryCountingBatchNumbers': [
            {'BatchNumber': 'X9', 'Quantity': 1},
          ],
        },
      ]);
      expect((await repo.counting(3)).lines.first.batches, {'X1': 2, 'X2': 3});
    });

    test('saved again unchanged, the batches SAP holds are not sent a second time', () async {
      final (sl, repo) = await open([line(1, 'K', counted: 5, batches: {'X1': 5})]);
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
        line(3, 'P', bin: 'MGS3'),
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
            {'BatchNumber': 'X2', 'Quantity': 3},
          ],
          'InventoryCountingSerialNumbers': <Object>[],
        },
        {
          'LineNumber': 2,
          'CountedQuantity': 4,
          'Counted': 'tYES',
          'InventoryCountingBatchNumbers': [
            {'BatchNumber': 'X7', 'Quantity': 4},
          ],
          'InventoryCountingSerialNumbers': <Object>[],
        },
        {'LineNumber': 3, 'InventoryCountingBatchNumbers': <Object>[], 'InventoryCountingSerialNumbers': <Object>[]},
      ]);
    });

    test('a recount SAP did not store as sent is reported', () async {
      final (sl, repo) = await open([line(1, 'K', counted: 5, batches: {'X1': 5})]);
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
