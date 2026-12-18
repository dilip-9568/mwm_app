import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/shared/models/app_settings.dart';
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
  _FakeSl(this.denied);

  final Set<String> denied;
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
