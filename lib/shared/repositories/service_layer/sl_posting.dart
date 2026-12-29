import 'dart:convert';
import 'dart:math' show min;

import 'package:flutter/foundation.dart';

import '../../../core/utilities/sap_trace.dart';
import '../../models/transaction.dart';
import '../document_repositories.dart';
import 'service_layer_client.dart';

/// Posts new documents so that none is saved twice. SAP may save a document
/// and the answer still get lost: the client's server dropped 28 calls in one
/// day (log of 2026-12-28), and the user then posts the same goods again.
///
/// A document without an answer is therefore looked up in SAP, at once and
/// again before the next one is sent. Kept for as long as the user is signed
/// in, so that leaving the page does not lose it.
class SlPosting {
  SlPosting(this._sl);
  final ServiceLayerClient _sl;

  /// Documents SAP has not answered for, by the `key` of [post].
  final _unanswered = <String, List<_Sent>>{};

  /// Saves what [bodies] returns as new documents of [entity], all or none,
  /// and returns what [saved] makes of the number of the last one.
  ///
  /// When SAP turns out to hold the one before, nothing is sent: it is the
  /// result if it was posted from the same [rows], else a
  /// [PostedBeforeException] tells about it. Throws an [UnansweredException]
  /// when SAP does not answer. [key] tells apart documents that have nothing
  /// to do with each other.
  Future<PostingResult> post(
    String entity, {
    String? key,
    List<TxLine> rows = const [],
    required Future<List<Json>> Function() bodies,
    required Future<PostingResult> Function(int docNum) saved,
  }) async {
    final id = key ?? entity;
    final List<Json> docs;
    final int? after;
    try {
      if (await _savedBefore(entity, id, rows) case final result?) return result;
      docs = await bodies();
      after = await _newest(entity);
    } on SapException catch (e) {
      if (e.failure == null) rethrow;
      // Nothing was sent now, but maybe before.
      throw UnansweredException(e, _unanswered.containsKey(id) ? SavedInSap.checkedNext : SavedInSap.no);
    }
    final Json reply;
    try {
      reply = docs.length == 1
          ? await _sl.post(entity, docs.single)
          : (await _sl.postAll([for (final d in docs) (entity, d)])).last;
    } on SapException catch (e) {
      // SAP answered that it did not save it.
      if (e.failure == null) rethrow;
      // Without a connection it was not even sent.
      if (!e.failure!.endsWith('@connect')) {
        if (after == null) throw UnansweredException(e, SavedInSap.unknown);
        (_unanswered[id] ??= []).add(_Sent(after: after, body: docs.last, rows: rows, saved: saved));
      }
      try {
        if (await _savedBefore(entity, id, rows) case final result?) return result;
      } on SapException {
        throw UnansweredException(e, SavedInSap.checkedNext);
      }
      throw UnansweredException(e, SavedInSap.no);
    }
    _unanswered.remove(id);
    return saved((reply['DocNum'] as num?)?.toInt() ?? 0);
  }

  /// `DocEntry` of the newest [entity], 0 without any: what is saved from now
  /// on gets a higher one. It is also the first call after a pause, which the
  /// server drops most (one in six on 2026-12-28), and a read can be repeated.
  /// Null when SAP refuses it: posting must not depend on it.
  Future<int?> _newest(String entity) async {
    try {
      final rows =
          await _sl.getAll(entity, query: {r'$select': 'DocEntry', r'$orderby': 'DocEntry desc', r'$top': '1'});
      return rows.isEmpty ? 0 : _docEntry(rows.first);
    } on SapException catch (e) {
      if (e.failure != null) rethrow;
      return null;
    }
  }

  /// What came of the documents without an answer: the result of the one SAP
  /// holds, or null for none.
  Future<PostingResult?> _savedBefore(String entity, String id, List<TxLine> rows) async {
    final sent = _unanswered[id];
    if (sent == null) return null;
    final found = await _find(entity, sent);
    SapTrace.event('POST', '$entity without an answer: ${found == null ? 'not in SAP' : 'saved as No ${found.docNum}'}');
    // Not dropped yet: SAP may still be working on it.
    if (found == null) return null;
    final (:doc, :docNum) = found;
    final same = listEquals(doc.rows, rows);
    sent.remove(doc);
    if (same || sent.isEmpty) _unanswered.remove(id);
    final result = await doc.saved(docNum);
    return same ? result : throw PostedBeforeException(result, doc.rows);
  }

