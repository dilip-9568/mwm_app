import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/scanner/scan_notice.dart';
import '../../core/utilities/formatters.dart';
import '../repositories/settings_repository.dart';
import 'session_controller.dart';

/// What was scanned on one document but is not saved in SAP yet, kept on the
/// device so that the user can stop (a break, a closed app, an empty battery)
/// and go on later.
abstract interface class ScanDraft {
  /// The document's key in SAP.
  int get docEntry;

  /// When the last scan or change was made.
  DateTime get changedAt;

  Map<String, Object?> toJson();
}

/// Whose scans the drafts are: they belong to one user in one company.
final scanDraftOwnerProvider = Provider<String>((ref) {
  final s = ref.watch(sessionProvider);
  return '${s?.company.dbName ?? ''}|${s?.user.userCode ?? ''}'.toLowerCase();
});

/// The signed-in user's paused documents of one kind, by their key in SAP.
abstract class ScanDrafts<D extends ScanDraft> extends Notifier<Map<int, D>> {
  ScanDrafts(this._kind, this._fromJson);

  /// Names the kind of document, and the version of its JSON.
  final String _kind;
  final D Function(Map<String, Object?> json) _fromJson;

  String _key(String owner, [Object docEntry = '']) => 'mwm.$_kind|$owner|$docEntry';

  @override
  Map<int, D> build() {
    final mine = _key(ref.watch(scanDraftOwnerProvider));
    final prefs = ref.watch(sharedPreferencesProvider);
    final drafts = [
      for (final key in prefs.getKeys())
        if (key.startsWith(mine)) ?_read(prefs.getString(key)!),
    ];
    return {for (final d in drafts) d.docEntry: d};
  }

  D? _read(String raw) {
    try {
      return _fromJson(jsonDecode(raw) as Map<String, Object?>);
    } catch (e) {
      debugPrint('$_kind not readable: $e');
      return null;
    }
  }

  /// [owner]: whoever opened the document, also when somebody else has signed
  /// in by now.
  Future<void> put(String owner, D draft) {
    if (owner == ref.read(scanDraftOwnerProvider)) state = {...state, draft.docEntry: draft};
    return ref.read(sharedPreferencesProvider).setString(_key(owner, draft.docEntry), jsonEncode(draft.toJson()));
  }

  Future<void> remove(String owner, int docEntry) async {
    if (owner == ref.read(scanDraftOwnerProvider) && state.containsKey(docEntry)) {
      state = {...state}..remove(docEntry);
    }
    await ref.read(sharedPreferencesProvider).remove(_key(owner, docEntry));
  }
}

/// Why a scanned row can't be saved as it is: SAP changed after the scan was
/// checked, usually while the document was paused.
enum ScanProblem {
  /// Its line holds more than it still takes.
  overLine,

  /// Its bin holds some of it, but less than is taken from there.
  binShort,

  /// Its bin does not hold it any more.
  notInBin,

  /// More of its batch and bin is scanned than the pick list holds as picked.
  notPicked,
}

/// Said when a paused document is opened: [count] scans are back, [misfits] of
/// them no longer fit SAP, and [inSap] others turned out to be saved.
ScanNotice resumedNotice({required int count, required int misfits, required int inSap, required DateTime at}) {
  final now = DateTime.now();
  final today = (at.year, at.month, at.day) == (now.year, now.month, now.day);
  final args = {
    'count': '$count',
    'saved': '$inSap',
    'misfits': '$misfits',
    'time': today ? Fmt.time(at) : Fmt.dateTime(at),
  };
  return switch ((count, misfits, inSap)) {
    (0, _, 0) => ScanNotice(ScanTone.info, NoticeCode.ready),
    (0, _, _) => ScanNotice(ScanTone.success, NoticeCode.scansInSap, args),
    (_, > 0, _) => ScanNotice(ScanTone.warning, NoticeCode.scansMisfit, args),
    (_, _, > 0) => ScanNotice(ScanTone.info, NoticeCode.scansPartInSap, args),
    _ => ScanNotice(ScanTone.info, NoticeCode.scansRestored, args),
  };
}
