import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/utilities/sap_error_log.dart';
import '../../../core/utilities/sap_trace.dart';
import 'sl_queries.dart';

/// An error returned by SAP Business One Service Layer, or a transport
/// failure on the way to it. [message] is SAP's own text and is shown to
/// the user as is.
class SapException implements Exception {
  const SapException(this.message, {this.code, this.status, this.failure});

  /// SAP error code, e.g. `-5002` or `301` (session timeout).
  final int? code;

  /// HTTP status, or null when the server was not reached.
  final int? status;
  final String message;

  /// Set when SAP itself never answered: how the call failed and at which
  /// stage, e.g. `closed-before-headers@wait`, `timeout@wait`, `proxy-502`
  /// (a proxy's error page instead of SAP's JSON). A write that fails so
  /// may still have been saved in SAP. Also set when SAP refused a write that
  /// was repeated because the first one got no answer.
  final String? failure;

  bool get unreachable => status == null;

  /// SAP refused for lack of authorization: the user's General
  /// Authorizations deny the object (-3000 "The logged-on user does not
  /// have permission to use this object") or the action (-6006 "You are
  /// not permitted to perform this action"), or a posting is refused for
  /// what it uses ([relatedNotPermitted]).
  bool get notPermitted => code == -3000 || code == -6006 || relatedNotPermitted;

  /// SAP refused a posting with -1 "Failed to initialize object data".
  /// Not the document's own right: on 2026-12-21 (SBODEMO) a user with Full
  /// Authorisation on Goods Receipt, Item Management and Bin Locations still
  /// got it for a receipt that posts for manager. The cause is something
  /// else SAP lacks for the user (another authorization or a licence).
  bool get relatedNotPermitted => code == -1 && message.startsWith('Failed to initialize object data');

  @override
  String toString() => message;
}

/// SAP refused to run a saved query: the user lacks the authorization
/// "Service Layer SQL Query". Stock, batches and serial numbers are read
/// only that way, so a user who may post a Goods Issue still can't scan one.
/// SAP's own text names an unrelated object ("- Pick List").
class QueryNotPermittedException extends SapException {
  QueryNotPermittedException(SapException cause)
      : super(cause.message, code: cause.code, status: cause.status, failure: cause.failure);
}

/// What is known of a new document SAP gave no answer to.
enum SavedInSap {
  /// SAP does not hold it.
  no,

  /// Not known yet: it is looked up in SAP before the next one is sent.
  checkedNext,

  /// Not known, and SAP does not let the user look it up.
  unknown,
}

/// A new document SAP gave no answer to ([failure]).
class UnansweredException extends SapException {
  UnansweredException(SapException cause, this.saved)
      : super(cause.message, code: cause.code, status: cause.status, failure: cause.failure);

  final SavedInSap saved;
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
/// password is kept in memory only. While signed in, the client signs in
/// again every [sessionRefresh] (25 minutes), before Service Layer's
/// 30-minute session timeout, so no call meets an expired session. A
/// session that expired anyway (e.g. the phone slept) is renewed
/// transparently once per request.
class ServiceLayerClient {
  ServiceLayerClient({
    required String baseUrl,
    bool trustSelfSigned = false,
    HttpClient? http,
    this.retryDelay = const Duration(milliseconds: 500),
    this.sessionRefresh = const Duration(minutes: 25),
  })  : baseUri = Uri.parse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/'),
        _http = http ?? HttpClient() {
    _http.connectionTimeout = const Duration(seconds: 15);
    _http.idleTimeout = idleTimeout;
    if (trustSelfSigned) {
      // Service Layer ships with a self-signed certificate. Accept it for the
      // configured host only, never for other hosts.
      _http.badCertificateCallback = (_, host, _) => host == baseUri.host;
    }
  }

  final Uri baseUri;
  final HttpClient _http;
  static const _timeout = Duration(seconds: 60);

