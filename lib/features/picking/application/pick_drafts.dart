import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/repositories/document_repositories.dart';
import '../../../shared/repositories/settings_repository.dart';
import '../../../shared/state/session_controller.dart';
import 'pick.dart';

/// What was scanned on a pick list but is not saved in SAP yet, kept on the
/// device so that the picker can stop (a break, a closed app, an empty
/// battery) and go on later.
@immutable
class PickDraft {
  const PickDraft({
    required this.absEntry,
    required this.customer,
    required this.changedAt,
    required this.scans,
    required this.items,
    this.pallets = const {},
    this.unanswered,
  });

  factory PickDraft.fromJson(Map<String, Object?> j) => PickDraft(
        absEntry: j['list'] as int,
        customer: j['customer'] as String,
        changedAt: DateTime.parse(j['changedAt'] as String),
        scans: [
          for (final (i, s) in (j['scans'] as List).indexed) Pick.fromJson(i + 1, s as Map<String, Object?>),
        ],
        items: {
          for (final MapEntry(:key, :value) in (j['items'] as Map<String, Object?>).entries)
            int.parse(key): value as String,
        },
        pallets: {...(j['pallets'] as List).cast<String>()},
        unanswered: switch (j['unanswered']) {
          final Map<String, Object?> a => PickAttempts.fromJson(a),
          _ => null,
        },
      );

  Map<String, Object?> toJson() => {
        'list': absEntry,
        'customer': customer,
        'changedAt': changedAt.toIso8601String(),
        'scans': [for (final s in scans) s.toJson()],
        'items': {for (final MapEntry(:key, :value) in items.entries) '$key': value},
        'pallets': [...pallets],
        'unanswered': unanswered?.toJson(),
      };

  final int absEntry;
  final String customer;

  /// When the last scan or change was made.
  final DateTime changedAt;

  /// Every scanned row, oldest first.
  final List<Pick> scans;

  /// The item of each line of [scans]: SAP may give a line to another item.
  final Map<int, String> items;

  /// NVEs taken in, which may not be scanned again.
  final Set<String> pallets;

  /// Saves of this list SAP never answered.
  final PickAttempts? unanswered;
}

/// Whose scans the drafts are: they belong to one user in one company.
final pickDraftOwnerProvider = Provider<String>((ref) {
  final s = ref.watch(sessionProvider);
  return '${s?.company.dbName ?? ''}|${s?.user.userCode ?? ''}'.toLowerCase();
});

/// The signed-in user's paused pick lists, by their number.
class PickDrafts extends Notifier<Map<int, PickDraft>> {
  static String _key(String owner, [Object absEntry = '']) => 'mwm.pick_draft.v1|$owner|$absEntry';

  @override
  Map<int, PickDraft> build() {
    final mine = _key(ref.watch(pickDraftOwnerProvider));
    final prefs = ref.watch(sharedPreferencesProvider);
    final drafts = [
      for (final key in prefs.getKeys())
        if (key.startsWith(mine)) ?_read(prefs.getString(key)!),
    ];
    return {for (final d in drafts) d.absEntry: d};
  }

  static PickDraft? _read(String raw) {
    try {
      return PickDraft.fromJson(jsonDecode(raw) as Map<String, Object?>);
    } catch (e) {
      debugPrint('Pick draft not readable: $e');
      return null;
    }
  }

  /// [owner]: whoever opened the pick list, also when somebody else has
  /// signed in by now.
  Future<void> put(String owner, PickDraft draft) {
    if (owner == ref.read(pickDraftOwnerProvider)) state = {...state, draft.absEntry: draft};
    return ref.read(sharedPreferencesProvider).setString(_key(owner, draft.absEntry), jsonEncode(draft.toJson()));
  }

  Future<void> remove(String owner, int absEntry) async {
    if (owner == ref.read(pickDraftOwnerProvider) && state.containsKey(absEntry)) {
      state = {...state}..remove(absEntry);
    }
    await ref.read(sharedPreferencesProvider).remove(_key(owner, absEntry));
  }
}

final pickDraftsProvider = NotifierProvider<PickDrafts, Map<int, PickDraft>>(PickDrafts.new);
