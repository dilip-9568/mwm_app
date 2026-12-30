import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/app/modules.dart';
import 'package:mwm_app/shared/models/app_settings.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/user.dart';
import 'package:mwm_app/shared/repositories/auth_repository.dart';
import 'package:mwm_app/shared/repositories/service_layer/service_layer_client.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_auth_repository.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_inventory_repository.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_queries.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_session.dart';

/// A user whose "Disable DI API Permission Check" is No Authorization: SAP
/// applies their authorizations to every Service Layer call. The fake
/// Service Layer refuses the calls in [denied] (method + path, e.g.
/// `POST CompanyService_GetAdminInfo`) the way SAP refuses any call.
class _FakeSl {
  _FakeSl(
    this.denied, {
    this.deniedDocs = const {},
    this.deniedReads = const {},
    this.deniedChanges = const {},
    this.emptyEntities = const {},
    this.failNewest = false,
  });

  final Set<String> denied;

  /// Entities whose documents SAP refuses to add (-1 "Failed to initialize
  /// object data"), as seen for a Read Only user on SBODEMO.
  final Set<String> deniedDocs;

  /// Entities SAP refuses to let the user read (-3000), as for a user with
  /// No Authorisation on them.
  final Set<String> deniedReads;

  /// Entities whose documents SAP refuses to let the user change (-6006).
  final Set<String> deniedChanges;

  /// Entities the company has no document of.
  final Set<String> emptyEntities;

  /// The read of the newest documents fails for another reason than rights.
  final bool failNewest;

  /// The test changes received: `PATCH path body`.
  final changes = <String>[];
  final calls = <String>[];
  final createdQueries = <String>{};
  late final HttpServer _server;