  /// How long an idle connection is kept for the next call. Dart's default
  /// is 15 s, but the Apache load balancer in front of Service Layer closes
  /// idle connections after 5 s by default; a call sent on a connection the
  /// server has just closed fails with "Connection closed before full
  /// header was received" (seen on the client's server, 2026-12-20). The
  /// trace logs each reply's `Keep-Alive` header, which gives the server's
  /// real limit.
  static const idleTimeout = Duration(seconds: 3);

  /// Pause before the one retry of a call that is safe to repeat.
  final Duration retryDelay;

  /// How long after a login the client signs in again on its own.
  final Duration sessionRefresh;
  static const _pageSize = 500;

  String? _cookie;
  ({String companyDb, String user, String password})? _credentials;
  final _ensuredQueries = <String>{};

  /// When the current session was opened, and how old it may get before
  /// the refresh timer signs in again.
  DateTime? _loggedInAt;
  Duration _refreshAfter = Duration.zero;
  Timer? _refreshTimer;
  bool _refreshing = false;

  bool get signedIn => _cookie != null;

  // -------------------------------------------------------------------------
  // Session
  // -------------------------------------------------------------------------

  /// Opens a session. [renew] keeps the current session in use until the
  /// new one is ready, so calls already queued are not sent without one.
  Future<SlLogin> login({
    required String companyDb,
    required String user,
    required String password,
    bool renew = false,
  }) async {
    if (!renew) _cookie = null;
    final watch = Stopwatch()..start();
    SapTrace.setContext('server', baseUri.authority);
    SapTrace.setContext('company', companyDb);
    SapTrace.setContext('user', user);
    final _Response res;
    try {
      res = await _raw('POST', 'Login',
          body: {'CompanyDB': companyDb, 'UserName': user, 'Password': password},
          repeatable: true,
          sendCookie: false);
    } on SapException catch (e) {
      SapTrace.event('SESSION', 'login failed after ${watch.elapsedMilliseconds}ms: ${SapTrace.oneLine(e.message)}');
      rethrow;
    }
    final cookies = <String>[
      for (final h in res.setCookies)
        if (h.split(';').first.contains('=')) h.split(';').first.trim(),
    ];
    _cookie = cookies.join('; ');
    _credentials = (companyDb: companyDb, user: user, password: password);
    final j = res.json!;
    final login = SlLogin(
      sessionId: '${j['SessionId']}',
      version: '${j['Version'] ?? ''}',
      timeoutMinutes: (j['SessionTimeout'] as num?)?.toInt() ?? 30,
    );
    SapTrace.event('SESSION', 'login OK in ${watch.elapsedMilliseconds}ms node=${node ?? '-'} '
        'version=${login.version} timeout=${login.timeoutMinutes}min');
    _scheduleRefresh(login.timeoutMinutes);
    return login;
  }

  /// Starts (or keeps) the timer that signs in again [sessionRefresh] after
  /// each login, or 5 minutes before the server's timeout if that is
  /// sooner. The timer checks the wall clock often instead of waiting once,
  /// because a sleeping phone pauses timers but not the session timeout.
  void _scheduleRefresh(int timeoutMinutes) {
    _loggedInAt = DateTime.now();
    final beforeTimeout = Duration(minutes: timeoutMinutes - 5);
    _refreshAfter = timeoutMinutes > 5 && beforeTimeout < sessionRefresh ? beforeTimeout : sessionRefresh;
    final tick = sessionRefresh ~/ 25;
    _refreshTimer ??= Timer.periodic(tick > Duration.zero ? tick : sessionRefresh, (_) => _refreshIfDue());
  }

  Future<void> _refreshIfDue() async {
    final at = _loggedInAt, creds = _credentials;
    if (_refreshing || at == null || creds == null) return;
    final age = DateTime.now().difference(at);
    if (age < _refreshAfter) return;
    _refreshing = true;
    SapTrace.event('SESSION', 'scheduled re-login after ${SapTrace.seconds(age)}');
    try {
      await login(companyDb: creds.companyDb, user: creds.user, password: creds.password, renew: true);
    } on SapException {
      // Offline or refused: the next tick tries again, and a call that
      // finds the session expired signs in by itself.
    } finally {
      _refreshing = false;
    }
  }