  /// The document of [sent] that SAP holds.
  Future<({_Sent doc, int docNum})?> _find(String entity, List<_Sent> sent) async {
    final after = sent.map((s) => s.after).reduce(min);
    final newer = await _sl.getAll(entity, query: {
      r'$select': 'DocEntry,DocNum,Comments',
      r'$filter': 'DocEntry gt $after',
      r'$orderby': 'DocEntry',
    });
    bool mayBe(Json head, _Sent s) => _docEntry(head) > s.after && _text(head['Comments']) == _text(s.body['Comments']);
    final likely = [
      for (final h in newer)
        if (sent.any((s) => mayBe(h, s))) h,
    ];
    const perBatch = 20;
    for (var i = 0; i < likely.length; i += perBatch) {
      final heads = likely.skip(i).take(perBatch).toList();
      final docs = await _sl.batchGet([for (final h in heads) ('$entity(${_docEntry(h)})', null)]);
      for (final (n, head) in heads.indexed) {
        final doc = jsonDecode(docs[n]) as Json;
        for (final s in sent.reversed) {
          if (mayBe(head, s) && isSameDocument(doc, s.body)) return (doc: s, docNum: (head['DocNum'] as num).toInt());
        }
      }
    }
    return null;
  }

  static int _docEntry(Json doc) => (doc['DocEntry'] as num).toInt();

  /// SAP may hand line breaks back differently.
  static String _text(Object? v) => '${v ?? ''}'.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// A document sent to SAP without an answer.
class _Sent {
  const _Sent({required this.after, required this.body, required this.rows, required this.saved});

  /// The newest `DocEntry` right before it was sent.
  final int after;
  final Json body;
  final List<TxLine> rows;
  final Future<PostingResult> Function(int docNum) saved;
}

/// Whether [doc], as SAP holds it, is what was sent as [body]. What SAP adds
/// or fills in by itself (prices, dates, a default bin) does not matter.
@visibleForTesting
bool isSameDocument(Json doc, Json body) {
  final lines = body.containsKey('StockTransferLines') ? 'StockTransferLines' : 'DocumentLines';
  final (got, sent) = (_rows(doc, lines), _rows(body, lines));
  return _same(doc, body, const ['CardCode', 'U_PickerNm']) &&
      got.length == sent.length &&
      [
        for (final (i, s) in sent.indexed)
          _same(got[i], s, const ['ItemCode', 'WarehouseCode', 'FromWarehouseCode', 'BaseEntry', 'BaseLine']) &&
              _near(got[i]['Quantity'], s['Quantity']) &&
              _sameParts(got[i], s, 'BatchNumbers', const ['BatchNumber']) &&
              _sameParts(got[i], s, 'SerialNumbers', const ['InternalSerialNumber']) &&
              _sameParts(got[i], s, 'DocumentLinesBinAllocations', const ['BinAbsEntry']) &&
              _sameParts(got[i], s, 'StockTransferLinesBinAllocations', const ['BinAbsEntry', 'BinActionType']),
      ].every((same) => same);
}

List<Json> _rows(Json of, String key) => ((of[key] as List?) ?? const []).cast<Json>();

bool _same(Json got, Json sent, List<String> keys) => keys.every((k) => sent[k] == null || '${got[k]}' == '${sent[k]}');

/// SAP rounds to the company's decimals: two or more.
bool _near(Object? a, Object? b) => (((a as num?) ?? 0) - ((b as num?) ?? 0)).abs() < 0.00501;

/// Whether the quantities per batch, serial or bin are the same. Those SAP
/// does not show say nothing either way.
bool _sameParts(Json got, Json sent, String key, List<String> by) {
  Map<String, num> total(List<Json> parts) {
    final out = <String, num>{};
    for (final p in parts) {
      final k = by.map((f) => p[f]).join('|');
      out[k] = (out[k] ?? 0) + ((p['Quantity'] as num?) ?? 0);
    }
    return out;
  }

  final (a, b) = (total(_rows(got, key)), total(_rows(sent, key)));
  if (a.isEmpty || b.isEmpty) return true;
  return a.length == b.length && b.entries.every((e) => a.containsKey(e.key) && _near(a[e.key], e.value));
}
