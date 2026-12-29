import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/documents.dart';
import '../models/location.dart';
import '../models/transaction.dart';
import '../state/scan_drafts.dart';

/// One scanned row of a document that is posted as a whole: a receipt of a
/// purchase order or a transfer of a request.
abstract interface class DocRow<R> {
  int get id;
  int get lineNum;
  double get quantity;

  /// Its bins, batch and serials, as shown when the user is asked about it.
  String get place;
  Map<String, Object?> toJson();

  /// What is left of the row when SAP holds [sent] of it; null for nothing.
  R? without(R sent);
}

/// A document SAP never answered: it may hold it or not. All of its lines or
/// none, as SAP adds a document in one go.
@immutable
class UnansweredPost<R extends DocRow<R>> {
  const UnansweredPost({required this.open, required this.rows});

  /// What each of its lines had open in SAP right before it was sent.
  final Map<int, double> open;

  /// The rows as they were sent.
  final List<R> rows;

  /// Whether SAP holds it, by what the lines have open now. Null when somebody
  /// changed them since, so that nobody can tell.
  bool? isIn(Map<int, double> openNow) {
    final lines = open.keys.where(openNow.containsKey);
    double sent(int n) => rows.where((r) => r.lineNum == n).fold(0, (s, r) => s + r.quantity);
    // SAP keeps 6 decimals.
    bool all(double Function(int line) expected) => lines.every((n) => (openNow[n]! - expected(n)).abs() < 1e-6);
    if (all((n) => open[n]!)) return false;
    return all((n) => max(0, open[n]! - sent(n))) ? true : null;
  }

  /// [now] without what was sent: rows changed since keep the difference.
  List<R> leftOf(List<R> now) {
    final sent = {for (final r in rows) r.id: r};
    return [
      for (final r in now)
        if (sent[r.id] case final s?) ?r.without(s) else r,
    ];
  }

  UnansweredPost.fromJson(Map<String, Object?> j, R Function(Map<String, Object?>) row)
      : open = {
          for (final MapEntry(:key, :value) in (j['open'] as Map<String, Object?>).entries)
            int.parse(key): (value as num).toDouble(),
        },
        rows = _rows(j['rows'], row);

  Map<String, Object?> toJson() => {
        'open': {for (final MapEntry(:key, :value) in open.entries) '$key': value},
        'rows': [for (final r in rows) r.toJson()],
      };
}

List<R> _rows<R>(Object? json, R Function(Map<String, Object?>) row) =>
    [for (final r in json as List) row(r as Map<String, Object?>)];

/// Refuses to post again while only the user can tell whether SAP holds the
/// last one.
const unansweredChanged = 'SAP did not answer the last posting, and this document was changed in SAP since. '
    'Go back to the scans: the app then asks what to do with them. Nothing was posted now.';

/// Nothing is left to post: SAP saved it the time before, without an answer.
PostingResult alreadyIn(SapObject object) => PostingResult(
    object: object, docNum: 0, postedAt: DateTime.now(), lineCount: 0, quantity: 0, alreadySaved: true);

/// A document with scans that are not posted yet. The screen comes back as it
/// was left: with its bins, its lock and the selected row, so that the next
/// bin scanned means the same as it would have then.
@immutable
class DocDraft<R extends DocRow<R>> implements ScanDraft {
  const DocDraft({
    required this.docEntry,
    required this.docNum,
    required this.title,
    required this.changedAt,
    required this.rows,
    required this.items,
    required this.destination,
    this.destinationLocked = false,
    this.bins = const {},
    this.selected,
    this.selectedRow,
    this.pallets = const {},
    this.unanswered,
  });