  void _stopRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    _loggedInAt = null;
  }

  /// The Service Layer node this session is pinned to (`ROUTEID` cookie,
  /// e.g. `.node2`), if the load balancer sets one.
  String? get node => _routeId(_cookie ?? '');

  static String? _routeId(String cookies) => RegExp(r'ROUTEID=([^;,\s]+)').firstMatch(cookies)?[1];

  Future<void> logout() async {
    _stopRefresh();
    if (_cookie == null) return;
    SapTrace.event('SESSION', 'logout');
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

  void close() {
    _stopRefresh();
    _http.close(force: true);
  }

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
  /// Throws [QueryNotPermittedException] when the user may not run queries.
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
    try {
      return await run();
    } on SapException catch (e) {
      if (e.code == -6006) throw QueryNotPermittedException(e);
      rethrow;
    }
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
    final parts = await _batchGetParts(paths);
    // SAP stops at the first failing request, so a short reply ends with
    // the error that stopped it.
    for (final (i, p) in parts.indexed) {
      if (p.status < 200 || p.status >= 300) {
        throw _log('GET', _withQuery(paths[i].$1, paths[i].$2), _error(p.status, _tryJson(p.body), p.body),
            reply: p.body);
      }
    }
    if (parts.length != paths.length) {
      throw SapException('Service Layer \$batch returned ${parts.length} of ${paths.length} replies.');
    }
    return [for (final p in parts) p.body];
  }

  /// Like [batchGet], but a read SAP refuses the user
  /// ([SapException.notPermitted]) gives null instead of failing the rest.
  /// SAP stops a `$batch` at a failed request, so the reads after it are
  /// sent again in a further request.
  Future<List<String?>> batchGetAllowed(List<(String, Map<String, String>?)> paths) async {
    final out = <String?>[];
    while (out.length < paths.length) {
      final todo = paths.sublist(out.length);
      final parts = await _batchGetParts(todo);
      if (parts.isEmpty) throw SapException('Service Layer \$batch returned 0 of ${todo.length} replies.');
      for (final (i, p) in parts.take(todo.length).indexed) {
        if (p.status >= 200 && p.status < 300) {
          out.add(p.body);
          continue;
        }
        final error = _error(p.status, _tryJson(p.body), p.body);
        if (!error.notPermitted) throw _log('GET', _withQuery(todo[i].$1, todo[i].$2), error, reply: p.body);
        out.add(null);
      }
    }
    return out;
  }

