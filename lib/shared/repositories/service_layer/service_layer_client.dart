import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/utilities/sap_error_log.dart';
import 'sl_queries.dart';

/// An error returned by SAP Business One Service Layer, or a transport
/// failure on the way to it. [message] is SAP's own text and is shown to
/// the user as is.
class SapException implements Exception {
  const SapException(this.message, {this.code, this.status});

  /// SAP error code, e.g. `-5002` or `301` (session timeout).
  final int? code;

  /// HTTP status, or null when the server was not reached.
  final int? status;
  final String message;

  bool get unreachable => status == null;

  /// SAP refused for lack of authorization: the user's General
  /// Authorizations deny the object (-3000 "The logged-on user does not
  /// have permission to use this object") or the action (-6006 "You are
  /// not permitted to perform this action"). A posting the user may only
  /// read comes back as -1 "Failed to initialize object data": on
  /// 2026-12-18 (SBODEMO, 10.0 FP 2111) the same Goods Receipt passed for
  /// manager and got this for a user with Read Only on Goods Receipt.
  bool get notPermitted =>
      code == -3000 || code == -6006 || (code == -1 && message.startsWith('Failed to initialize object data'));

  @override
  String toString() => message;
}

/// What a successful `POST /Login` returns.
@immutable
class SlLogin {
  const SlLogin({required this.sessionId, required this.version, required this.timeoutMinutes});
  final String sessionId;
  final String version;
  final int timeoutMinutes;
}

typedef Json = Map<String, Object?>;

/// Thin client for SAP Business One Service Layer (OData v3 flavour, `/b1s/v1`).
///
/// Holds the `B1SESSION`/`ROUTEID` cookies of one signed-in user. The
/// password is kept in memory only, so an expired session (Service Layer
/// default: 30 minutes idle) is renewed transparently once per request.
class ServiceLayerClient {
  ServiceLayerClient({required String baseUrl, bool trustSelfSigned = false, HttpClient? http})
      : baseUri = Uri.parse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/'),
        _http = http ?? HttpClient() {
    _http.connectionTimeout = const Duration(seconds: 15);
    if (trustSelfSigned) {
      // Service Layer ships with a self-signed certificate. Accept it for the
      // configured host only, never for other hosts.
      _http.badCertificateCallback = (_, host, _) => host == baseUri.host;
    }
  }

  final Uri baseUri;
  final HttpClient _http;
  static const _timeout = Duration(seconds: 60);
  static const _pageSize = 500;

  String? _cookie;
  ({String companyDb, String user, String password})? _credentials;
  final _ensuredQueries = <String>{};

  bool get signedIn => _cookie != null;

  // -------------------------------------------------------------------------
  // Session
  // -------------------------------------------------------------------------

  Future<SlLogin> login({required String companyDb, required String user, required String password}) async {
    _cookie = null;
    final res = await _raw('POST', 'Login', body: {'CompanyDB': companyDb, 'UserName': user, 'Password': password});
    final cookies = <String>[
      for (final h in res.setCookies)
        if (h.split(';').first.contains('=')) h.split(';').first.trim(),
    ];
    _cookie = cookies.join('; ');
    _credentials = (companyDb: companyDb, user: user, password: password);
    final j = res.json!;
    return SlLogin(
      sessionId: '${j['SessionId']}',
      version: '${j['Version'] ?? ''}',
      timeoutMinutes: (j['SessionTimeout'] as num?)?.toInt() ?? 30,
    );
  }

  Future<void> logout() async {
    if (_cookie == null) return;
    try {
      await _raw('POST', 'Logout');
    } on SapException {
      // The session may already have expired; nothing to undo.
    } finally {
      _cookie = null;
      _credentials = null;
      _ensuredQueries.clear();
    }
  }

  /// Checks that Service Layer answers at [baseUri] without signing in.
  /// Any JSON reply (normally 401 "Invalid session") counts as reachable.
  Future<int> ping() async {
    final watch = Stopwatch()..start();
    try {
      await _raw('GET', '');
    } on SapException catch (e) {
      if (e.unreachable || e.code == null) rethrow;
    }
    return watch.elapsedMilliseconds;
  }

  void close() => _http.close(force: true);

  // -------------------------------------------------------------------------
  // OData
  // -------------------------------------------------------------------------

  Future<Json> get(String path, {Map<String, String>? query}) async =>
      (await _send('GET', path, query: query)).json ?? const {};

  /// Reads every page of an entity set by following `odata.nextLink`.
  Future<List<Json>> getAll(String path, {Map<String, String>? query}) async {
    final out = <Json>[];
    String? next = _withQuery(path, query);
    while (next != null) {
      final res = await _send('GET', next, maxPageSize: _pageSize);
      final j = res.json ?? const {};
      out.addAll(((j['value'] as List?) ?? const []).cast<Json>());
      final link = j['odata.nextLink'] as String?;
      next = link?.replaceAll(' ', '%20');
    }
    return out;
  }

