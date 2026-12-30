import 'package:flutter/foundation.dart';

import '../models/documents.dart';
import '../models/location.dart';
import '../models/transaction.dart';

// Repository contracts for SAP document workflows. Every method maps to an
// endpoint proposed in MWM_API_Requirements.pdf; the Service Layer
// implementations are in `service_layer/`, wired in `providers.dart`.

@immutable
class ReceiptLineInput {
  const ReceiptLineInput({
    required this.lineNum,
    required this.quantity,
    this.batch,
    this.serials = const [],
    this.expiry,
    this.to,
  });

  final int lineNum;
  final double quantity;
  final String? batch;
  final List<String> serials;
  final DateTime? expiry;

  /// Bin this quantity is received into; a line may go into several. Null =
  /// the receipt's destination.
  final LocationRef? to;
}

/// Goods Receipt PO (OPDN) against purchase orders (OPOR).
abstract interface class PurchaseOrderRepository {
  Future<List<PurchaseOrder>> openOrders();
  Future<PurchaseOrder> order(int docEntry);

  /// [onSend] is awaited right before the receipt is sent, with what each of
  /// its lines has open in SAP: from then on SAP may hold it, whether it
  /// answers or not.
  Future<PostingResult> postReceipt(int docEntry, LocationRef destination, List<ReceiptLineInput> lines,
      {required String user, Future<void> Function(Map<int, double> open)? onSend});
}

/// What was picked on one line since the pick list was opened. A save adds it
/// to what SAP holds by then.
@immutable
class PickInput {
  const PickInput({
    required this.lineNum,
    required this.pickedQty,
    required this.binCode,
    this.byBin = const {},
    this.batchesByBin = const {},
    this.serials = const [],
  });
  final int lineNum;
  final double pickedQty;

  /// The line's current source bin; used for the whole quantity when
  /// [byBin] is empty.
  final String binCode;

  /// Quantity picked per source bin, when the line was picked from bins.
  final Map<String, double> byBin;

  /// Batches picked per source bin: bin -> batch -> quantity. Quantity of a
  /// bin beyond its batches (entered by hand, no batch scanned) is filled
  /// from the bin's stock, earliest expiry first.
  final Map<String, Map<String, double>> batchesByBin;
  final List<String> serials;
}

/// Whether SAP holds the same with [a] as with [b], per bin and batch. A
/// serial is one piece wherever it lies.
bool samePicks(List<SavedPick> a, List<SavedPick> b) {
  Map<Object, double> quantities(List<SavedPick> picks) {
    final out = <Object, double>{};
    for (final p in picks) {
      final key = p.serial ?? (p.bin, p.batch);
      out[key] = (out[key] ?? 0) + p.quantity;
    }
    // SAP keeps 6 decimals.
    return out.map((k, q) => MapEntry(k, (q * 1e6).roundToDouble()));
  }

  return mapEquals(quantities(a), quantities(b));
}

/// Pick list saves SAP never answered: it may hold them or not. Handed back
/// with the next save, so that the same picks are not added twice.
@immutable
class PickAttempts {
  const PickAttempts({required this.held, required this.sent});

  factory PickAttempts.fromJson(Map<String, Object?> j) => PickAttempts(
        held: _linesFromJson(j['held']),
        sent: [for (final s in j['sent'] as List) _linesFromJson(s)],
      );

  Map<String, Object?> toJson() => {
        'held': _linesToJson(held),
        'sent': [for (final s in sent) _linesToJson(s)],
      };

  /// What SAP held before them, per line they changed.
  final Map<int, List<SavedPick>> held;

  /// What each of them made of those lines.
  final List<Map<int, List<SavedPick>>> sent;

  /// What [line], as SAP holds it now, held before these saves: what it holds
  /// now, unless one of them got through after all. Null when it holds
  /// neither, so that nobody can tell.
  List<SavedPick>? before(PickLine line) {
    final now = line.savedPicks;
    final before = held[line.lineNum];
    if (before == null || samePicks(now, before)) return now;
    return sent.any((s) => s[line.lineNum] != null && samePicks(now, s[line.lineNum]!)) ? before : null;
  }

  /// These saves without [lines], for which it is known what became of them;
  /// null when no line is left.
  PickAttempts? without(Set<int> lines) {
    Map<int, List<SavedPick>> rest(Map<int, List<SavedPick>> m) =>
        {for (final MapEntry(:key, :value) in m.entries) if (!lines.contains(key)) key: value};
    final left = rest(held);
    return left.isEmpty ? null : PickAttempts(held: left, sent: [for (final s in sent) rest(s)]);
  }

  static Map<String, Object?> _linesToJson(Map<int, List<SavedPick>> lines) => {
        for (final MapEntry(key: line, value: picks) in lines.entries)
          '$line': [
            for (final p in picks) {'bin': p.bin, 'qty': p.quantity, 'batch': p.batch, 'serial': p.serial},
          ],
      };

