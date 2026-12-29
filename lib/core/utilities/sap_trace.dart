import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../shared/repositories/service_layer/service_layer_client.dart';
import 'sap_error_log.dart';

/// One thing the user asked for (post a document, open a pick list). Every
/// Service Layer call made for it carries its [id] in the trace.
class TraceAction {
  TraceAction._(this.id, this.name);

  final String id;
  final String name;
  final _watch = Stopwatch()..start();

  /// Service Layer calls made so far, retries included.
  int calls = 0;

  int get ms => _watch.elapsedMilliseconds;
}

/// Diagnostic trace of everything between the user and Service Layer, one
/// line per event in `sap-trace-YYYY-MM-DD.log` next to [SapErrorLog]'s
/// files (and kept as long as they are):
///
/// * a header with app version, device, network, server, company, user and
///   time zone, at the top of each day's file and on every app start;
/// * every Service Layer call, with its timings by stage (queued, connect,
///   wait for reply, read), whether the connection was new or reused and
///   after how long idle, the SAP node (`ROUTEID`) and, when it failed, the
///   stage and kind of failure (see [ServiceLayerClient]);
/// * user actions ([action]) with their outcome, sign-in, session renewal
///   and sign-out, screen changes, scans, network changes, the app going to
///   the background and back, and uncaught app errors (their stack goes to
///   `app-errors-YYYY-MM-DD.log`).
///
/// Times are UTC so that they match the server's logs; the header gives the
/// device's offset. Passwords and session cookies are never written.
abstract final class SapTrace {
  static const prefix = 'sap-trace';

  static final _context = <String, String>{};
  static String? _headerDay;
  static final _runId = Random().nextInt(0x10000).toRadixString(16).padLeft(4, '0');
  static int _actions = 0;
  static DateTime? _backgroundSince;
  static AppLifecycleListener? _lifecycle;
  static StreamSubscription<List<ConnectivityResult>>? _network;

  /// The screen (router location) the user is on.
  static String screen = '-';

  /// Lines written, without time stamps, for tests. Null = not captured.
  @visibleForTesting
  static List<String>? captured;

  /// Reads the app and device details, then follows network changes, the
  /// app's lifecycle and uncaught errors. Call once, after
  /// [SapErrorLog.init].
  static Future<void> init() async {
    final info = await _try(PackageInfo.fromPlatform);
    _context['app'] = info == null ? '?' : '${info.version}+${info.buildNumber}';
    _context['device'] = await _device();
    _context['run'] = _runId;
    final connectivity = Connectivity();
    _context['network'] = _networkName(await _try(connectivity.checkConnectivity) ?? const []);
    _network ??= connectivity.onConnectivityChanged
        .listen((r) => setContext('network', _networkName(r)), onError: (Object _) {});
    _lifecycle ??= AppLifecycleListener(onStateChange: _lifecycleChanged);
    _hookErrors();
    event('APP', 'start');
  }

  /// Sets one header value (server, company, user, network…) and writes a
  /// line when it changes.
  static void setContext(String key, String? value) {
    final v = (value == null || value.isEmpty) ? '-' : value;
    if (_context[key] == v) return;
    _context[key] = v;
    event('CONTEXT', '$key=$v');
  }