  /// Creates an entity. Returns the created entity (Service Layer default).
  Future<Json> post(String path, Object body) async => (await _send('POST', path, body: body)).json ?? const {};

  /// Calls an action or creates an entity without reading the reply.
  Future<void> postNoContent(String path, [Object? body]) => _send('POST', path, body: body, noContent: true);

  /// Updates an entity. Service Layer appends to child collections on
  /// PATCH; [replaceCollections] makes the collections in [body] replace
  /// the stored ones instead (`B1S-ReplaceCollectionsOnPatch`).
  Future<void> patch(String path, Object body, {bool replaceCollections = false}) =>
      _send('PATCH', path, body: body, replaceCollections: replaceCollections);

  /// Runs a saved query from [SlQueries], creating it on the server the
  /// first time it is missing. [params] values are passed as strings.
  Future<List<Json>> sql(SlQuery query, Map<String, String> params) async {
    final body = {
      'ParamList': [
        for (final e in params.entries) "${e.key}='${Uri.encodeComponent(e.value.replaceAll("'", "''"))}'",
      ].join('&'),
    };
    final path = "SQLQueries('${query.code}')/List";
    Future<List<Json>> run() async {
      final out = <Json>[];
      String? next = path;
      while (next != null) {
        final res = await _send('POST', next, body: body, maxPageSize: 0);
        final j = res.json ?? const {};
        out.addAll(((j['value'] as List?) ?? const []).cast<Json>());
        next = (j['odata.nextLink'] as String?)?.replaceAll(' ', '%20');
      }
      return out;
    }

    if (!_ensuredQueries.contains(query.code)) {
      try {
        await _send('GET', "SQLQueries('${query.code}')", query: {r'$select': 'SqlCode'});
      } on SapException catch (e) {
        if (e.status != 404) rethrow;
        await _createQuery(query);
      }
      _ensuredQueries.add(query.code);
    }
    return run();
  }

  /// Creates those of [queries] the server lacks, in one read plus one
  /// POST per missing query, so that the first user with the SAP
  /// authorization "Modify SQL Queries in Service Layer" to sign in sets
  /// them up for everyone. Never fails: a user without it reads the
  /// queries an authorized user created, and [sql] explains a missing one.
  Future<void> ensureQueries(List<SlQuery> queries) async {
    final todo = [for (final q in queries) if (!_ensuredQueries.contains(q.code)) q];
    if (todo.isEmpty) return;
    try {
      final rows = await getAll('SQLQueries', query: {
        r'$select': 'SqlCode',
        r'$filter': [for (final q in todo) "SqlCode eq '${q.code}'"].join(' or '),
      });
      _ensuredQueries.addAll(rows.map((r) => '${r['SqlCode']}'));
      for (final q in todo) {
        if (_ensuredQueries.contains(q.code)) continue;
        await _send('POST', 'SQLQueries', body: q.toJson(), noContent: true);
        _ensuredQueries.add(q.code);
      }
    } on SapException catch (e) {
      debugPrint('Saved queries not set up: $e');
    }
  }

  Future<void> _createQuery(SlQuery query) async {
    try {
      await _send('POST', 'SQLQueries', body: query.toJson(), noContent: true);
    } on SapException catch (e) {
      if (e.unreachable) rethrow;
      throw SapException(
        'Saved query ${query.code} is missing in SAP and this user may not create it (${e.message}). '
        'Sign in once with a user who has the authorization "Modify SQL Queries in Service Layer"; '
        'the app then creates its queries for everyone.',
        code: e.code,
        status: e.status,
      );
    }
  }

  /// Runs several GETs (path plus query, as [get] takes them) in one
  /// `$batch` request and returns each reply body as text, in order.
  /// Throws the first failing part's error.
  Future<List<String>> batchGet(List<(String, Map<String, String>?)> paths) async {
    const boundary = 'mwm_batch';
    final body = StringBuffer();
    for (final (path, query) in paths) {
      body.write('--$boundary\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\n\r\n'
          'GET ${baseUri.path}${_withQuery(path, query)} HTTP/1.1\r\n\r\n');
    }
    body.write('--$boundary--\r\n');
    final res = await _send('POST', r'$batch', body: body.toString(), contentType: 'multipart/mixed;boundary=$boundary');
    final parts = parseBatch(res.text, res.boundary ?? '');
    if (parts.length != paths.length) {
      throw SapException('Service Layer \$batch returned ${parts.length} of ${paths.length} replies.');
    }
    for (final (i, p) in parts.indexed) {
      if (p.status < 200 || p.status >= 300) {
        throw _log('GET', _withQuery(paths[i].$1, paths[i].$2), _error(p.status, _tryJson(p.body), p.body),
            reply: p.body);
      }
    }
    return [for (final p in parts) p.body];
  }

