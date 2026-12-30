import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/utilities/sap_trace.dart';
import 'package:mwm_app/shared/repositories/service_layer/service_layer_client.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_queries.dart';

/// A local stand-in for Service Layer that answers each request with the
/// next reply of [replies] and counts the requests.
class _FakeServer {
  _FakeServer._(this._server);

  static Future<_FakeServer> start(List<void Function(HttpResponse)> replies) async {
    final s = _FakeServer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    s._server.listen((req) async {
      await req.drain<void>();
      s.requests.add('${req.method} ${req.uri.path.replaceFirst('/b1s/v1/', '')}');
      s.cookies.add(req.headers.value(HttpHeaders.cookieHeader));
      final reply = replies.isEmpty ? _json(200, {}) : replies.removeAt(0);
      reply(req.response);
      await req.response.close();
    });
    return s;
  }

  final HttpServer _server;
  final requests = <String>[];
  final cookies = <String?>[];

  ServiceLayerClient client({Duration sessionRefresh = const Duration(minutes: 25)}) => ServiceLayerClient(
      baseUrl: 'http://127.0.0.1:${_server.port}/b1s/v1', retryDelay: Duration.zero, sessionRefresh: sessionRefresh);

  Future<void> close() => _server.close(force: true);
}

void Function(HttpResponse) _json(int status, Map<String, Object?> body, {String? cookie}) => (res) {
      res.statusCode = status;
      res.headers.contentType = ContentType.json;
      if (cookie != null) res.headers.add(HttpHeaders.setCookieHeader, cookie);
      res.write(jsonEncode(body));
    };

/// Apache's reply when it gets no valid answer from a Service Layer node.
void _proxyError(HttpResponse res) {
  res.statusCode = 502;
  res.headers.contentType = ContentType.html;
  res.headers.set('server', 'Apache');
  res.write('<html><head><title>502 Proxy Error</title></head><body><h1>Proxy Error</h1>'
      '<p>Reason: <strong>Error reading from remote server</strong></p></body></html>');
}

