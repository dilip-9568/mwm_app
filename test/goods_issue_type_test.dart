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

/// Posts a goods issue to a fake Service Layer and returns the body sent.
/// [hasField]: whether the company has the UDF OIGE.U_GItype.
Future<Map<String, dynamic>> _postIssue({required bool hasField}) async {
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
      final asked = req.uri.queryParameters[r'$filter'] == "TableName eq 'OIGE' and Name eq 'GItype'";
      reply = {
        'value': [
          if (hasField && asked) {'TableName': 'OIGE', 'Name': 'GItype'},
        ],
      };
    } else if (path == 'InventoryGenExits' && req.method == 'POST') {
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
  final result = await SlTransactionRepository(session, activity, SlInventoryRepository(session)).post(
    const TxDraft(kind: TxKind.goodsIssue, lines: [
      TxLine(
        id: '1',
        item: Item(code: 'A', description: 'A', group: '', uom: 'kg', gtin: ''),
        quantity: 2,
        from: LocationRef('01', '01'),
      ),
    ]),
    user: 'test',
  );
  expect(result.docNum, 7);
  return posted!;
}

// "Updating Mandatory fields" v2.1, II: OIGE.U_GItype = 'A' (Stock
// Adjustments), as the old CIT_EWS AddGoodsIssue sent.
void main() {
  test("a goods issue is posted with goods issue type 'A'", () async {
    expect((await _postIssue(hasField: true))['U_GItype'], 'A');
  });

  test('the type is left out when the company has no U_GItype', () async {
    expect((await _postIssue(hasField: false)).containsKey('U_GItype'), isFalse);
  });
}