  /// Creates several entities in one `$batch` changeset: Service Layer adds
  /// all of them or, when one fails, none, as the old CIT_EWS did with a DI
  /// API transaction. [posts] are (entity set, JSON body); returns each
  /// created entity in order. Throws the failing part's error.
  Future<List<Json>> postAll(List<(String, Object)> posts) async {
    const boundary = 'mwm_batch', changeset = 'mwm_changeset';
    final body = StringBuffer('--$boundary\r\nContent-Type: multipart/mixed;boundary=$changeset\r\n\r\n');
    for (final (i, (path, json)) in posts.indexed) {
      body.write('--$changeset\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\n'
          'Content-ID: ${i + 1}\r\n\r\n'
          'POST ${baseUri.path}$path HTTP/1.1\r\nContent-Type: application/json\r\n\r\n${jsonEncode(json)}\r\n\r\n');
    }
    body.write('--$changeset--\r\n--$boundary--\r\n');
    final res = await _send('POST', r'$batch', body: body.toString(), contentType: 'multipart/mixed;boundary=$boundary');
    final parts = parseBatch(res.text, res.boundary ?? '');
    // A failed changeset comes back as one error part instead of one per POST.
    for (final (i, p) in parts.indexed) {
      if (p.status < 200 || p.status >= 300) {
        final (path, json) = posts[parts.length == posts.length ? i : 0];
        throw _log('POST', path, _error(p.status, _tryJson(p.body), p.body), body: json, reply: p.body);
      }
    }
    if (parts.length != posts.length) {
      throw SapException('Service Layer \$batch returned ${parts.length} of ${posts.length} replies.');
    }
    for (final (i, p) in parts.indexed) {
      SapErrorLog.success(
          method: 'POST', target: posts[i].$1, status: p.status, request: jsonEncode(posts[i].$2), reply: p.body);
    }
    return [for (final p in parts) _tryJson(p.body) ?? const {}];
  }

  /// Splits a `multipart/mixed` `$batch` reply into HTTP status and body
  /// per part. A changeset part (itself multipart) yields one entry per
  /// request in it.
  @visibleForTesting
  static List<({int status, String body})> parseBatch(String text, String boundary) {
    if (boundary.isEmpty) return const [];
    final out = <({int status, String body})>[];
    for (final part in text.split('--$boundary').skip(1)) {
      if (part.startsWith('--')) break;
      final status = RegExp(r'HTTP/1\.1 (\d{3})').firstMatch(part);
      if (status == null) continue;
      final inner = RegExp(r'boundary="?([^";\r\n]+)"?', caseSensitive: false)
          .firstMatch(part.substring(0, status.start));
      if (inner != null) {
        out.addAll(parseBatch(part, inner[1]!.trim()));
        continue;
      }
      // Part headers, blank line, status line + headers, blank line, body.
      final rest = part.substring(status.start);
      final bodyStart = rest.indexOf('\r\n\r\n');
      out.add((status: int.parse(status[1]!), body: bodyStart < 0 ? '' : rest.substring(bodyStart + 4).trim()));
    }
    return out;
  }

  // -------------------------------------------------------------------------
  // Transport
  // -------------------------------------------------------------------------

  String _withQuery(String path, Map<String, String>? query) {
    if (query == null || query.isEmpty) return path;
    final qs = [for (final e in query.entries) '${e.key}=${Uri.encodeComponent(e.value)}'].join('&');
    return '$path${path.contains('?') ? '&' : '?'}$qs';
  }

