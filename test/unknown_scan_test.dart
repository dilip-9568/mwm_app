import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/app/modules.dart';
import 'package:mwm_app/app/router.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/shared/models/scan_resolution.dart';
import 'package:mwm_app/shared/repositories/service_layer/service_layer_client.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_inventory_repository.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_session.dart';
import 'package:mwm_app/shared/repositories/settings_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Service Layer with bin MGS1 (MGS9 is inactive) and item 40UG7850M/UK.
class _Sap {
  /// How often bins are answered with no rows first, as the client's server
  /// did once for a bin it has (2026-12-28).
  int emptyBins = 0;
  final asked = <String>[];

  Future<SlInventoryRepository> open() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen(_handle);
    final client =
        ServiceLayerClient(baseUrl: 'http://${server.address.host}:${server.port}/b1s/v1', retryDelay: Duration.zero);
    await client.login(companyDb: 'SBODEMO', user: 'u', password: 'p');
    addTearDown(client.close);
    final inventory = SlInventoryRepository(await SlSession.open(client, companyDb: 'SBODEMO'));
    asked.clear();
    return inventory;
  }

  Future<void> _handle(HttpRequest req) async {
    await utf8.decoder.bind(req).join();
    final path = req.uri.path.replaceFirst('/b1s/v1/', '');
    final filter = req.uri.queryParameters[r'$filter'] ?? '';
    asked.add(path.split('(').first);
    Object reply = {'value': <Object>[]};
    if (path == 'Login') {
      req.response.headers.add(HttpHeaders.setCookieHeader, 'B1SESSION=abc; path=/b1s');
      reply = {'SessionId': 'abc', 'SessionTimeout': 30};
    } else if (path == 'BinLocations' && emptyBins-- <= 0) {
      reply = {
        'value': [
          for (final (abs, code) in [(1, 'MGS1'), (9, 'MGS9')])
            if (filter.contains("'$code'"))
              {'AbsEntry': abs, 'BinCode': code, 'Warehouse': 'MGS', 'Inactive': abs == 9 ? 'tYES' : 'tNO'},
        ],
      };
    } else if (path == "Items('40UG7850M/UK')") {
      reply = {'ItemCode': '40UG7850M/UK', 'ItemName': 'Ink', 'InventoryItem': 'tYES', 'Valid': 'tYES'};
    } else if (path.startsWith("Items('")) {
      req.response.statusCode = 404;
      reply = {
        'error': {
          'code': -2028,
          'message': {'value': 'No matching records found (ODBC -2028)'},
        },
      };
    }
    req.response.headers.contentType = ContentType.json;
    req.response.write(jsonEncode(reply));
    await req.response.close();
  }
}

void main() {
  const parser = BarcodeParser();
  late _Sap sap;
  setUp(() => sap = _Sap());
  int binsAsked() => sap.asked.where((p) => p == 'BinLocations').length;

  test('a bin SAP answers with no rows once is found when asked again', () async {
    final inventory = await sap.open();
    sap.emptyBins = 1;
    final res = await inventory.resolve('MGS1', parser);
    expect((res.target, res.bin?.code), (ScanTarget.bin, 'MGS1'));
    expect(binsAsked(), 2);
  });

  test('an inactive bin is still refused as inactive when found the second time', () async {
    final inventory = await sap.open();
    sap.emptyBins = 1;
    final res = await inventory.resolve('MGS9', parser);
    expect((res.target, res.inactiveBin), (ScanTarget.unknown, true));
  });

  test('a code SAP does not have stays unknown, after asking for the bin twice', () async {
    final inventory = await sap.open();
    final res = await inventory.resolve('MGS70501A', parser);
    expect((res.target, res.inactiveBin), (ScanTarget.unknown, false));
    expect(binsAsked(), 2);
  });

  test('a bin or an item found at once costs no second question', () async {
    final inventory = await sap.open();
    expect((await inventory.resolve('MGS1', parser)).target, ScanTarget.bin);
    expect(binsAsked(), 1);
    final item = await inventory.resolve('40UG7850M/UK', parser);
    expect((item.target, item.item?.code), (ScanTarget.item, '40UG7850M/UK'));
    expect(binsAsked(), 2);
  });

  test('Stock Info opens for item codes with any characters', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(await SharedPreferences.getInstance())]);
    addTearDown(container.dispose);
    final routes = container.read(routerProvider).configuration;
    for (final code in ['40UG7850M/UK', '730667PD/1V1', '10LT SQUAT', 'A%2F#1?', '0342']) {
      final match = routes.findMatch(Uri.parse(stockInfoPath(code)));
      expect(match.isError, isFalse, reason: code);
      expect(match.pathParameters['itemCode'], code);
    }
  });
}