  String get url => 'http://${_server.address.host}:${_server.port}/b1s/v1';

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen(_handle);
  }

  Future<void> close() => _server.close(force: true);

  Future<void> _handle(HttpRequest req) async {
    final path = req.uri.path.replaceFirst('/b1s/v1/', '');
    final key = '${req.method} $path';
    calls.add(key);
    final body = await utf8.decoder.bind(req).join();
    final res = req.response..headers.contentType = ContentType.json;
    void reply(int status, Object json) {
      res.statusCode = status;
      res.write(jsonEncode(json));
    }

    if (denied.contains(key)) {
      reply(400, {
        'error': {
          'code': -6006,
          'message': {'lang': 'en-us', 'value': 'No permission'},
        },
      });
    } else if (key == r'POST $batch' && body.contains(r'?$select=DocEntry')) {
      // The newest document of each entity, to test a change with.
      res.statusCode = 202;
      res.headers.set(HttpHeaders.contentTypeHeader, 'multipart/mixed;boundary=r');
      for (final m in RegExp(r'GET /b1s/v1/(\w+)\?').allMatches(body)) {
        final json = failNewest
            ? {
                'error': {
                  'code': -1000,
                  'message': {'lang': 'en-us', 'value': 'Query failed'},
                },
              }
            : {
                'value': [
                  if (!emptyEntities.contains(m[1])) {'DocEntry': 7, 'Comments': 'MWM, "old"'},
                ],
              };
        res.write('--r\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\n\r\n'
            'HTTP/1.1 ${failNewest ? '400 Bad Request' : '200 OK'}\r\nContent-Type: application/json\r\n\r\n'
            '${jsonEncode(json)}\r\n');
        if (failNewest) break;
      }
      res.write('--r--\r\n');
    } else if (key == r'POST $batch' && body.contains('PATCH /b1s/v1/')) {
      // Test changes: refused, or undone by the failing second request. An
      // item would be refused too, as for a user with Read Only on items.
      res.statusCode = 202;
      res.headers.set(HttpHeaders.contentTypeHeader, 'multipart/mixed;boundary=r');
      final changesets = RegExp(
        r'PATCH /b1s/v1/((\w+)\(\d+\)) HTTP/1\.1\r\n[^{]*(\{[^\r]*\})\r\n.*?POST /b1s/v1/(\w+) HTTP',
        dotAll: true,
      );
      for (final m in changesets.allMatches(body)) {
        changes.add('PATCH ${m[1]} ${m[3]}');
        final (code, text) = deniedChanges.contains(m[2]) || m[4] == 'Items'
            ? (-6006, 'Modifying this object is not permitted for current user')
            : (-5002, '10000111 - On "Contents" tab, enter item or items');
        res.write('--r\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\n\r\n'
            'HTTP/1.1 400 Bad Request\r\nContent-Type: application/json\r\n\r\n'
            '${jsonEncode({
              'error': {
                'code': code,
                'message': {'lang': 'en-us', 'value': text},
              },
            })}\r\n');
      }
      res.write('--r--\r\n');
    } else if (key == r'POST $batch' && body.contains('GET /b1s/v1/')) {
      // $count reads: SAP stops at the first refused one.
      res.statusCode = 202;
      res.headers.set(HttpHeaders.contentTypeHeader, 'multipart/mixed;boundary=r');
      for (final m in RegExp(r'GET /b1s/v1/(\w+)/\$count').allMatches(body)) {
        final refused = deniedReads.contains(m[1]);
        res.write('--r\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\n\r\n'
            'HTTP/1.1 ${refused ? '403 Forbidden' : '200 OK'}\r\nContent-Type: text/plain\r\n\r\n'
            '${refused ? jsonEncode({
                'error': {
                  'code': -3000,
                  'message': {'lang': 'en-us', 'value': 'The current user is not permitted to query the object:${m[1]}'},
                },
              }) : '0'}\r\n');
        if (refused) break;
      }
      res.write('--r--\r\n');
    } else if (key == r'POST $batch') {
      // One failed changeset per empty document: refused, or incomplete.
      final docs = [
        for (final m in RegExp(r'POST /b1s/v1/(\w+) HTTP').allMatches(body))
          if (m[1] != 'Items') m[1]!,
      ];
      res.statusCode = 202;
      res.headers.set(HttpHeaders.contentTypeHeader, 'multipart/mixed;boundary=r');
      for (final d in docs) {
        // As SAP 10.0 FP 2111 answered on 2026-12-21: Goods Receipt/Issue
        // refused with -1, other documents with -6006.
        final goods = d == 'InventoryGenEntries' || d == 'InventoryGenExits';
        final (code, text) = !deniedDocs.contains(d)
            ? (-10, 'Invalid item')
            : goods
                ? (-1, 'Failed to initialize object data')
                : (-6006, 'Modifying this object is not permitted for current user');
        res.write('--r\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\n\r\n'
            'HTTP/1.1 400 Bad Request\r\nContent-Type: application/json\r\n\r\n'
            '${jsonEncode({
              'error': {
                'code': code,
                'message': {'lang': 'en-us', 'value': text},
              },
            })}\r\n');
      }
      res.write('--r--\r\n');
    } else if (key == 'POST Login') {
      res.headers.add(HttpHeaders.setCookieHeader, 'B1SESSION=abc; path=/b1s');
      reply(200, {'SessionId': 'abc', 'Version': '1000180', 'SessionTimeout': 30});
    } else if (key == 'GET Warehouses') {
      reply(200, {
        'value': [
          {'WarehouseCode': '01', 'WarehouseName': 'Main', 'EnableBinLocations': 'tNO'},
        ],
      });
    } else if (key == "GET Items('A')") {
      reply(200, {
        'ItemWarehouseInfoCollection': [
          {'WarehouseCode': '01', 'StandardAveragePrice': 1.2},
          {'WarehouseCode': '02', 'StandardAveragePrice': 0},
        ],
      });
    } else if (key == 'GET SQLQueries') {
      reply(200, {'value': [for (final c in createdQueries) {'SqlCode': c}]});
    } else if (key == 'POST SQLQueries') {
      createdQueries.add('${(jsonDecode(body) as Map)['SqlCode']}');
      res.statusCode = 204;
    } else if (path.startsWith('SQLQueries(') && req.method == 'GET') {
      final code = RegExp(r"'(.+)'").firstMatch(path)![1]!;
      createdQueries.contains(code)
          ? reply(200, {'SqlCode': code})
          : reply(404, {
              'error': {
                'code': -2028,
                'message': {'lang': 'en-us', 'value': 'No matching records found'},
              },
            });
    } else if (key == 'POST CompanyService_GetCompanyInfo') {
      reply(200, {'CompanyName': 'Hubergroup Demo'});
    } else if (key == 'POST CompanyService_GetAdminInfo') {
      reply(200, {'Country': 'GB', 'DefaultWarehouse': 'MGS'});
    } else if (path.endsWith('/List')) {
      reply(200, {'value': <Object>[]});
    } else {
      reply(200, {'value': <Object>[]});
    }
    await res.close();
  }
}

/// What SAP refused a user without authorizations (checked on SBODEMO,
/// 10.0 FP 2111, 2026-12-18), less Warehouses, which every app user needs.
/// Company Details and General Settings were allowed.
const _restricted = {
  'GET UsersService_GetCurrentUser',
  'POST SQLQueries',
};

Future<Session> _signIn(_FakeSl sl) {
  final settings = AppSettings(serviceUrl: sl.url, trustServerCertificate: false);
  final repo = Provider((ref) => SlAuthRepository(ref, settings));
  final container = ProviderContainer();
  addTearDown(container.dispose);
  return container.read(repo).signIn(
        company: const Company(dbName: 'SBODEMO', name: 'SBODEMO', country: ''),
        username: 'whs1',
        password: 'pw',
      );
}