  static Map<int, List<SavedPick>> _linesFromJson(Object? json) => {
        for (final MapEntry(key: line, value: picks) in (json as Map<String, Object?>).entries)
          int.parse(line): [
            for (final p in (picks as List).cast<Map<String, Object?>>())
              (
                bin: p['bin'] as String,
                quantity: (p['qty'] as num).toDouble(),
                batch: p['batch'] as String?,
                serial: p['serial'] as String?,
              ),
          ],
      };
}

/// Pick lists (OPKL).
abstract interface class PickListRepository {
  /// Pick lists that are not yet fully picked.
  Future<List<PickList>> openPickLists();
  Future<PickList> pickList(int absEntry);

  /// Adds [picks] to what SAP holds at this moment, which another device may
  /// have changed since the list was opened here. Throws, before anything is
  /// saved, when a line would hold more than it requires.
  /// [onSend] is awaited right before the save is sent: from then on SAP may
  /// hold it, whether it answers or not. What it is given goes into the next
  /// save as [unanswered], unless SAP answered this one.
  Future<PostingResult> savePick(int absEntry, List<PickInput> picks,
      {required String user, PickAttempts? unanswered, Future<void> Function(PickAttempts)? onSend});
}

/// Delivery (ODLN) created from picked pick lists.
abstract interface class DeliveryRepository {
  /// Picked or partially picked pick lists that have not been delivered.
  Future<List<PickList>> deliverable();
  Future<PostingResult> postDelivery(int absEntry, {required String user});
}

/// One scanned quantity of a pick list line; a line may have several, in
/// different batches and bins.
@immutable
class PickedTransferInput {
  const PickedTransferInput({
    required this.lineNum,
    required this.quantity,
    required this.fromBin,
    this.toBin,
    this.batch,
    this.serial,
  });
  final int lineNum;
  final double quantity;

  /// Bin it was picked from, with its [batch] or [serial] as picked.
  final String fromBin;

  /// Null in a warehouse without bins.
  final String? toBin;
  final String? batch;
  final String? serial;
}

/// Stock transfer (OWTR) of what was picked for transfer requests.
abstract interface class PickedTransferRepository {
  /// Pick lists with goods picked for a transfer request that are not
  /// transferred yet, each with these lines only ([PickList.forTransfer]).
  Future<List<PickList>> transferable();

  /// Throws, before anything is saved, when SAP holds less as picked, or as
  /// open on the request, than [rows] take. [onSend]: as for
  /// [PurchaseOrderRepository.postReceipt], with what the request rows of the
  /// lines have open.
  Future<PostingResult> postTransfer(int absEntry, List<PickedTransferInput> rows,
      {required String user, Future<void> Function(Map<int, double> open)? onSend});
}

/// Inventory transfer requests (OWTQ).
abstract interface class TransferRequestRepository {
  Future<List<TransferRequest>> requests();
  Future<PostingResult> create(TxDraft draft, {required String user});
}

/// What was counted of one item in a bin.
@immutable
class CountInput {
  const CountInput({
    this.lineNum,
    required this.itemCode,
    required this.quantity,
    this.batches = const {},
    this.expiry = const {},
    this.serials = const [],
  });

  /// The counting document's line; null for an item found in the bin that
  /// the document does not list, which gets a line of its own.
  final int? lineNum;
  final String itemCode;

  /// Null takes an earlier count back: the line is not counted again.
  final double? quantity;

  /// Counted quantity per batch, and the expiry read from its label.
  final Map<String, double> batches;
  final Map<String, DateTime> expiry;
  final List<String> serials;
}

/// Nothing was posted: SAP had saved the document before, which it gave no
/// answer to, and it was made from other rows than those posted now.
class PostedBeforeException implements Exception {
  const PostedBeforeException(this.result, this.rows);

  final PostingResult result;

  /// The rows it was made from, as they were then.
  final List<TxLine> rows;

  @override
  String toString() => 'the document before was saved as No ${result.docNum}';
}

/// The bin is counted already and locked (see [InventoryCounting.isLocked]).
class BinCountedException implements Exception {
  const BinCountedException();
}

/// Inventory counting (OINC). The app only saves counts: posting the
/// differences would close the document, so that is left to SAP.
abstract interface class CountingRepository {
  Future<List<InventoryCounting>> countings();
  Future<InventoryCounting> counting(int docEntry);

  /// Throws a [BinCountedException] when the bin was counted meanwhile, e.g.
  /// on another device. A [retry] of a save that failed may find its own
  /// count there, so it is let through.
  Future<void> saveBinCount(int docEntry, String binCode, List<CountInput> counts, {bool retry = false});
}

/// Free-entry postings: Goods Receipt (OIGN), Goods Issue (OIGE),
/// Stock Transfer (OWTR).
abstract interface class TransactionRepository {
  Future<PostingResult> post(TxDraft draft, {required String user});
}

abstract interface class ActivityRepository {
  Future<List<ActivityEntry>> recent({int limit = 50});
}