  Future<List<({int status, String body})>> _batchGetParts(List<(String, Map<String, String>?)> paths) async {
    const boundary = 'mwm_batch';
    final body = StringBuffer();
    for (final (path, query) in paths) {
      body.write('--$boundary\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\n\r\n'
          'GET ${baseUri.path}${_withQuery(path, query)} HTTP/1.1\r\n\r\n');
    }
    body.write('--$boundary--\r\n');
    // Only reads, so safe to send again.
    final res = await _send('POST', r'$batch',
        body: body.toString(), contentType: 'multipart/mixed;boundary=$boundary', repeatable: true);
    return parseBatch(res.text, res.boundary ?? '');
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
      // SAP may have saved them: as good as no answer.
      throw SapException('Service Layer \$batch returned ${parts.length} of ${posts.length} replies.',
          failure: 'batch-${parts.length}-of-${posts.length}');
    }
    for (final (i, p) in parts.indexed) {
      SapErrorLog.success(
          method: 'POST', target: posts[i].$1, status: p.status, request: jsonEncode(posts[i].$2), reply: p.body);
    }
    return [for (final p in parts) _tryJson(p.body) ?? const {}];
  }

  /// Asks SAP whether the user may add documents to each of [entities],
  /// without saving anything: each entity gets its own `$batch` changeset
  /// with an empty document plus a part that always fails, so SAP rolls the
  /// changeset back whatever happens. Returns, per entity, the error SAP
  /// gave the empty document (null if it passed and only the second part
  /// failed). A user without the authorization gets [SapException.notPermitted].
  Future<List<SapException?>> probeAdd(List<String> entities) => _probe([
        for (final path in entities) [('POST', path, '{}'), ('POST', 'Items', '{"ItemCode":""}')],
      ]);

  /// Asks SAP whether the user may change each of [documents] (entity set,
  /// DocEntry, its Comments as stored), without saving anything: as
  /// [probeAdd], with a changeset that sets the Comments to what they are
  /// and then adds an empty document of the same kind. SAP never accepts
  /// the empty document, so it rolls the changeset back; should it not, the
  /// change changes nothing.
  ///
  /// The empty document is of the same kind (not an item, as in [probeAdd])
  /// because a user who may change the document gets the answer to that
  /// second part: a user with Read Only on items would be refused there.
  Future<List<SapException?>> probeUpdate(List<(String, int, String)> documents) => _probe([
        for (final (path, docEntry, comments) in documents)
          [('PATCH', '$path($docEntry)', jsonEncode({'Comments': comments})), ('POST', path, '{}')],
      ]);

  /// Sends each of [changesets] (method, path, JSON body per request; the
  /// last request always fails) and returns the error SAP gave each, null
  /// if its first request was answered as done. Changesets SAP left
  /// unanswered (if it stops at the first failed one) are sent again in a
  /// further request.
  Future<List<SapException?>> _probe(List<List<(String, String, String)>> changesets) async {
    const boundary = 'mwm_probe';
    final out = <SapException?>[];
    while (out.length < changesets.length) {
      final todo = changesets.sublist(out.length);
      final body = StringBuffer();
      for (final (i, requests) in todo.indexed) {
        final changeset = 'mwm_probe_$i';
        body.write('--$boundary\r\nContent-Type: multipart/mixed;boundary=$changeset\r\n\r\n');
        for (final (id, (method, target, json)) in requests.indexed) {
          body.write('--$changeset\r\nContent-Type: application/http\r\nContent-Transfer-Encoding: binary\r\n'
              'Content-ID: ${id + 1}\r\n\r\n'
              '$method ${baseUri.path}$target HTTP/1.1\r\nContent-Type: application/json\r\n\r\n$json\r\n\r\n');
        }
        body.write('--$changeset--\r\n');
      }
      body.write('--$boundary--\r\n');
      final res = await _send('POST', r'$batch', body: body.toString(), contentType: 'multipart/mixed;boundary=$boundary');
      final parts = parseBatch(res.text, res.boundary ?? '');
      if (parts.isEmpty) throw const SapException(r'Service Layer $batch returned no replies.');
      // A failed changeset answers with one part; one that passed (never
      // expected here) with one part per request.
      var p = 0;
      for (var i = 0; i < todo.length && p < parts.length; i++) {
        final part = parts[p];
        if (part.status >= 200 && part.status < 300) {
          out.add(null);
          p += 2;
        } else {
          out.add(_error(part.status, _tryJson(part.body), part.body));
          p += 1;
        }
      }
    }
    return out;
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
  /// [repeatable] (default: [isRepeatable]) lets a call SAP never answered
  /// be sent once more.
  Future<_Response> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    int? maxPageSize,
    bool noContent = false,
    String? contentType,
    bool replaceCollections = false,
    bool? repeatable,
  }) async {
    final target = _withQuery(path, query);
    Future<_Response> go() => _raw(method, target,
        body: body,
        maxPageSize: maxPageSize,
        noContent: noContent,
        contentType: contentType,
        replaceCollections: replaceCollections,
        repeatable: repeatable ?? isRepeatable(method, target, replaceCollections: replaceCollections));
    try {
      return await go();
    } on SapException catch (e) {
      // 301 = "Invalid session or session already timeout."
      final expired = e.status == 401 && e.code == 301;
      final creds = _credentials;
      if (!expired || creds == null) rethrow;
      final idle = _lastReply == null ? '?' : SapTrace.seconds(DateTime.now().difference(_lastReply!));
      SapTrace.event('SESSION', 'expired (last reply $idle ago, node ${node ?? '-'}): signing in again');
      await login(companyDb: creds.companyDb, user: creds.user, password: creds.password);
      return go();
    }
  }

  /// Calls that may be sent twice without harm, so they are retried once
  /// when SAP did not answer: reads (GET, saved query lists, `Service_Get`
  /// getters), Login, and a PATCH that replaces the collections it sends
  /// (it sets the same final state again, e.g. a pick list save). A POST
  /// that creates a document is never repeated: the first one may have
  /// been saved although no answer came back.
  @visibleForTesting
  static bool isRepeatable(String method, String target, {bool replaceCollections = false}) =>
      method == 'GET' ||
      (method == 'POST' &&
          (target == 'Login' ||
              RegExp(r'^\w+Service_Get').hasMatch(target) ||
              (target.startsWith('SQLQueries(') && target.contains(')/List')))) ||
      (method == 'PATCH' && replaceCollections);

  /// Service Layer handles one request per session at a time; parallel
  /// requests on one B1SESSION were measured 40× slower (5 lists: 21 s vs
  /// 0.5 s). Requests are therefore queued.
  Future<void> _queue = Future.value();

  /// When the last reply of any kind came, for the session-expiry trace.
  DateTime? _lastReply;

  /// When the connection on each local port last finished a call. A call
  /// that opens on a port listed here reused that connection.
  final _portLastUsed = <int, DateTime>{};

  Future<_Response> _raw(
    String method,
    String target, {
    Object? body,
    int? maxPageSize,
    bool noContent = false,
    String? contentType,
    bool replaceCollections = false,
    bool repeatable = false,
    bool sendCookie = true,
  }) {
    final op = SapTrace.currentAction;
    final queued = Stopwatch()..start();
    final run = _queue.then((_) async {
      final waited = queued.elapsedMilliseconds;
      Future<_Response> attempt(int n) => _rawNow(method, target,
          body: body,
          maxPageSize: maxPageSize,
          noContent: noContent,
          contentType: contentType,
          replaceCollections: replaceCollections,
          sendCookie: sendCookie,
          attempt: n,
          queuedMs: n == 1 ? waited : 0,
          op: op);
      try {
        return await attempt(1);
      } on SapException catch (e) {
        if (!repeatable || e.failure == null) rethrow;
        await Future<void>.delayed(retryDelay);
        try {
          return await attempt(2);
        } on SapException catch (again) {
          // Only the second write was refused: the first, never answered, may
          // still have been saved.
          if (again.failure != null || !isWrite(method, target)) rethrow;
          throw SapException(again.message, code: again.code, status: again.status, failure: e.failure);
        }
      }
    });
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
    bool sendCookie = true,
    int attempt = 1,
    int queuedMs = 0,
    TraceAction? op,
  }) async {
    final uri = Uri.parse('$baseUri$target');
    final call = _Call(method, target, attempt: attempt, queuedMs: queuedMs, node: node);
    var stage = 'connect';
    int? port;
    try {
      final req = await _http.openUrl(method, uri).timeout(_timeout);
      port = req.connectionInfo?.localPort;
      call.connected(req.connectionInfo, port == null ? null : _portLastUsed.remove(port));
      stage = 'wait';
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (sendCookie && _cookie != null) req.headers.set(HttpHeaders.cookieHeader, _cookie!);
      if (maxPageSize != null) req.headers.add('Prefer', 'odata.maxpagesize=$maxPageSize');
      if (noContent) req.headers.add('Prefer', 'return-no-content');
      if (replaceCollections) req.headers.set('B1S-ReplaceCollectionsOnPatch', 'true');
      if (body != null) {
        final bytes = utf8.encode(contentType == null ? jsonEncode(body) : '$body');
        req.headers.set(HttpHeaders.contentTypeHeader, contentType ?? ContentType.json.toString());
        req.contentLength = bytes.length;
        req.add(bytes);
        call.sent = bytes.length;
      }
      final res = await req.close().timeout(_timeout);
      call.replied(res);
      stage = 'read';
      final bytes = await res.fold<List<int>>(<int>[], (all, chunk) => all..addAll(chunk)).timeout(_timeout);
      final text = utf8.decode(bytes, allowMalformed: true);
      call.read(bytes.length);
      stage = 'done';
      _lastReply = DateTime.now();
      if (port != null) _portLastUsed[port] = _lastReply!;
      final json = _tryJson(text);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        final error = _error(res.statusCode, json, text);
        // A proxy's HTML error page names the reason ("Error reading from
        // remote server", "timeout"…): its text goes to the trace.
        call.failed(error.failure ?? 'sap${error.code == null ? '' : ' ${error.code}'}',
            detail: json == null && text.isNotEmpty ? pageText(text) : error.message);
        if (!_expected(method, target, error)) {
          _log(method, target, error, body: body, contentType: contentType, reply: text, trace: call.line);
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
      throw _transport(call, 'timeout@$stage', 'Service Layer did not answer in time.', method, target, body, contentType);
    } on HandshakeException catch (e) {
      throw _transport(call, 'tls@$stage', 'TLS handshake failed: ${e.message}', method, target, body, contentType);
    } on IOException catch (e) {
      throw _transport(
          call, '${failKind(e)}@$stage', 'Service Layer is not reachable: $e', method, target, body, contentType);
    } finally {
      SapTrace.call(call.line, op: op);
    }
  }

  SapException _transport(_Call call, String failure, String message, String method, String target, Object? body,
      String? contentType) {
    call.failed(failure, detail: message);
    return _log(method, target, SapException(message, failure: failure),
        body: body, contentType: contentType, trace: call.line);
  }

  /// The visible text of an HTML error page, on one line.
  @visibleForTesting
  static String pageText(String html) => SapTrace.oneLine(html
      .replaceAll(RegExp(r'<(script|style)[^>]*>.*?</\1>', caseSensitive: false, dotAll: true), ' ')
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll('&nbsp;', ' '));

  /// Short name of a transport failure, for the trace: `dns`, `refused`,
  /// `reset`, `closed-before-headers` (the server closed a reused idle
  /// connection), `closed-mid-reply`, `connect-timeout`…
  @visibleForTesting
  static String failKind(Object e) {
    if (e is TimeoutException) return 'timeout';
    if (e is HandshakeException) return 'tls';
    if (e is SocketException) {
      final m = e.message.toLowerCase();
      final os = (e.osError?.message ?? '').toLowerCase();
      final code = e.osError?.errorCode;
      if (m.contains('host lookup') || os.contains('no address associated')) return 'dns';
      if (m.contains('timed out')) return 'connect-timeout';
      return switch (code) {
        111 => 'refused',
        104 => 'reset',
        110 => 'tcp-timeout',
        101 => 'network-unreachable',
        113 => 'host-unreachable',
        32 => 'broken-pipe',
        103 => 'aborted',
        _ => 'socket${code == null ? '' : '-$code'}',
      };
    }
    if (e is HttpException) {
      if (e.message.contains('before full header')) return 'closed-before-headers';
      if (e.message.contains('while receiving data')) return 'closed-mid-reply';
      return 'http';
    }
    return '${e.runtimeType}';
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
      {Object? body, String? contentType, String? reply, String? trace}) {
    final sent = body is Map && body.containsKey('Password') ? {...body, 'Password': '***'} : body;
    SapErrorLog.record(
      method: method,
      target: target,
      message: error.message,
      status: error.status,
      code: error.code,
      request: sent == null ? null : contentType == null ? jsonEncode(sent) : '$sent',
      reply: reply,
      trace: trace,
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
    // No SAP error body: a 5xx then comes from a proxy in front of the
    // Service Layer nodes (the load balancer's "Proxy Error" page), so SAP
    // never answered.
    return SapException('Service Layer returned HTTP $status.',
        status: status, failure: status >= 500 ? 'proxy-$status' : null);
  }
}

/// Timings and connection details of one Service Layer call, written to
/// the trace as one line:
///
/// `PATCH PickLists(12) | q=0ms conn=reused:51234 idle=1.2s open=1ms sent=2.1KB wait=830ms read=2ms got=0B |
/// HTTP 204 node=.node2 | total=834ms try=1`
class _Call {
  _Call(this.method, this.target, {required this.attempt, required this.queuedMs, this.node});

  final String method;
  final String target;
  final int attempt;
  final int queuedMs;
  final String? node;
  final _watch = Stopwatch()..start();
  int _mark = 0;

  String conn = '?';
  bool newConnection = true;
  int? openMs;
  int sent = 0;
  int? waitMs;
  int? status;
  int? readMs;
  int received = 0;
  String? replyNode;
  String? headers;
  String? failure;
  String? detail;

  int _lap() {
    final now = _watch.elapsedMilliseconds;
    final d = now - _mark;
    _mark = now;
    return d;
  }

  /// The connection is open: new, or reused when its local port finished a
  /// call at [lastUsed]. A port idle for longer than the client keeps idle
  /// connections was closed meanwhile and now belongs to a new connection.
  void connected(HttpConnectionInfo? info, DateTime? lastUsed) {
    openMs = _lap();
    final idle = lastUsed == null ? null : DateTime.now().difference(lastUsed);
    newConnection = idle == null || idle > ServiceLayerClient.idleTimeout + const Duration(seconds: 2);
    conn = info == null
        ? '?'
        : newConnection
            ? 'new:${info.localPort} ip=${info.remoteAddress.address}'
            : 'reused:${info.localPort} idle=${SapTrace.seconds(idle!)}';
  }

  void replied(HttpClientResponse res) {
    waitMs = _lap();
    status = res.statusCode;
    replyNode = ServiceLayerClient._routeId((res.headers[HttpHeaders.setCookieHeader] ?? const []).join(';'));
    // The headers that show who answered and how long it keeps connections:
    // on a new connection, and on every server error.
    if (newConnection || res.statusCode >= 500) {
      final h = [
        for (final name in const ['server', 'via', 'keep-alive', 'connection', 'x-azure-ref', 'x-cache'])
          if (res.headers.value(name) case final v?) '$name: $v',
      ];
      if (h.isNotEmpty) headers = h.join('; ');
    }
  }

  void read(int bytes) {
    readMs = _lap();
    received = bytes;
  }

  void failed(String failure, {String? detail}) {
    this.failure = failure;
    this.detail = detail;
  }

  static String _size(int bytes) => bytes < 1024 ? '${bytes}B' : '${(bytes / 1024).toStringAsFixed(1)}KB';

  String get line {
    final timings = [
      'q=${queuedMs}ms',
      'conn=$conn',
      'open=${openMs ?? '-'}ms',
      'sent=${_size(sent)}',
      if (waitMs != null) 'wait=${waitMs}ms',
      if (readMs != null) 'read=${readMs}ms got=${_size(received)}',
    ].join(' ');
    final nodeText = replyNode != null && replyNode != node ? '${node ?? '-'} (reply sets $replyNode)' : node ?? '-';
    return [
      '$method ${SapTrace.oneLine(target, 200)}',
      timings,
      if (status != null) 'HTTP $status node=$nodeText' else 'no reply',
      if (headers != null) 'hdr[$headers]',
      if (failure != null) 'FAIL $failure${detail == null ? '' : ' "${SapTrace.oneLine(detail!, 200)}"'}',
      'total=${_watch.elapsedMilliseconds}ms try=$attempt',
    ].join(' | ');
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
