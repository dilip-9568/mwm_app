import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/shared/models/item.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/repositories/service_layer/local_activity_repository.dart';
import 'package:mwm_app/shared/repositories/service_layer/service_layer_client.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_document_repositories.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_inventory_repository.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Posts a goods receipt or issue to a fake Service Layer and returns the
/// body sent. [fields]: the UDFs the company has, as 'OIGN.GItype'.
Future<Map<String, dynamic>> _post(TxKind kind, {Set<String> fields = const {}}) async {
  final entity = kind == TxKind.goodsReceipt ? 'InventoryGenEntries' : 'InventoryGenExits';
  Map<String, dynamic>? posted;
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((req) async {
    final path = req.uri.path.replaceFirst('/b1s/v1/', '');
    final body = await utf8.decoder.bind(req).join();
    Object reply = {'value': <Object>[]};
    if (path == 'Login') {
      req.response.headers.add(HttpHeaders.setCookieHeader, 'B1SESSION=abc; path=/b1s');
      reply = {'SessionId': 'abc', 'SessionTimeout': 30};
    } else if (path == 'Warehouses') {
      reply = {
        'value': [
          {'WarehouseCode': '01', 'WarehouseName': 'Main', 'EnableBinLocations': 'tNO'},
        ],
      };
    } else if (path == 'UserFieldsMD') {
      final asked = req.uri.queryParameters[r'$filter'];
      reply = {
        'value': [
          for (final [table, name] in fields.map((f) => f.split('.')))
            if (asked == "TableName eq '$table' and Name eq '$name'") {'TableName': table, 'Name': name},
        ],
      };
    } else if (path == entity && req.method == 'POST') {
      posted = jsonDecode(body) as Map<String, dynamic>;
      reply = {'DocEntry': 1, 'DocNum': 7};
    }
    req.response.headers.contentType = ContentType.json;
    req.response.write(jsonEncode(reply));
    await req.response.close();
  });

  final client = ServiceLayerClient(baseUrl: 'http://${server.address.host}:${server.port}/b1s/v1');
  await client.login(companyDb: 'SBODEMO', user: 'u', password: 'p');
  final session = await SlSession.open(client, companyDb: 'SBODEMO');
  SharedPreferences.setMockInitialValues({});
  final activity = LocalActivityRepository(await SharedPreferences.getInstance(), companyDb: 'test');
  final repository =
      SlTransactionRepository(session, activity, SlInventoryRepository(session), deviceName: () async => 'Scanner 7');
  final result = await repository.post(
    TxDraft(kind: kind, lines: const [
      TxLine(
        id: '1',
        item: Item(code: 'A', description: 'A', group: '', uom: 'kg', gtin: ''),
        quantity: 2,
        from: LocationRef('01', '01'),
        to: LocationRef('01', '01'),
      ),
    ]),
    user: 'test',
  );
  expect(result.docNum, 7);
  return posted!;
}

// "Updating Mandatory fields" v2.1, II, as the old CIT_EWS sent: U_GItype =
// 'A' (Stock Adjustments) and U_PickerNm = the device's name.
void main() {
  test('a device without a name goes by its model', () {
    expect(deviceNameOf(name: 'Scanner 7', model: 'CT45'), 'Scanner 7');
    expect(deviceNameOf(name: ' ', model: 'CT45'), 'CT45');
  });

  for (final (kind, table) in [(TxKind.goodsReceipt, 'OIGN'), (TxKind.goodsIssue, 'OIGE')]) {
    group(kind.name, () {
      test("is posted with type 'A' and the device name as picker", () async {
        final body = await _post(kind, fields: {'$table.GItype', '$table.PickerNm'});
        expect(body['U_GItype'], 'A');
        expect(body['U_PickerNm'], 'Scanner 7');
      });

      test('leaves out only the UDF the company lacks', () async {
        final body = await _post(kind, fields: {'$table.GItype'});
        expect(body['U_GItype'], 'A');
        expect(body.containsKey('U_PickerNm'), isFalse);
      });

      test("starts its remarks with 'MWM'", () async {
        expect((await _post(kind))['Comments'], 'MWM');
      });

      test('has no UDFs when the company has none', () async {
        final body = await _post(kind);
        expect(body.keys.where((k) => k.startsWith('U_')), isEmpty);
      });
    });
  }
}