  factory DocDraft.fromJson(Map<String, Object?> j, R Function(Map<String, Object?>) row) => DocDraft(
        docEntry: j['doc'] as int,
        docNum: j['num'] as int,
        title: j['title'] as String,
        changedAt: DateTime.parse(j['changedAt'] as String),
        rows: _rows(j['rows'], row),
        items: {
          for (final MapEntry(:key, :value) in (j['items'] as Map<String, Object?>).entries)
            int.parse(key): value as String,
        },
        destination: locationFromJson(j['to'])!,
        destinationLocked: j['locked'] as bool,
        bins: (j['bins'] as Map<String, Object?>).cast<String, String>(),
        selected: j['line'] as int?,
        selectedRow: j['row'] as int?,
        pallets: {...(j['pallets'] as List).cast<String>()},
        unanswered: switch (j['unanswered']) {
          final Map<String, Object?> a => UnansweredPost.fromJson(a, row),
          _ => null,
        },
      );

  @override
  Map<String, Object?> toJson() => {
        'doc': docEntry,
        'num': docNum,
        'title': title,
        'changedAt': changedAt.toIso8601String(),
        'rows': [for (final r in rows) r.toJson()],
        'items': {for (final MapEntry(:key, :value) in items.entries) '$key': value},
        'to': locationToJson(destination),
        'locked': destinationLocked,
        'bins': bins,
        'line': selected,
        'row': selectedRow,
        'pallets': [...pallets],
        'unanswered': unanswered?.toJson(),
      };

  @override
  final int docEntry;
  final int docNum;

  /// Vendor, or the two warehouses: what the overview shows.
  final String title;
  @override
  final DateTime changedAt;

  /// Every scanned row, oldest first.
  final List<R> rows;

  /// The item of each line of [rows]: SAP may give a line to another item.
  final Map<int, String> items;

  /// Bin shown in the header, and whether it was locked there.
  final LocationRef destination;
  final bool destinationLocked;

  /// The other bins scanned or chosen, by what they are for: the warehouse
  /// received into, or the request line taken from.
  final Map<String, String> bins;

  final int? selected;
  final int? selectedRow;

  /// NVEs taken in, which may not be scanned again.
  final Set<String> pallets;

  /// The last posting of these scans, when SAP never answered it.
  final UnansweredPost<R>? unanswered;

  /// The rows to go on with, checked against the document as SAP holds it now:
  /// what each line has [open], and whether a line [still] takes a row of an
  /// item. Nothing is dropped without telling the user.
  Resumed<R> resume({required Map<int, double> open, required bool Function(R row, String item) still}) {
    var left = rows;
    var asked = unanswered;
    switch (asked?.isIn(open)) {
      case true:
        left = asked!.leftOf(rows);
        asked = null;
      case false:
        asked = null;
      case null:
    }
    bool isGone(R r) => !still(r, items[r.lineNum] ?? '');
    final kept = [for (final r in left) if (!isGone(r)) r];
    // There is nothing to ask about rows that are gone.
    final sent = {for (final r in asked?.rows ?? <R>[]) r.id};
    final unsure = {for (final r in kept) if (sent.contains(r.id)) r.id};
    return (
      rows: kept,
      gone: [for (final r in left) if (isGone(r)) (itemCode: items[r.lineNum] ?? '', row: r)],
      unsure: unsure,
      inSap: rows.length - left.length,
      unanswered: unsure.isEmpty ? null : asked,
    );
  }
}

/// [unsure]: rows nobody can tell of whether SAP holds them, by their id.
/// [inSap]: how many others turned out to be saved, and left the list.
typedef Resumed<R extends DocRow<R>> = ({
  List<R> rows,
  List<({String itemCode, R row})> gone,
  Set<int> unsure,
  int inSap,
  UnansweredPost<R>? unanswered,
});

/// The paused documents of one kind.
class DocDrafts<R extends DocRow<R>> extends ScanDrafts<DocDraft<R>> {
  DocDrafts(String kind, R Function(Map<String, Object?>) row) : super(kind, (j) => DocDraft.fromJson(j, row));
}

Map<String, Object?>? locationToJson(LocationRef? loc) =>
    loc == null ? null : {'whs': loc.warehouseCode, 'bin': loc.binCode};

LocationRef? locationFromJson(Object? json) => switch (json) {
      final Map<String, Object?> j => LocationRef(j['whs'] as String, j['bin'] as String?),
      _ => null,
    };
