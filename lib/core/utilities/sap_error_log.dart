import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Keeps every failed Service Layer call in a plain-text file on the device,
/// one file per day (`sap-errors-YYYY-MM-DD.log`), in every build mode, and
/// every successful write (POST/PATCH/DELETE) in `sap-success-YYYY-MM-DD.log`
/// next to it, with the request sent and the reply.
///
/// On Android the files go to the public `Download/CIT MWM` folder, so any
/// file manager on the phone opens them (Android 11+ lets an app create
/// files there without a permission). If that folder cannot be used, they go
/// to the app's own external folder (`Android/data/<package>/files/logs`).
/// Files older than [keepDays] are deleted on start.
abstract final class SapErrorLog {
  static const keepDays = 14;
  static const _maxBody = 20000;
  static const _androidPublicDir = '/storage/emulated/0/Download/CIT MWM';

  static Directory? _dir;
  static Future<void> _writes = Future.value();

  /// Per day, the number added to the file name after a file of that name
  /// could not be written: after a reinstall Android no longer lets the app
  /// write to the files its earlier install created.
  static final _fileSuffix = <String, int>{};

  /// The folder the log files are written to, once [init] has run.
  static Directory? get directory => _dir;

  /// Writes to [dir] instead of the platform folder [init] finds.
  @visibleForTesting
  static set directory(Directory? dir) {
    _dir = dir;
    _fileSuffix.clear();
  }

  /// Completes once every recorded entry is on disk.
  static Future<void> flush() => _writes;

  /// Finds the log folder and prunes old files. Until this has run (and in
  /// tests, where it never runs) entries only go to the debug console.
  static Future<void> init() async {
    try {
      _dir = await _publicDir() ?? await _privateDir();
      debugPrint('SAP error log: ${_dir!.path}');
      final cutoff = DateTime.now().subtract(const Duration(days: keepDays));
      await for (final f in _dir!.list()) {
        if (f is File && f.path.endsWith('.log') && (await f.lastModified()).isBefore(cutoff)) {
          // A file left by an earlier install cannot be deleted; keep it.
          await f.delete().then<void>((_) {}, onError: (_) {});
        }
      }
    } catch (e) {
      debugPrint('SAP error log unavailable: $e');
    }
  }

  static Future<Directory?> _publicDir() async {
    if (!Platform.isAndroid) return null;
    try {
      return await Directory(_androidPublicDir).create(recursive: true);
    } on FileSystemException {
      return null;
    }
  }

  static Future<Directory> _privateDir() async {
    final base = Platform.isAndroid ? await getExternalStorageDirectory() : null;
    return Directory('${(base ?? await getApplicationSupportDirectory()).path}/logs').create(recursive: true);
  }

  /// Records one failed call. [status] is null when the server was not
  /// reached; [request] must not hold a password.
  static void record({
    required String method,
    required String target,
    required String message,
    int? status,
    int? code,
    String? request,
    String? reply,
    String? trace,
  }) =>
      _record('sap-errors', method, target, message, status, code, request, reply, trace);

  /// Records one successful write; [request] must not hold a password.
  static void success({
    required String method,
    required String target,
    required int status,
    String? request,
    String? reply,
  }) =>
      _record('sap-success', method, target, null, status, null, request, reply, null);

  static void _record(String prefix, String method, String target, String? message, int? status, int? code,
      String? request, String? reply, String? trace) {
    final now = DateTime.now();
    final entry = StringBuffer()
      ..writeln('==== ${_stamp(now)} ====')
      ..writeln('$method ${target.isEmpty ? '/' : target} -> '
          '${status == null ? 'not reached' : 'HTTP $status'}${code == null ? '' : ', SAP $code'}');
    if (message != null) entry.writeln(message);
    if (trace != null) entry.writeln('trace: $trace');
    if (request != null && request.isNotEmpty) entry.writeln('request: ${_cap(request)}');
    if (reply != null && reply.trim().isNotEmpty) entry.writeln('reply: ${_cap(reply.trim())}');
    entry.writeln();
    final text = entry.toString();

    if (kDebugMode) debugPrint(text);
    write(prefix, text, now: now);
  }

  /// Appends [text] to today's `[prefix]-YYYY-MM-DD.log` in the log folder
  /// (nothing before [init] has found it). Writes keep their order.
  static void write(String prefix, String text, {DateTime? now}) {
    final dir = _dir;
    if (dir == null) return;
    final day = '$prefix-${_stamp(now ?? DateTime.now()).substring(0, 10)}';
    _writes = _writes
        .then((_) => _append(dir, day, text))
        .then<void>((_) {}, onError: (Object e) => debugPrint('SAP log write failed: $e'));
  }

  /// Appends [text] to the file named [day] (`sap-errors-YYYY-MM-DD`),
  /// moving on to `… (2).log`, `… (3).log` when a file cannot be written.
  static Future<void> _append(Directory dir, String day, String text) async {
    for (var attempt = 0; ; attempt++) {
      final n = _fileSuffix[day] ?? 1;
      final file = File('${dir.path}/$day${n == 1 ? '' : ' ($n)'}.log');
      try {
        await file.writeAsString(text, mode: FileMode.append, flush: true);
        return;
      } on FileSystemException {
        if (attempt >= 5) rethrow;
        _fileSuffix[day] = n + 1;
      }
    }
  }

  static String _cap(String s) => s.length <= _maxBody ? s : '${s.substring(0, _maxBody)}… (${s.length} chars)';

  static String _stamp(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }
}
