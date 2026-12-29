import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/core/scanner/scan_notice.dart';
import 'package:mwm_app/core/utilities/sap_trace.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/item.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/scan_resolution.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/repositories/document_repositories.dart';
import 'package:mwm_app/shared/repositories/inventory_repository.dart';
import 'package:mwm_app/shared/repositories/providers.dart';
import 'package:mwm_app/shared/repositories/service_layer/local_activity_repository.dart';
import 'package:mwm_app/shared/repositories/service_layer/service_layer_client.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_document_repositories.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_inventory_repository.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_posting.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_session.dart';
import 'package:mwm_app/shared/state/settings_controller.dart';
import 'package:mwm_app/shared/transaction/tx_session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

// A document SAP saves without its answer arriving must not be posted a
// second time (client log of 2026-12-28: 28 calls dropped in one day).

/// What becomes of a document sent to SAP.
enum _Reply {
  ok,

  /// SAP saves it, but the answer is lost.
  lost,

  /// It never reaches SAP.
  unsent,

  /// It reaches SAP, which saves it only when asked again later.
  late,

  /// SAP says no.
  refused,
}

/// A Service Layer that keeps the documents posted to it.
class _FakeSl {
  /// Documents per entity set, in the order they were saved.
  final saved = <String, List<Json>>{};

  /// How the next postings go; [_Reply.ok] once empty.
  final replies = <_Reply>[];

  /// No call is answered after the next posting.
  bool offlineAfterPost = false;
  bool offline = false;

  /// Whether SAP refuses to list documents.
  bool refuseLists = false;

  /// Postings that reached the server.
  int posts = 0;

  /// Lookups of documents saved after a given one.
  int lookups = 0;
  (String, Json)? _late;
  int _lastEntry = 40;
  late final HttpServer server;

  /// Pick list 1 with sales orders of the customers C1 and, when [both], C2.
  bool both = false;

