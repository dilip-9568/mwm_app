import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/repositories/document_repositories.dart';
import '../../../shared/state/scan_drafts.dart';
import 'pick.dart';

/// What was scanned on a pick list but is not saved in SAP yet.
@immutable
class PickDraft implements ScanDraft {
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

  @override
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
  @override
  int get docEntry => absEntry;
  final String customer;
  @override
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

/// The signed-in user's paused pick lists, by their number.
class PickDrafts extends ScanDrafts<PickDraft> {
  PickDrafts() : super('pick_draft.v1', PickDraft.fromJson);
}

final pickDraftsProvider = NotifierProvider<PickDrafts, Map<int, PickDraft>>(PickDrafts.new);
