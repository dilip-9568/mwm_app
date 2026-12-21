import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/utilities/sap_error_log.dart';
import 'package:mwm_app/shared/repositories/service_layer/service_layer_client.dart';

/// A local stand-in for Service Layer that answers every request with
/// [status] and a SAP error body.
Future<HttpServer> _server(int status, {int code = -4014, String text = 'Cannot add row'}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((req) async {
    await req.drain<void>();
    req.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(const JsonEncoder.withIndent('   ').convert({
        'error': {
          'code': code,
          'message': {'lang': 'en-us', 'value': text},
        },
      }));
    await req.response.close();
  });
  return server;
}

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sap_error_log_test');
    SapErrorLog.directory = dir;
  });

  tearDown(() async {
    SapErrorLog.directory = null;
    await dir.delete(recursive: true);
  });

  /// The log files written, except the diagnostic trace (every call).
  List<File> logFiles() => [
        for (final f in dir.listSync().whereType<File>())
          if (!f.uri.pathSegments.last.startsWith('sap-trace-')) f,
      ];

  Future<String> logged() async {
    await SapErrorLog.flush();
    final files = logFiles();
    return files.isEmpty ? '' : files.single.readAsStringSync();
  }

  test('a failed call is written as a clean entry', () async {
    final server = await _server(400, text: 'Cannot add row without complete selection of batch/serial numbers');
    final client = ServiceLayerClient(baseUrl: 'http://127.0.0.1:${server.port}/b1s/v1');
    addTearDown(() => server.close(force: true));

    await expectLater(client.patch('PickLists(3)', {'PickListsLines': []}), throwsA(isA<SapException>()));

    final text = await logged();
    expect(logFiles().single.path, matches(RegExp(r'sap-errors-\d{4}-\d{2}-\d{2}\.log$')));
    expect(text, contains('PATCH PickLists(3) -> HTTP 400, SAP -4014'));
    expect(text, contains('Cannot add row without complete selection of batch/serial numbers'));
    expect(text, contains('request: {"PickListsLines":[]}'));
    expect(text, contains('reply: {\n   "error"'));
    expect(text, isNot(contains('I/flutter')));
  });

  test('the login password is masked', () async {
    final server = await _server(401, code: 100000027, text: 'Login failed');
    final client = ServiceLayerClient(baseUrl: 'http://127.0.0.1:${server.port}/b1s/v1');
    addTearDown(() => server.close(force: true));

    await expectLater(
      client.login(companyDb: 'SBODEMO', user: 'manager', password: 'secret'),
      throwsA(isA<SapException>()),
    );

    final text = await logged();
    expect(text, contains('POST Login -> HTTP 401, SAP 100000027'));
    expect(text, contains('"Password":"***"'));
    expect(text, isNot(contains('secret')));
  });

  test("ping's not-signed-in reply is not logged", () async {
    final server = await _server(401, code: 301, text: 'Invalid session');
    final client = ServiceLayerClient(baseUrl: 'http://127.0.0.1:${server.port}/b1s/v1');
    addTearDown(() => server.close(force: true));

    await client.ping();

    expect(await logged(), isEmpty);
  });

  test("a day's file that cannot be written moves on to a numbered file", () async {
    // A folder in the file's place stands in for a file left by an earlier
    // install, which Android does not let the new install write to.
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final day = '${now.year}-${two(now.month)}-${two(now.day)}';
    Directory('${dir.path}/sap-errors-$day.log').createSync();

    SapErrorLog.record(method: 'GET', target: 'Items', message: 'first');
    SapErrorLog.record(method: 'GET', target: 'Items', message: 'second');
    await SapErrorLog.flush();

    final text = File('${dir.path}/sap-errors-$day (2).log').readAsStringSync();
    expect(text, contains('first'));
    expect(text, contains('second'));
  });

  test('a successful write goes to the success file; reads and Login do not', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      await req.drain<void>();
      final login = req.uri.path.endsWith('/Login');
      req.response
        ..statusCode = req.method == 'PATCH' ? 204 : 200
        ..headers.contentType = ContentType.json
        ..write(req.method == 'PATCH' ? '' : login ? '{"SessionId":"s"}' : '{"value":[]}');
      await req.response.close();
    });
    final client = ServiceLayerClient(baseUrl: 'http://127.0.0.1:${server.port}/b1s/v1');
    addTearDown(() => server.close(force: true));

    await client.login(companyDb: 'SBODEMO', user: 'manager', password: 'secret');
    await client.get('Items');
    await client.patch('Orders(4)', {
      'DocumentLines': [
        {'LineNum': 0, 'Quantity': 10.0},
      ],
    });

    await SapErrorLog.flush();
    final file = logFiles().single;
    expect(file.path, matches(RegExp(r'sap-success-\d{4}-\d{2}-\d{2}\.log$')));
    final text = file.readAsStringSync();
    expect(text, contains('PATCH Orders(4) -> HTTP 204'));
    expect(text, contains('request: {"DocumentLines":[{"LineNum":0,"Quantity":10.0}]}'));
    expect(text, isNot(contains('Items')));
    expect(text, isNot(contains('Login')));
    expect(text, isNot(contains('secret')));
  });

  test('only calls that change data count as writes', () {
    expect(ServiceLayerClient.isWrite('PATCH', 'Orders(4)'), isTrue);
    expect(ServiceLayerClient.isWrite('POST', 'DeliveryNotes'), isTrue);
    expect(ServiceLayerClient.isWrite('POST', 'CompanyService_GetAdminInfo'), isFalse);
    expect(ServiceLayerClient.isWrite('POST', 'CompanyService_GetCompanyInfo'), isFalse);
    expect(ServiceLayerClient.isWrite('POST', "SQLQueries('MWM_STOCK_V1')/List"), isFalse);
    expect(ServiceLayerClient.isWrite('POST', r'$batch'), isFalse);
    expect(ServiceLayerClient.isWrite('GET', 'Items'), isFalse);
  });

  test('an unreachable server is logged', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final port = server.port;
    await server.close(force: true);
    final client = ServiceLayerClient(baseUrl: 'http://127.0.0.1:$port/b1s/v1');

    await expectLater(client.get('Items'), throwsA(isA<SapException>()));

    final text = await logged();
    expect(text, contains('GET Items -> not reached'));
    expect(text, contains('Service Layer is not reachable'));
  });
}