void main() {
  setUp(() => SapTrace.captured = []);
  tearDown(() => SapTrace.captured = null);

  group('trace and retry', () {
    test('a read SAP did not answer (proxy 502) is sent once more and traced twice', () async {
      final server = await _FakeServer.start([_proxyError, _json(200, {'value': []})]);
      addTearDown(server.close);
      final client = server.client();
      addTearDown(client.close);

      await client.get('PickLists(1)');

      expect(server.requests, ['GET PickLists(1)', 'GET PickLists(1)']);
      final calls = SapTrace.captured!.where((l) => l.startsWith('CALL')).toList();
      expect(calls, hasLength(2));
      expect(calls[0], allOf(contains('HTTP 502'), contains('try=1'), contains('hdr[server: Apache'),
          contains('FAIL proxy-502 "502 Proxy Error Proxy Error Reason: Error reading from remote server"')));
      expect(calls[1], allOf(contains('HTTP 200'), contains('try=2'), contains('wait='), contains('read=')));
    });

    test('a document POST is never sent twice, and its failure says SAP did not answer', () async {
      final server = await _FakeServer.start([_proxyError, _json(201, {'DocNum': 1})]);
      addTearDown(server.close);
      final client = server.client();
      addTearDown(client.close);

      final error = await client
          .post('StockTransfers', {'DocumentLines': <Object>[]})
          .then<SapException?>((_) => null, onError: (Object e) => e as SapException);

      expect(server.requests, ['POST StockTransfers']);
      expect(error?.failure, 'proxy-502');
      expect(error?.status, 502);
    });

    test('a posting action that gets no answer ends UNKNOWN', () async {
      final server = await _FakeServer.start([_proxyError]);
      addTearDown(server.close);
      final client = server.client();
      addTearDown(client.close);

      await expectLater(
        SapTrace.action('post stockTransfer', () => client.post('StockTransfers', const {}), posting: true),
        throwsA(isA<SapException>()),
      );

      final lines = SapTrace.captured!;
      final op = RegExp(r'^op=(\S+) ACTION start').firstMatch(lines.first)?[1];
      expect(op, isNotNull);
      expect(lines.where((l) => l.startsWith('op=$op CALL POST StockTransfers')), hasLength(1));
      expect(lines.last, allOf(startsWith('op=$op ACTION end UNKNOWN'), contains('calls=1'), contains('check SAP')));
    });

    test('a repeated write that SAP refuses still says the first one got no answer', () async {
      final refused = _json(400, {
        'error': {
          'code': -2039,
          'message': {'lang': 'en-us', 'value': 'Refused'},
        },
      });
      final server = await _FakeServer.start([_proxyError, refused, _proxyError, refused]);
      addTearDown(server.close);
      final client = server.client();
      addTearDown(client.close);
      Future<SapException> error(Future<Object?> call) =>
          call.then((_) => throw StateError('no error'), onError: (Object e) => e as SapException);

      final write = await error(client.patch('PickLists(8)', const {}, replaceCollections: true));
      expect((write.message, write.code, write.status, write.failure), ('Refused', -2039, 400, 'proxy-502'));

      // A read saves nothing: SAP's answer to the second one is all there is.
      final read = await error(client.get('PickLists(8)'));
      expect((read.message, read.failure), ('Refused', null));
      expect(server.requests, hasLength(4));
    });

    test('an error SAP itself returned is REJECTED, not retried', () async {
      final server = await _FakeServer.start([
        _json(400, {
          'error': {
            'code': -5002,
            'message': {'lang': 'en-us', 'value': 'Quantity falls into negative inventory'},
          },
        }),
      ]);
      addTearDown(server.close);
      final client = server.client();
      addTearDown(client.close);

      await expectLater(
        SapTrace.action('post goodsIssue', () => client.get('Items'), posting: true),
        throwsA(isA<SapException>().having((e) => e.failure, 'failure', isNull)),
      );
      expect(server.requests, hasLength(1));
      expect(SapTrace.captured!.last, contains('REJECTED by SAP (HTTP 400, SAP -5002)'));
    });

    test('the second call reuses the connection and says how long it was idle', () async {
      final server = await _FakeServer.start([_json(200, {}), _json(200, {})]);
      addTearDown(server.close);
      final client = server.client();
      addTearDown(client.close);

      await client.get('Items');
      await client.get('Items');

      final calls = SapTrace.captured!.where((l) => l.startsWith('CALL')).toList();
      expect(calls[0], contains('conn=new:'));
      expect(calls[1], matches(RegExp(r'conn=reused:\d+ idle=\d+\.\ds')));
    });

    test('login traces the session node and later calls carry it', () async {
      final server = await _FakeServer.start([
        _json(200, {'SessionId': 'x', 'Version': '1000180', 'SessionTimeout': 30}, cookie: 'ROUTEID=.node4; path=/'),
        _json(200, {}),
      ]);
      addTearDown(server.close);
      final client = server.client();
      addTearDown(client.close);

      await client.login(companyDb: 'SBODEMO', user: 'u', password: 'secret');
      await client.get('Items');

      final lines = SapTrace.captured!;
      expect(lines.any((l) => l.startsWith('SESSION login OK') && l.contains('node=.node4')), isTrue);
      expect(lines.last, contains('node=.node4'));
      expect(lines.join('\n'), isNot(contains('secret')));
    });
  });

  test('probeAdd reads each changeset\'s answer and asks again for those SAP left out', () async {
    String batch(List<(int, String)> parts) => [
          for (final (status, value) in parts)
            '--b\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\n\r\n'
                'HTTP/1.1 $status X\r\nContent-Type: application/json\r\n\r\n'
                '{"error":{"code":${status == 400 && value.startsWith('Failed') ? -1 : -5002},'
                '"message":{"lang":"en-us","value":"$value"}}}\r\n',
          '--b--\r\n',
        ].join();
    void Function(HttpResponse) reply(List<(int, String)> parts) => (res) {
          res.statusCode = 202;
          res.headers.set(HttpHeaders.contentTypeHeader, 'multipart/mixed;boundary=b');
          res.write(batch(parts));
        };
    // First reply answers 2 of 3 (as if SAP stopped), the second the last.
    final server = await _FakeServer.start([
      reply([(400, 'Failed to initialize object data'), (400, 'Document has no lines')]),
      reply([(400, 'Failed to initialize object data')]),
    ]);
    addTearDown(server.close);
    final client = server.client();
    addTearDown(client.close);

    final answers = await client.probeAdd(['StockTransfers', 'PurchaseDeliveryNotes', 'InventoryGenEntries']);

    expect(server.requests, [r'POST $batch', r'POST $batch']);
    expect([for (final a in answers) a?.notPermitted], [true, false, true]);
  });

  test('batchGetAllowed gives null for a refused read and asks again for the reads SAP skipped', () async {
    void Function(HttpResponse) reply(List<(int, String)> parts) => (res) {
          res.statusCode = 202;
          res.headers.set(HttpHeaders.contentTypeHeader, 'multipart/mixed;boundary=b');
          for (final (status, body) in parts) {
            res.write('--b\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\n\r\n'
                'HTTP/1.1 $status X\r\nContent-Type: text/plain\r\n\r\n$body\r\n');
          }
          res.write('--b--\r\n');
        };
    const refused = '{"error":{"code":-3000,"message":{"lang":"en-us",'
        '"value":"The logged-on user does not have permission to use this object."}}}';
    // SAP stops at the refused 2nd read; the 3rd is asked again.
    final server = await _FakeServer.start([
      reply([(200, '4'), (403, refused)]),
      reply([(200, '7')]),
    ]);
    addTearDown(server.close);
    final client = server.client();
    addTearDown(client.close);

    final counts = await client.batchGetAllowed([('A/\$count', null), ('B/\$count', null), ('C/\$count', null)]);

    expect(counts, ['4', null, '7']);
    expect(server.requests, hasLength(2));
  });

  group('session refresh', () {
    test('signs in again on its own once the session is due, and later calls use the new session', () async {
      final server = await _FakeServer.start([
        _json(200, {'SessionId': 'a', 'SessionTimeout': 30}, cookie: 'B1SESSION=a; path=/'),
        _json(200, {'SessionId': 'b', 'SessionTimeout': 30}, cookie: 'B1SESSION=b; path=/'),
        _json(200, {}),
      ]);
      addTearDown(server.close);
      final client = server.client(sessionRefresh: const Duration(milliseconds: 400));
      addTearDown(client.close);

      await client.login(companyDb: 'SBODEMO', user: 'u', password: 'secret');
      await Future<void>.delayed(const Duration(milliseconds: 600));
      await client.get('Items');

      expect(server.requests, ['POST Login', 'POST Login', 'GET Items']);
      // Login never carries the old session; the read carries the new one.
      expect(server.cookies, [null, null, 'B1SESSION=b']);
      expect(SapTrace.captured!.any((l) => l.startsWith('SESSION scheduled re-login')), isTrue);
    });

    test('stops after logout', () async {
      final server = await _FakeServer.start([
        _json(200, {'SessionId': 'a', 'SessionTimeout': 30}, cookie: 'B1SESSION=a; path=/'),
        _json(204, {}),
      ]);
      addTearDown(server.close);
      final client = server.client(sessionRefresh: const Duration(milliseconds: 100));
      addTearDown(client.close);

      await client.login(companyDb: 'SBODEMO', user: 'u', password: 'secret');
      await client.logout();
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(server.requests, ['POST Login', 'POST Logout']);
    });
  });

  test('isRepeatable: reads, Login and collection-replacing PATCHes only', () {
    expect(ServiceLayerClient.isRepeatable('GET', 'PickLists(1)'), isTrue);
    expect(ServiceLayerClient.isRepeatable('POST', 'Login'), isTrue);
    expect(ServiceLayerClient.isRepeatable('POST', "SQLQueries('MWM_X')/List"), isTrue);
    expect(ServiceLayerClient.isRepeatable('POST', 'CompanyService_GetAdminInfo'), isTrue);
    expect(ServiceLayerClient.isRepeatable('POST', 'SBOBobService_GetSystemPermission'), isTrue);
    expect(ServiceLayerClient.isRepeatable('PATCH', 'PickLists(1)', replaceCollections: true), isTrue);
    expect(ServiceLayerClient.isRepeatable('PATCH', 'InventoryCountings(1)'), isFalse);
    expect(ServiceLayerClient.isRepeatable('POST', 'StockTransfers'), isFalse);
    expect(ServiceLayerClient.isRepeatable('POST', 'InventoryGenEntries'), isFalse);
    expect(ServiceLayerClient.isRepeatable('POST', r'$batch'), isFalse);
    expect(ServiceLayerClient.isRepeatable('POST', 'PickListsService_Close'), isFalse);
  });

  test('failKind names transport failures', () {
    expect(ServiceLayerClient.failKind(const HttpException('Connection closed before full header was received')),
        'closed-before-headers');
    expect(ServiceLayerClient.failKind(const HttpException('Connection closed while receiving data')),
        'closed-mid-reply');
    expect(ServiceLayerClient.failKind(const SocketException('Failed host lookup: azamss0508')), 'dns');
    expect(ServiceLayerClient.failKind(const SocketException('x', osError: OSError('Connection refused', 111))),
        'refused');
    expect(ServiceLayerClient.failKind(const SocketException('x', osError: OSError('Connection reset by peer', 104))),
        'reset');
    expect(ServiceLayerClient.failKind(const SocketException('HTTP connection timed out after 0:00:15')),
        'connect-timeout');
    expect(ServiceLayerClient.failKind(TimeoutException('x')), 'timeout');
  });

  test('only a saved query SAP does not let the user run names that right', () async {
    Map<String, Object?> error(int code) => {
          'error': {
            'code': code,
            'message': {'lang': 'en-us', 'value': 'You are not permitted to perform this action - Pick List'},
          },
        };
    final server = await _FakeServer.start([
      _json(200, {'SqlCode': SlQueries.stock.code}), _json(403, error(-6006)), // the stock query
      _json(400, error(-1000)), // the same query, failing for another reason
      _json(403, error(-6006)), // another read
    ]);
    addTearDown(server.close);
    final client = server.client();
    addTearDown(client.close);
    Future<Object> refusal(Future<void> Function() call) => call().then<Object>((_) => 'passed', onError: (Object e) => e);
    Future<void> stock() => client.sql(SlQueries.stock, const {'item': 'A', 'whs': '01'});

    final refused = await refusal(stock) as SapException;
    expect(refused, isA<QueryNotPermittedException>());
    expect((refused.code, refused.status, refused.failure, refused.notPermitted), (-6006, 403, null, true));
    expect(await refusal(stock), isNot(isA<QueryNotPermittedException>()));
    expect(await refusal(() => client.get('Items')), isNot(isA<QueryNotPermittedException>()));
  });

  test(r'parseBatch splits a Service Layer $batch reply', () {
    // Captured from SAP B1 10.0 FP 2111: a $count that succeeded and one
    // with a bad filter.
    const boundary = 'batchresponse_PKl7C6jW';
    const reply = '\r\n--$boundary\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\n\r\n'
        'HTTP/1.1 200 OK\r\nContent-Type: text/plain;charset=utf-8\r\nContent-Length: 2\r\nDataServiceVersion: 3.0\r\n\r\n'
        '12\r\n\r\n'
        '--$boundary\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\n\r\n'
        'HTTP/1.1 400 Bad Request\r\nContent-Type: application/json;charset=utf-8\r\nContent-Length: 166\r\n'
        'DataServiceVersion: 3.0\r\n\r\n'
        '{\n   "error" : {\n      "code" : 201,\n      "message" : {\n         "lang" : "en-us",\n'
        '         "value" : "Query string error - Invalid filter condition"\n      }\n   }\n}\n\r\n'
        '--$boundary--\r\n';

    final parts = ServiceLayerClient.parseBatch(reply, boundary);

    expect(parts, hasLength(2));
    expect(parts[0].status, 200);
    expect(parts[0].body, '12');
    expect(parts[1].status, 400);
    expect(parts[1].body, contains('Invalid filter condition'));
  });

  test('parseBatch gives one entry per request of a changeset', () {
    // Shape of an OData v3 changeset reply: the batch part is itself
    // multipart, with one HTTP reply per POST.
    const outer = 'batchresponse_1', inner = 'changesetresponse_2';
    const reply = '--$outer\r\nContent-Type: multipart/mixed; boundary=$inner\r\n\r\n'
        '--$inner\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\nContent-ID: 1\r\n\r\n'
        'HTTP/1.1 201 Created\r\nContent-Type: application/json\r\n\r\n{"DocNum": 101}\r\n'
        '--$inner\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\nContent-ID: 2\r\n\r\n'
        'HTTP/1.1 201 Created\r\nContent-Type: application/json\r\n\r\n{"DocNum": 202}\r\n'
        '--$inner--\r\n'
        '--$outer--\r\n';

    final parts = ServiceLayerClient.parseBatch(reply, outer);

    expect([for (final p in parts) p.status], [201, 201]);
    expect(parts[0].body, '{"DocNum": 101}');
    expect(parts[1].body, '{"DocNum": 202}');
  });

  test('a failed changeset comes back as one error part', () {
    const outer = 'batchresponse_1';
    const reply = '--$outer\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\n\r\n'
        'HTTP/1.1 400 Bad Request\r\nContent-Type: application/json\r\n\r\n'
        '{"error":{"code":-5002,"message":{"lang":"en-us","value":"Quantity falls into negative inventory"}}}\r\n'
        '--$outer--\r\n';

    final parts = ServiceLayerClient.parseBatch(reply, outer);

    expect(parts, hasLength(1));
    expect(parts.single.status, 400);
    expect(parts.single.body, contains('negative inventory'));
  });

  test('parseBatch without a boundary returns nothing', () {
    expect(ServiceLayerClient.parseBatch('anything', ''), isEmpty);
  });
}
