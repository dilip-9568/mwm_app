import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../models/documents.dart';
import '../../models/transaction.dart';
import '../document_repositories.dart';

/// Documents posted from this device, newest first.
///
/// Service Layer has no "posted from the app" list, so live sessions keep
/// their own log in SharedPreferences (no sensitive data: document numbers,
/// counts and the user's code and display name). The log is shared by all
/// users of the device; [recent] shows the signed-in user's own postings.
class LocalActivityRepository implements ActivityRepository {
  LocalActivityRepository(this._prefs, {required this.companyDb, this.userCode = '', this.userName = ''});

  final SharedPreferences _prefs;
  final String companyDb;

  /// The signed-in user, whose postings [recent] returns and [record] stamps.
  final String userCode;
  final String userName;
  static const _max = 200;

  String get _key => 'cit_mwm.activity.v1.$companyDb';

  /// The signed-in user's postings. Entries saved before the user code was
  /// recorded are matched by display name.
  @override
  Future<List<ActivityEntry>> recent({int limit = 50}) async =>
      _load().where(isOwn).take(limit).toList();

  /// Every posting from this device, whoever made it.
  Future<List<ActivityEntry>> deviceLog({int limit = 50}) async => _load().take(limit).toList();

  bool isOwn(ActivityEntry e) => e.userCode.isNotEmpty
      ? e.userCode.toLowerCase() == userCode.toLowerCase()
      : e.user == userName;

  /// Adds a posting to the log and returns it unchanged.
  Future<PostingResult> record(PostingResult r, String user) async {
    final entry = ActivityEntry(
      id: '${r.object.objType}-${r.docNum}-${r.postedAt.microsecondsSinceEpoch}',
      object: r.object,
      docNum: r.docNum,
      timestamp: r.postedAt,
      lineCount: r.lineCount,
      quantity: r.quantity,
      summary: r.summary,
      user: user,
      userCode: userCode,
    );
    final all = [entry, ..._load()].take(_max).toList();
    await _prefs.setString(_key, jsonEncode([for (final e in all) _toJson(e)]));
    return r;
  }

  List<ActivityEntry> _load() {
    final raw = _prefs.getString(_key);
    if (raw == null) return const [];
    try {
      return [for (final j in (jsonDecode(raw) as List).cast<Map<String, Object?>>()) ?_fromJson(j)];
    } on Object {
      return const [];
    }
  }

  static Map<String, Object?> _toJson(ActivityEntry e) => {
        'id': e.id,
        'obj': e.object.objType,
        'doc': e.docNum,
        'ts': e.timestamp.toIso8601String(),
        'lines': e.lineCount,
        'qty': e.quantity,
        'summary': e.summary,
        'user': e.user,
        if (e.userCode.isNotEmpty) 'code': e.userCode,
      };

  static ActivityEntry? _fromJson(Map<String, Object?> j) {
    final object = SapObject.values.where((o) => o.objType == j['obj']).firstOrNull;
    final ts = DateTime.tryParse('${j['ts']}');
    if (object == null || ts == null) return null;
    return ActivityEntry(
      id: '${j['id']}',
      object: object,
      docNum: (j['doc'] as num).toInt(),
      timestamp: ts,
      lineCount: (j['lines'] as num).toInt(),
      quantity: (j['qty'] as num).toDouble(),
      summary: '${j['summary']}',
      user: '${j['user']}',
      userCode: '${j['code'] ?? ''}',
    );
  }
}