  /// The action the current code runs for, if any.
  static TraceAction? get currentAction => Zone.current[#sapTraceAction] as TraceAction?;

  /// Runs [body] as the user action [name]: writes its start, its end with
  /// the outcome, its duration and number of Service Layer calls, and tags
  /// every call made inside it. [posting] marks an action that writes to
  /// SAP: when it fails without an answer from SAP its outcome is UNKNOWN,
  /// as the document may have been saved all the same.
  static Future<T> action<T>(String name, Future<T> Function() body, {bool posting = false}) {
    final a = TraceAction._('$_runId.${++_actions}', name);
    return runZoned(() async {
      event('ACTION', 'start "$name" screen=$screen');
      try {
        final result = await body();
        event('ACTION', 'end OK ${a.ms}ms calls=${a.calls}');
        return result;
      } catch (e) {
        event('ACTION', 'end ${outcome(e, posting: posting)} ${a.ms}ms calls=${a.calls}');
        rethrow;
      }
    }, zoneValues: {#sapTraceAction: a});
  }

  /// How an action that threw [e] ended, for the trace.
  @visibleForTesting
  static String outcome(Object e, {required bool posting}) {
    if (e is SapException) {
      if (e is UnansweredException && e.saved == SavedInSap.no) return 'NOT SAVED (no answer from SAP: ${e.failure})';
      if (e.failure != null) {
        return posting
            ? 'UNKNOWN (no answer from SAP: ${e.failure}) - the document may have been saved; check SAP before saving again'
            : 'FAILED (no answer from SAP: ${e.failure})';
      }
      if (e.status == null) return 'FAILED in app: ${oneLine(e.message)}';
      return 'REJECTED by SAP (HTTP ${e.status}${e.code == null ? '' : ', SAP ${e.code}'}): ${oneLine(e.message)}';
    }
    return 'FAILED ${e.runtimeType}: ${oneLine('$e')}';
  }

  /// One Service Layer call, already formatted by the client.
  static void call(String line, {TraceAction? op}) {
    if (op != null) op.calls++;
    _write('CALL $line', op: op);
  }

  static void event(String kind, String text) => _write('$kind $text', op: currentAction);

  /// An error nothing caught: one line in the trace, the stack in
  /// `app-errors-YYYY-MM-DD.log`.
  static void appError(Object error, StackTrace? stack, {String? where}) {
    event('APP-ERROR', '${error.runtimeType}: ${oneLine('$error')}${where == null ? '' : ' ($where)'}');
    final lines = '${stack ?? ''}'.split('\n').take(40).join('\n');
    SapErrorLog.write('app-errors', '==== ${_utc(DateTime.now())} screen=$screen ====\n'
        '${where == null ? '' : '$where\n'}${error.runtimeType}: $error\n$lines\n\n');
  }

  static void _write(String body, {TraceAction? op}) {
    final now = DateTime.now();
    final line = '${op == null ? '' : 'op=${op.id} '}$body';
    captured?.add(line);
    final out = StringBuffer();
    final day = '${now.year}-${now.month}-${now.day}';
    if (_headerDay != day) {
      _headerDay = day;
      out.writeln(_header(now));
    }
    out.writeln('${_utc(now)} $line');
    if (kDebugMode) debugPrint('TRACE $line');
    SapErrorLog.write(prefix, out.toString(), now: now);
  }

  static String _header(DateTime now) {
    final offset = now.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final h = offset.inHours.abs().toString().padLeft(2, '0');
    final m = (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');
    return '#### MWM trace · times in UTC · device time zone UTC$sign$h:$m (${now.timeZoneName}) · '
        '${[for (final e in _context.entries) '${e.key}=${e.value}'].join(' · ')}';
  }

  static void _lifecycleChanged(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
        _backgroundSince = DateTime.now();
        event('APP', 'background');
      case AppLifecycleState.resumed:
        final since = _backgroundSince;
        _backgroundSince = null;
        event('APP', since == null ? 'foreground' : 'foreground after ${seconds(DateTime.now().difference(since))}');
      case AppLifecycleState.detached:
        event('APP', 'closed');
      default:
    }
  }

  static void _hookErrors() {
    final flutter = FlutterError.onError;
    FlutterError.onError = (details) {
      appError(details.exception, details.stack, where: details.context?.toDescription());
      flutter?.call(details);
    };
    final platform = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      appError(error, stack);
      return platform?.call(error, stack) ?? false;
    };
  }

  static Future<String> _device() async {
    try {
      if (Platform.isAndroid) {
        final a = await DeviceInfoPlugin().androidInfo;
        return '${a.manufacturer} ${a.model}, Android ${a.version.release} (SDK ${a.version.sdkInt})';
      }
      return '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';
    } catch (_) {
      return Platform.operatingSystem;
    }
  }

  static String _networkName(List<ConnectivityResult> results) {
    final names = [for (final r in results) if (r != ConnectivityResult.none) r.name];
    return names.isEmpty ? 'none' : names.join('+');
  }

  static Future<T?> _try<T>(Future<T> Function() read) async {
    try {
      return await read();
    } catch (_) {
      return null;
    }
  }

  /// `2026-12-20 09:14:03.512Z`.
  static String _utc(DateTime t) {
    final u = t.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${u.year}-${two(u.month)}-${two(u.day)} ${two(u.hour)}:${two(u.minute)}:${two(u.second)}.'
        '${u.millisecond.toString().padLeft(3, '0')}Z';
  }

  /// `8.2s`.
  static String seconds(Duration d) => '${(d.inMilliseconds / 1000).toStringAsFixed(1)}s';

  /// [s] on one line, at most [max] characters.
  static String oneLine(String s, [int max = 300]) {
    final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.length <= max ? t : '${t.substring(0, max)}…';
  }
}