  /// [contentType] sends [body] as is (a String) instead of as JSON.
  Future<_Response> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    int? maxPageSize,
    bool noContent = false,
    String? contentType,
    bool replaceCollections = false,
  }) async {
    final target = _withQuery(path, query);
    Future<_Response> go() => _raw(method, target,
        body: body,
        maxPageSize: maxPageSize,
        noContent: noContent,
        contentType: contentType,
        replaceCollections: replaceCollections);
    try {
      return await go();
    } on SapException catch (e) {
      // 301 = "Invalid session or session already timeout."
      final expired = e.status == 401 && e.code == 301;
      final creds = _credentials;
      if (!expired || creds == null) rethrow;
      await login(companyDb: creds.companyDb, user: creds.user, password: creds.password);
      return go();
    }
  }

  /// Service Layer handles one request per session at a time; parallel
  /// requests on one B1SESSION were measured 40× slower (5 lists: 21 s vs
  /// 0.5 s). Requests are therefore queued.
  Future<void> _queue = Future.value();

  Future<_Response> _raw(
    String method,
    String target, {
    Object? body,
    int? maxPageSize,
    bool noContent = false,
    String? contentType,
    bool replaceCollections = false,
  }) {
    final run = _queue.then((_) => _rawNow(method, target,
        body: body,
        maxPageSize: maxPageSize,
        noContent: noContent,
        contentType: contentType,
        replaceCollections: replaceCollections));
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<_Response> _rawNow(
    String method,
    String target, {
    Object? body,
    int? maxPageSize,
    bool noContent = false,
    String? contentType,
    bool replaceCollections = false,
  }) async {
    final uri = Uri.parse('$baseUri$target');
    try {
      final req = await _http.openUrl(method, uri).timeout(_timeout);
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (_cookie != null) req.headers.set(HttpHeaders.cookieHeader, _cookie!);
      if (maxPageSize != null) req.headers.add('Prefer', 'odata.maxpagesize=$maxPageSize');
      if (noContent) req.headers.add('Prefer', 'return-no-content');
      if (replaceCollections) req.headers.set('B1S-ReplaceCollectionsOnPatch', 'true');
      if (body != null) {
        final bytes = utf8.encode(contentType == null ? jsonEncode(body) : '$body');
        req.headers.set(HttpHeaders.contentTypeHeader, contentType ?? ContentType.json.toString());
        req.contentLength = bytes.length;
        req.add(bytes);
      }
      final res = await req.close().timeout(_timeout);
      final text = await res.transform(utf8.decoder).join().timeout(_timeout);
      final json = _tryJson(text);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        final error = _error(res.statusCode, json, text);
        if (!_expected(method, target, error)) {
          _log(method, target, error, body: body, contentType: contentType, reply: text);
        }
        throw error;
      }
      if (isWrite(method, target)) {
        SapErrorLog.success(
          method: method,
          target: target,
          status: res.statusCode,
          request: body == null ? null : contentType == null ? jsonEncode(body) : '$body',
          reply: text,
        );
      }
      return _Response(
        text,
        json,
        res.headers[HttpHeaders.setCookieHeader] ?? const [],
        boundary: res.headers.contentType?.parameters['boundary'],
      );
    } on SapException {
      rethrow;
    } on TimeoutException {
      throw _log(method, target, const SapException('Service Layer did not answer in time.'),
          body: body, contentType: contentType);
    } on HandshakeException catch (e) {
      throw _log(method, target, SapException('TLS handshake failed: ${e.message}'),
          body: body, contentType: contentType);
    } on IOException catch (e) {
      throw _log(method, target, SapException('Service Layer is not reachable: $e'),
          body: body, contentType: contentType);
    }
  }

  /// Failures the client handles itself, so they are not logged: an expired
  /// session (renewed by [_send]), [ping]'s "not signed in" reply, and a
  /// saved query [sql] creates on first use.
  static bool _expected(String method, String target, SapException e) =>
      (e.status == 401 && e.code == 301) ||
      (target.isEmpty && e.code != null) ||
      (method == 'GET' && e.status == 404 && target.startsWith('SQLQueries('));

  /// Calls that change data in SAP, logged when they succeed. Reads sent as
  /// POST (saved query lists, `$batch`, service getters such as
  /// `CompanyService_GetAdminInfo`) and Login/Logout are left out.
  @visibleForTesting
  static bool isWrite(String method, String target) =>
      method != 'GET' &&
      target != 'Login' &&
      target != 'Logout' &&
      target != r'$batch' &&
      !RegExp(r'^\w+Service_Get').hasMatch(target) &&
      !(target.startsWith('SQLQueries(') && target.contains(')/List'));

  /// Writes [error] to [SapErrorLog] and returns it. The Login password is
  /// masked.
  static SapException _log(String method, String target, SapException error,
      {Object? body, String? contentType, String? reply}) {
    final sent = body is Map && body.containsKey('Password') ? {...body, 'Password': '***'} : body;
    SapErrorLog.record(
      method: method,
      target: target,
      message: error.message,
      status: error.status,
      code: error.code,
      request: sent == null ? null : contentType == null ? jsonEncode(sent) : '$sent',
      reply: reply,
    );
    return error;
  }

  static Json? _tryJson(String text) {
    if (text.isEmpty) return null;
    try {
      final v = jsonDecode(text);
      return v is Map<String, Object?> ? v : null;
    } on FormatException {
      return null;
    }
  }

  static SapException _error(int status, Json? json, String text) {
    final err = json?['error'];
    if (err is Map) {
      final msg = err['message'];
      final value = msg is Map ? '${msg['value']}' : '$msg';
      final code = err['code'];
      return SapException(value.trim(), code: code is num ? code.toInt() : int.tryParse('$code'), status: status);
    }
    return SapException('Service Layer returned HTTP $status.', status: status);
  }
}

class _Response {
  const _Response(this.text, this.json, this.setCookies, {this.boundary});
  final String text;
  final Json? json;
  final List<String> setCookies;

  /// Multipart boundary of a `$batch` reply.
  final String? boundary;
}