  Future<SlSession> open() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen(_handle);
    final client = ServiceLayerClient(
        baseUrl: 'http://${server.address.host}:${server.port}/b1s/v1', retryDelay: Duration.zero);
    await client.login(companyDb: 'SBODEMO', user: 'u', password: 'p');
    return SlSession.open(client, companyDb: 'SBODEMO');
  }

  /// Saves [doc] as SAP does, and returns it with its numbers.
  Json save(String entity, Json doc) {
    final entry = ++_lastEntry;
    final out = {...doc, 'DocEntry': entry, 'DocNum': 1000 + entry};
    saved.putIfAbsent(entity, () => []).add(out);
    return out;
  }

  /// SAP finishes the posting it was still working on.
  void finishLate() => save(_late!.$1, _late!.$2);

  Json _order(int entry) => {
        'DocEntry': entry,
        'DocNum': 100 + entry,
        'CardCode': 'C$entry',
        'CardName': 'Customer $entry',
        'DocumentLines': [
          {'LineNum': 0, 'ItemCode': 'K', 'WarehouseCode': 'MGS', 'Quantity': 5, 'RemainingOpenQuantity': 5},
        ],
      };

  Future<void> _handle(HttpRequest req) async {
    final path = req.uri.path.replaceFirst('/b1s/v1/', '');
    final body = await utf8.decoder.bind(req).join();
    final res = req.response;
    Future<void> answer(int status, [Object? json]) async {
      res.statusCode = status;
      res.headers.contentType = ContentType.json;
      if (json != null) res.write(jsonEncode(json));
      await res.close();
    }

    if (offline) return answer(502);
    if (path == 'Login') {
      res.headers.add(HttpHeaders.setCookieHeader, 'B1SESSION=abc; path=/b1s');
      return answer(200, {'SessionId': 'abc', 'SessionTimeout': 30});
    }
    if (path == 'Warehouses') {
      return answer(200, {
        'value': [
          for (final w in ['MGS', 'FGS']) {'WarehouseCode': w, 'WarehouseName': w, 'EnableBinLocations': 'tNO'},
        ],
      });
    }
    if (path == 'PickLists(1)') {
      return answer(200, {
        'Absoluteentry': 1,
        'Status': 'ps_Picked',
        'PickListsLines': [
          for (final n in [1, if (both) 2])
            {'LineNumber': n - 1, 'BaseObjectType': 17, 'OrderEntry': n, 'OrderRowID': 0, 'PickedQuantity': 5},
        ],
      });
    }
    if (RegExp(r'^Orders\((\d+)\)$').firstMatch(path) case final m?) return answer(200, _order(int.parse(m[1]!)));

    if (req.method == 'POST' && (_entities.contains(path) || body.contains('\r\nPOST '))) {
      posts++;
      final entity = path == r'$batch' ? RegExp(r'POST /b1s/v1/(\w+)').firstMatch(body)![1]! : path;
      final docs = path == r'$batch'
          ? [for (final line in const LineSplitter().convert(body)) if (line.startsWith('{')) jsonDecode(line) as Json]
          : [jsonDecode(body) as Json];
      final reply = replies.isEmpty ? _Reply.ok : replies.removeAt(0);
      if (offlineAfterPost) offline = true;
      switch (reply) {
        case _Reply.unsent:
          return answer(502);
        case _Reply.late:
          _late = (entity, docs.single);
          return answer(502);
        case _Reply.refused:
          return answer(400, {
            'error': {
              'code': -10,
              'message': {'value': 'Quantity falls into negative inventory'},
            },
          });
        case _Reply.ok || _Reply.lost:
          final created = [for (final d in docs) save(entity, d)];
          if (reply == _Reply.lost) return answer(502);
          return path == r'$batch' ? _batch(res, created, 201) : answer(201, created.single);
      }
    }
    if (path == r'$batch') {
      return _batch(res, [
        for (final m in RegExp(r'GET /b1s/v1/(\w+)\((\d+)\)').allMatches(body))
          if (m[1] == 'Orders')
            _order(int.parse(m[2]!))
          else
            saved[m[1]]!.firstWhere((d) => d['DocEntry'] == int.parse(m[2]!)),
      ]);
    }
    if (_entities.contains(path)) {
      if (refuseLists) {
        return answer(403, {
          'error': {
            'code': -3000,
            'message': {'value': 'The logged-on user does not have permission to use this object'},
          },
        });
      }
      final q = req.uri.queryParameters;
      final all = saved[path] ?? const <Json>[];
      if (q[r'$orderby'] == 'DocEntry desc') {
        expect(q[r'$top'], '1');
        return answer(200, {'value': [...all.reversed.take(1).map((d) => {'DocEntry': d['DocEntry']})]});
      }
      lookups++;
      final after = int.parse(RegExp(r'^DocEntry gt (\d+)$').firstMatch(q[r'$filter']!)![1]!);
      return answer(200, {
        'value': [
          for (final d in all)
            if ((d['DocEntry'] as int) > after) {for (final k in q[r'$select']!.split(',')) k: d[k]},
        ],
      });
    }
    return answer(200, {'value': <Object>[]});
  }

  Future<void> _batch(HttpResponse res, List<Json> docs, [int status = 200]) async {
    res.statusCode = 202;
    res.headers.set(HttpHeaders.contentTypeHeader, 'multipart/mixed;boundary=b');
    for (final d in docs) {
      res.write('--b\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\n\r\n'
          'HTTP/1.1 $status OK\r\nContent-Type: application/json\r\n\r\n${jsonEncode(d)}\r\n');
    }
    res.write('--b--\r\n');
    await res.close();
  }
}

const _entities = {
  'InventoryGenEntries',
  'InventoryGenExits',
  'StockTransfers',
  'InventoryTransferRequests',
  'DeliveryNotes',
};

String _entityOf(TxKind kind) => switch (kind) {
      TxKind.goodsReceipt => 'InventoryGenEntries',
      TxKind.goodsIssue => 'InventoryGenExits',
      TxKind.stockTransfer => 'StockTransfers',
      TxKind.transferRequest => 'InventoryTransferRequests',
    };

TxLine _row(String id, {String item = 'K', double quantity = 25}) => TxLine(
      id: id,
      item: Item(code: item, description: item, group: '', uom: 'Kg', gtin: ''),
      quantity: quantity,
      from: const LocationRef('MGS'),
      to: const LocationRef('FGS'),
    );

/// A posting that ends with [saved], and nothing else.
Matcher _unanswered(SavedInSap saved) =>
    throwsA(isA<UnansweredException>().having((e) => e.saved, 'saved', saved).having((e) => e.failure, 'failure', isNotNull));