void main() {
  test('a user with SAP permission checks on signs in under the user name', () async {
    final sl = _FakeSl(_restricted);
    await sl.start();
    addTearDown(sl.close);

    final session = await _signIn(sl);

    expect(session.user.userCode, 'whs1');
    expect(session.user.displayName, 'whs1');
    expect(session.user.role, 'User');
    expect(session.user.defaultWarehouse, 'MGS');
    expect(session.company.name, 'Hubergroup Demo');
    expect(session.company.country, 'GB');
  });

  test('documents SAP refuses to add are denied, so their menus are hidden', () async {
    final sl = _FakeSl(_restricted, deniedDocs: {'StockTransfers', 'PickLists', 'InventoryGenExits'});
    await sl.start();
    addTearDown(sl.close);

    final session = await _signIn(sl);

    // Goods Issue's -1 is no refusal: its menu stays, as SAP lets this user
    // change a Goods Issue.
    expect(session.deniedPostings, {SapObject.stockTransfer, SapObject.pickList});
    expect(AppModule.goodsIssue.allowed(session), isTrue);
    expect(AppModule.stockTransfer.allowed(session), isFalse);
    expect(AppModule.transferFromRequest.allowed(session), isFalse);
    expect(AppModule.goodsReceiptPo.allowed(session), isTrue);
    expect(AppModule.barcodeInfo.allowed(session), isTrue);
  });

  test('a document the user may not read is denied even when SAP accepts the test posting', () async {
    // SBODEMO 2026-12-21: No Authorisation on Goods Receipt refused the read
    // but SAP still accepted a Goods Receipt.
    final sl = _FakeSl(_restricted, deniedReads: {'InventoryGenEntries', 'PickLists'});
    await sl.start();
    addTearDown(sl.close);

    final session = await _signIn(sl);

    expect(session.deniedPostings, {SapObject.goodsReceipt, SapObject.pickList});
    expect(AppModule.goodsReceipt.allowed(session), isFalse);
    expect(AppModule.goodsIssue.allowed(session), isTrue);
  });

  test('a Goods Receipt or Issue SAP refuses to change is denied though it may be read', () async {
    final sl = _FakeSl(_restricted, deniedChanges: {'InventoryGenEntries', 'InventoryGenExits'});
    await sl.start();
    addTearDown(sl.close);

    final session = await _signIn(sl);

    expect(session.deniedPostings, {SapObject.goodsReceipt, SapObject.goodsIssue});
    expect(AppModule.goodsReceipt.allowed(session), isFalse);
    expect(AppModule.goodsIssue.allowed(session), isFalse);
    expect(AppModule.goodsReceiptPo.allowed(session), isTrue);
  });

  test('a user SAP refuses every document sees no menu that posts', () async {
    final sl = _FakeSl(const {}, deniedDocs: {
      'PurchaseDeliveryNotes',
      'PickLists',
      'DeliveryNotes',
      'StockTransfers',
      'InventoryTransferRequests',
      'InventoryCountings',
    }, deniedChanges: {
      'InventoryGenEntries',
      'InventoryGenExits',
    });
    await sl.start();
    addTearDown(sl.close);

    final session = await _signIn(sl);

    expect([for (final m in AppModule.values) if (m.allowed(session)) m],
        [AppModule.barcodeInfo, AppModule.stockInfo, AppModule.labelPrint]);
  });

  test('Goods Receipt and Issue are asked apart, and the test change keeps the remarks as they are', () async {
    final sl = _FakeSl(_restricted, deniedChanges: {'InventoryGenEntries'});
    await sl.start();
    addTearDown(sl.close);

    final session = await _signIn(sl);

    expect(session.deniedPostings, {SapObject.goodsReceipt});
    expect(sl.changes, [
      r'PATCH InventoryGenEntries(7) {"Comments":"MWM, \"old\""}',
      r'PATCH InventoryGenExits(7) {"Comments":"MWM, \"old\""}',
    ]);
  });

  test('a user who may change both keeps both menus, whatever their rights on items', () async {
    final sl = _FakeSl(_restricted);
    await sl.start();
    addTearDown(sl.close);

    final session = await _signIn(sl);

    expect(sl.changes, hasLength(2));
    expect(session.deniedPostings, isEmpty);
  });

  test('a document the user may not read is not asked for a test change', () async {
    final sl = _FakeSl(_restricted, deniedReads: {'InventoryGenEntries'});
    await sl.start();
    addTearDown(sl.close);

    final session = await _signIn(sl);

    expect(session.deniedPostings, {SapObject.goodsReceipt});
    expect(sl.changes.single, startsWith('PATCH InventoryGenExits(7)'));
  });

  test('without a document to test with, the menu stays', () async {
    final sl = _FakeSl(_restricted,
        emptyEntities: {'InventoryGenEntries'}, deniedChanges: {'InventoryGenEntries', 'InventoryGenExits'});
    await sl.start();
    addTearDown(sl.close);

    final session = await _signIn(sl);

    expect(session.deniedPostings, {SapObject.goodsIssue});
    expect(sl.changes.single, startsWith('PATCH InventoryGenExits(7)'));
  });

  test('a test change that fails hides nothing more and keeps what the other checks found', () async {
    final sl = _FakeSl(_restricted, deniedDocs: {'StockTransfers'}, failNewest: true);
    await sl.start();
    addTearDown(sl.close);

    final session = await _signIn(sl);

    expect(session.deniedPostings, {SapObject.stockTransfer});
    expect(sl.changes, isEmpty);
  });

  test('only -6006 and -3000 hide a menu; -1 says nothing about rights', () {
    expect(SlAuthRepository.refuses(const SapException('Failed to initialize object data', code: -1, status: 400)),
        isFalse);
    expect(SlAuthRepository.refuses(const SapException('x', code: -6006, status: 403)), isTrue);
    expect(SlAuthRepository.refuses(const SapException('x', code: -3000, status: 403)), isTrue);
    expect(SlAuthRepository.refuses(null), isFalse);
  });

  test('a user SAP refuses saved queries does not see Stock Info', () async {
    final sl = _FakeSl({"POST SQLQueries('MWM_ONHAND_V1')/List"});
    sl.createdQueries.addAll({for (final q in SlQueries.all) q.code});
    await sl.start();
    addTearDown(sl.close);

    final session = await _signIn(sl);

    expect(session.canReadStock, isFalse);
    expect(AppModule.stockInfo.allowed(session), isFalse);
    expect(AppModule.barcodeInfo.allowed(session), isTrue);
  });

  test('a user allowed saved queries sees Stock Info', () async {
    final sl = _FakeSl(const {});
    await sl.start();
    addTearDown(sl.close);

    final session = await _signIn(sl);

    expect(session.canReadStock, isTrue);
    expect(AppModule.stockInfo.allowed(session), isTrue);
  });

  test('a company name SAP refuses falls back to the company database', () async {
    final sl = _FakeSl({..._restricted, 'POST CompanyService_GetCompanyInfo', 'POST CompanyService_GetAdminInfo'});
    await sl.start();
    addTearDown(sl.close);

    final session = await _signIn(sl);

    expect(session.company.name, 'SBODEMO');
    expect(session.user.defaultWarehouse, '');
  });

  test('a refused warehouse read names what SAP refused', () async {
    final sl = _FakeSl({..._restricted, 'GET Warehouses'});
    await sl.start();
    addTearDown(sl.close);

    await expectLater(
      _signIn(sl),
      throwsA(isA<AuthException>()
          .having((e) => e.error, 'error', AuthError.server)
          .having((e) => e.message, 'message', 'Warehouses could not be read: No permission')),
    );
  });

  test('an authorized user creates the saved queries at sign-in', () async {
    final sl = _FakeSl(const {});
    await sl.start();
    addTearDown(sl.close);

    await _signIn(sl);

    expect(sl.createdQueries, {for (final q in SlQueries.all) q.code});
  });

  test('a missing saved query the user may not create says which authorization is needed', () async {
    final sl = _FakeSl({'POST SQLQueries'});
    await sl.start();
    addTearDown(sl.close);
    final client = ServiceLayerClient(baseUrl: sl.url);
    addTearDown(client.close);
    await client.login(companyDb: 'SBODEMO', user: 'whs1', password: 'pw');

    await expectLater(
      client.sql(SlQueries.stock, const {'item': '%', 'whs': '%'}),
      throwsA(isA<SapException>()
          .having((e) => e.message, 'message', contains('Modify SQL Queries in Service Layer'))),
    );
  });

  test('without the SQL query authorization the item cost comes from the item record', () async {
    final sl = _FakeSl({"POST SQLQueries('MWM_ITEM_COST_V1')/List"});
    sl.createdQueries.addAll({for (final q in SlQueries.all) q.code});
    await sl.start();
    addTearDown(sl.close);
    final client = ServiceLayerClient(baseUrl: sl.url);
    addTearDown(client.close);
    await client.login(companyDb: 'SBODEMO', user: 'whs1', password: 'pw');
    final repo = SlInventoryRepository(await SlSession.open(client, companyDb: 'SBODEMO'));

    expect(await repo.warehouseCost('A', '01'), 1.2);
    expect(await repo.warehouseCost('A', '02'), 0);
    expect(await repo.warehouseCost('A', '03'), 0);
    // The refused query is not asked again.
    expect(sl.calls.where((c) => c.contains("MWM_ITEM_COST_V1')/List")), hasLength(1));
  });
}