void main() {
  late _FakeSl sl;
  late SlSession session;
  late LocalActivityRepository activity;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    activity = LocalActivityRepository(await SharedPreferences.getInstance(), companyDb: 'test');
    sl = _FakeSl();
    session = await sl.open();
  });

  /// As from a page opened anew: only the session is the same.
  Future<PostingResult> post(TxKind kind, List<TxLine> rows, {String remarks = ''}) {
    final inventory = SlInventoryRepository(session);
    final draft = TxDraft(kind: kind, lines: rows, remarks: remarks);
    return kind == TxKind.transferRequest
        ? SlTransferRequestRepository(session, activity, inventory).create(draft, user: 'u')
        : SlTransactionRepository(session, activity, inventory, deviceName: () async => 'CK65').post(draft, user: 'u');
  }

  for (final kind in TxKind.values) {
    group(kind.name, () {
      final entity = _entityOf(kind);

      test('saved although the answer was lost: its number, and nothing is sent again', () async {
        sl.replies.add(_Reply.lost);
        final result = await post(kind, [_row('1')]);

        expect(result.docNum, 1041);
        expect(result.object, kind.sapObject);
        expect(sl.posts, 1);
        expect([for (final a in await activity.deviceLog()) a.docNum], [1041]);
      });

      test('not saved: says so, and is saved once when posted again', () async {
        final rows = [_row('1')];
        sl.replies.add(_Reply.unsent);
        await expectLater(post(kind, rows), _unanswered(SavedInSap.no));
        expect(await activity.deviceLog(), isEmpty);

        expect((await post(kind, rows)).docNum, 1041);
        expect(sl.saved[entity], hasLength(1));
      });

      test('no connection after it was sent: looked up before it is sent again', () async {
        final rows = [_row('1')];
        sl
          ..replies.add(_Reply.lost)
          ..offlineAfterPost = true;
        await expectLater(post(kind, rows), _unanswered(SavedInSap.checkedNext));
        await expectLater(post(kind, rows), _unanswered(SavedInSap.checkedNext));

        sl.offline = false;
        expect((await post(kind, rows)).docNum, 1041);
        expect(sl.posts, 1);
        expect(sl.saved[entity], hasLength(1));
      });
    });
  }

  test('saved only after it was looked up: found before it is sent again', () async {
    final rows = [_row('1')];
    sl.replies.add(_Reply.late);
    await expectLater(post(TxKind.goodsReceipt, rows), _unanswered(SavedInSap.no));
    sl.finishLate();

    expect((await post(TxKind.goodsReceipt, rows)).docNum, 1041);
    expect(sl.posts, 1);
  });

  test('a list changed since is not posted, and told what SAP holds', () async {
    final sent = [_row('1'), _row('2')];
    sl
      ..replies.add(_Reply.lost)
      ..offlineAfterPost = true;
    await expectLater(post(TxKind.goodsIssue, sent), _unanswered(SavedInSap.checkedNext));
    sl
      ..offline = false
      ..offlineAfterPost = false;

    await expectLater(
      post(TxKind.goodsIssue, [...sent, _row('3', item: 'P')]),
      throwsA(isA<PostedBeforeException>()
          .having((e) => e.result.docNum, 'number', 1041)
          .having((e) => [for (final r in e.rows) r.id], 'rows', ['1', '2'])),
    );
    expect(sl.posts, 1);
    expect([for (final a in await activity.deviceLog()) a.docNum], [1041]);

    // What is left is a document of its own.
    expect((await post(TxKind.goodsIssue, [_row('3', item: 'P')])).docNum, 1042);
  });

  test('the same goods on purpose twice are two documents', () async {
    expect((await post(TxKind.goodsReceipt, [_row('1')])).docNum, 1041);
    expect((await post(TxKind.goodsReceipt, [_row('2')])).docNum, 1042);
    expect(sl.lookups, 0);
  });

  test('one saved before it was sent is not taken for it', () async {
    await post(TxKind.goodsReceipt, [_row('1')]);
    sl.replies.add(_Reply.unsent);
    await expectLater(post(TxKind.goodsReceipt, [_row('2')]), _unanswered(SavedInSap.no));
  });

  test('nor when an earlier one is still without an answer', () async {
    sl.replies.addAll([_Reply.unsent, _Reply.unsent]);
    await expectLater(post(TxKind.stockTransfer, [_row('1', item: 'P')]), _unanswered(SavedInSap.no));
    // The same goods, moved from another device.
    sl.save('StockTransfers', {
      'Comments': 'MWM',
      'StockTransferLines': [
        {'ItemCode': 'K', 'Quantity': 25, 'FromWarehouseCode': 'MGS', 'WarehouseCode': 'FGS'},
      ],
    });
    await expectLater(post(TxKind.stockTransfer, [_row('2')]), _unanswered(SavedInSap.no));
  });

  test('a document of somebody else is not taken for it', () async {
    final rows = [_row('1')];
    sl
      ..replies.add(_Reply.unsent)
      ..offlineAfterPost = true;
    await expectLater(post(TxKind.stockTransfer, rows), _unanswered(SavedInSap.checkedNext));
    sl
      ..offline = false
      ..offlineAfterPost = false;
    Json other({String comments = 'MWM', num quantity = 25, String item = 'K'}) => {
          'Comments': comments,
          'StockTransferLines': [
            {'ItemCode': item, 'Quantity': quantity, 'FromWarehouseCode': 'MGS', 'WarehouseCode': 'FGS'},
          ],
        };
    // More than one round trip holds.
    for (var i = 0; i < 25; i++) {
      sl.save('StockTransfers', other(quantity: 24));
    }
    sl
      ..save('StockTransfers', other(item: 'P'))
      ..save('StockTransfers', other(comments: 'By hand'));

    expect((await post(TxKind.stockTransfer, rows)).docNum, 1068);
    expect(sl.posts, 2);
  });

  test('one it finds among many others', () async {
    final rows = [_row('1')];
    sl
      ..replies.add(_Reply.late)
      ..offlineAfterPost = true;
    await expectLater(post(TxKind.stockTransfer, rows), _unanswered(SavedInSap.checkedNext));
    sl.offline = false;
    for (var i = 0; i < 45; i++) {
      sl.save('StockTransfers', {'Comments': 'MWM', 'StockTransferLines': <Object>[]});
    }
    sl.finishLate();

    expect((await post(TxKind.stockTransfer, rows)).docNum, 1086);
    expect(sl.posts, 1);
  });

  test('refused by SAP: its own words, and nothing is looked up', () async {
    sl.replies.add(_Reply.refused);
    await expectLater(
      post(TxKind.goodsIssue, [_row('1')]),
      throwsA(isA<SapException>()
          .having((e) => e.failure, 'failure', isNull)
          .having((e) => e.message, 'message', 'Quantity falls into negative inventory')),
    );
    expect(sl.lookups, 0);
  });

  test('without a connection nothing is sent', () async {
    sl.offline = true;
    await expectLater(post(TxKind.goodsReceipt, [_row('1')]), _unanswered(SavedInSap.no));
    expect(sl.posts, 0);
  });

  test('SAP refuses to list documents: posts all the same, but cannot look one up', () async {
    sl.refuseLists = true;
    expect((await post(TxKind.goodsReceipt, [_row('1')])).docNum, 1041);
    sl.replies.add(_Reply.lost);
    await expectLater(post(TxKind.goodsReceipt, [_row('2')]), _unanswered(SavedInSap.unknown));
    // The user looked in SAP: not blocked by it.
    expect((await post(TxKind.goodsReceipt, [_row('3')])).docNum, 1043);
  });

  group('delivery', () {
    Future<PostingResult> deliver() =>
        SlDeliveryRepository(session, activity, SlInventoryRepository(session)).postDelivery(1, user: 'u');

    test('saved although the answer was lost: posted once', () async {
      sl
        ..replies.add(_Reply.lost)
        ..offlineAfterPost = true;
      await expectLater(deliver(), _unanswered(SavedInSap.checkedNext));
      sl.offline = false;
      final result = await deliver();

      expect((result.docNum, result.quantity, result.summary), (1041, 5, 'Customer 1'));
      expect(sl.posts, 1);
    });

    test('of two customers: both or none', () async {
      sl
        ..both = true
        ..replies.add(_Reply.refused);
      await expectLater(deliver(), throwsA(isA<SapException>().having((e) => e.failure, 'failure', isNull)));
      expect(sl.saved['DeliveryNotes'], isNull);

      sl.replies.add(_Reply.lost);
      expect((await deliver()).docNum, 1042);
      expect([for (final d in sl.saved['DeliveryNotes']!) d['CardCode']], ['C1', 'C2']);
      expect(sl.posts, 2);
    });
  });

  group('isSameDocument', () {
    Json doc({String picker = 'CK65', String batch = 'X1', num quantity = 25, int bin = 5, String action = 'batToWarehouse'}) => {
          'U_PickerNm': picker,
          'DocumentLines': [
            {
              'ItemCode': 'K',
              'Quantity': quantity,
              'WarehouseCode': 'MGS',
              'BatchNumbers': [
                {'BatchNumber': batch, 'Quantity': quantity},
              ],
              'DocumentLinesBinAllocations': [
                {'BinAbsEntry': bin, 'Quantity': quantity, 'BinActionType': action},
              ],
            },
          ],
        };

    test('knows it by what was sent, whatever SAP adds', () {
      final stored = jsonDecode(jsonEncode(doc(quantity: 25.0))) as Json;
      stored['DocTotal'] = 99;
      ((stored['DocumentLines'] as List).single as Json).addAll({'Price': 3, 'LineNum': 0, 'SerialNumbers': <Object>[]});
      expect(isSameDocument(stored, doc()), isTrue);
    });

    test('tells apart device, batch, bin and quantity', () {
      for (final other in [doc(picker: 'CK66'), doc(batch: 'X2'), doc(bin: 6), doc(quantity: 24.9)]) {
        expect(isSameDocument(other, doc()), isFalse);
      }
    });

    test('allows for the decimals SAP rounds to', () {
      expect(isSameDocument(doc(quantity: 1.67), doc(quantity: 1.666)), isTrue);
    });

    test('batches SAP does not show say nothing', () {
      final stored = doc();
      ((stored['DocumentLines'] as List).single as Json)['BatchNumbers'] = <Object>[];
      expect(isSameDocument(stored, doc()), isTrue);
    });
  });

  test('the log says whether it was saved', () {
    const lost = SapException('Service Layer is not reachable', failure: 'proxy-502');
    expect(SapTrace.outcome(UnansweredException(lost, SavedInSap.no), posting: true), startsWith('NOT SAVED'));
    expect(SapTrace.outcome(UnansweredException(lost, SavedInSap.checkedNext), posting: true), startsWith('UNKNOWN'));
  });

  group('scan list', () {
    late _Posts posts;
    late ProviderContainer container;

    setUp(() {
      posts = _Posts();
      container = ProviderContainer(overrides: [
        inventoryRepositoryProvider.overrideWithValue(_Scans()),
        transactionRepositoryProvider.overrideWithValue(posts),
        barcodeParserProvider.overrideWithValue(const BarcodeParser()),
      ]);
    });
    tearDown(() => container.dispose());

    final provider = txSessionProvider(TxKind.goodsReceipt);

    /// Opens the page with [scans] and returns how to leave it.
    Future<void Function()> open(List<String> scans) async {
      final page = container.listen(provider, (_, _) {});
      for (final s in scans) {
        expect(await container.read(provider.notifier).handleScan(s), ScanTone.success);
      }
      return page.close;
    }

    List<(String, double)> list() => [for (final l in container.read(provider).lines) (l.item.code, l.quantity)];

    test('keeps only what SAP does not hold of it', () async {
      await open(['A', 'B']);
      final ctrl = container.read(provider.notifier);
      final sent = container.read(provider).lines;
      ctrl.updateQty(sent.firstWhere((l) => l.item.code == 'A').id, 3);
      await ctrl.handleScan('C');
      posts.before = sent;

      await expectLater(ctrl.post(), throwsA(isA<PostedBeforeException>()));
      expect(list(), unorderedEquals([('A', 2.0), ('C', 1.0)]));
    });

    test('starts over when SAP holds all of it', () async {
      await open(['A']);
      final ctrl = container.read(provider.notifier);
      posts.before = container.read(provider).lines;
      ctrl.setRemarks('late');

      await expectLater(ctrl.post(), throwsA(isA<PostedBeforeException>()));
      expect(list(), isEmpty);
      expect(container.read(provider).remarks, isEmpty);
    });

    test('scanned again on a page opened anew, the rows stay for the user to check', () async {
      final leave = await open(['A']);
      posts.before = container.read(provider).lines;
      leave();
      await container.pump();
      await open(['A', 'B']);

      await expectLater(container.read(provider.notifier).post(), throwsA(isA<PostedBeforeException>()));
      expect(list(), unorderedEquals([('A', 1.0), ('B', 1.0)]));
    });
  });

}

PostingResult _result(int docNum) => PostingResult(
      object: SapObject.goodsReceipt,
      docNum: docNum,
      postedAt: DateTime(2026),
      lineCount: 1,
      quantity: 1,
    );

/// SAP turns out to hold a document made from [before].
class _Posts implements TransactionRepository {
  List<TxLine> before = const [];

  @override
  Future<PostingResult> post(TxDraft draft, {required String user}) async =>
      throw PostedBeforeException(_result(1041), before);
}

/// Every scan is an item of that code, kept in warehouse MGS.
class _Scans implements InventoryRepository {
  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async => ScanResolution(
        parsed: ParsedBarcode(raw: raw, normalized: raw, format: BarcodeFormat.plain, symbology: ''),
        target: ScanTarget.item,
        item: Item(code: raw, description: raw, group: '', uom: 'Kg', gtin: '', defaultWarehouse: 'MGS'),
      );

  @override
  Future<List<Warehouse>> warehouses() async =>
      const [Warehouse(code: 'MGS', name: 'MGS', city: '', country: '', defaultBin: 'MGS-DEF')];

  @override
  Future<double?> warehouseCost(String itemCode, String warehouseCode) async => 12.5;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
