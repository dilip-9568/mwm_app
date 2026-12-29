import 'package:flutter/foundation.dart';

import 'documents.dart';
import 'item.dart';
import 'location.dart';

/// Free-entry transactions that are built line by line by scanning.
enum TxKind { goodsReceipt, goodsIssue, stockTransfer, transferRequest }

extension TxKindX on TxKind {
  SapObject get sapObject => switch (this) {
        TxKind.goodsReceipt => SapObject.goodsReceipt,
        TxKind.goodsIssue => SapObject.goodsIssue,
        TxKind.stockTransfer => SapObject.stockTransfer,
        TxKind.transferRequest => SapObject.transferRequest,
      };

  bool get usesSource => this != TxKind.goodsReceipt;
  bool get usesTarget => this != TxKind.goodsIssue;

  /// Transfer requests are planned at warehouse level; everything else at bin level.
  bool get binLevel => this != TxKind.transferRequest;

  /// Whether quantities are checked against stock in the source location.
  bool get checksStock => this == TxKind.goodsIssue || this == TxKind.stockTransfer;
}

@immutable
class TxLine {
  const TxLine({
    required this.id,
    required this.item,
    required this.quantity,
    this.batch,
    this.serial,
    this.expiry,
    this.from,
    this.to,
    this.step = 1,
  });

  final String id;
  final Item item;
  final double quantity;
  final String? batch;
  final String? serial;
  final DateTime? expiry;

  /// ⊖ source and ⊕ target of this row. As on the legacy terminal every
  /// row keeps the location it was scanned with, so one document can span
  /// several bins.
  final LocationRef? from;
  final LocationRef? to;

  /// What +/− adds or takes away: the quantity on the scanned label (a
  /// 2.5 kg tin steps by 2.5), else 1.
  final double step;

  /// A location this kind needs is still missing (legacy orange ⚠).
  bool missingLocation(TxKind kind) => (kind.usesSource && from == null) || (kind.usesTarget && to == null);

  /// Takes from the same stock as [other]: item, batch/serial and ⊖ source.
  bool sameStock(TxLine other) =>
      item.code == other.item.code && batch == other.batch && serial == other.serial && from == other.from;

  TxLine copyWith({
    double? quantity,
    String? batch,
    String? serial,
    DateTime? expiry,
    LocationRef? from,
    LocationRef? to,
    double? step,
    bool clearBatch = false,
    bool clearSerial = false,
  }) =>
      TxLine(
        id: id,
        item: item,
        quantity: quantity ?? this.quantity,
        batch: clearBatch ? null : (batch ?? this.batch),
        serial: clearSerial ? null : (serial ?? this.serial),
        expiry: expiry ?? this.expiry,
        from: from ?? this.from,
        to: to ?? this.to,
        step: step ?? this.step,
      );
}

/// Everything needed to post a free-entry transaction.
@immutable
class TxDraft {
  const TxDraft({
    required this.kind,
    required this.lines,
    this.from,
    this.to,
    this.reference = '',
    this.remarks = '',
    this.reason,
    this.dueDate,
  });

  final TxKind kind;
  final LocationRef? from;
  final LocationRef? to;
  final List<TxLine> lines;
  final String reference;
  final String remarks;
  final String? reason;
  final DateTime? dueDate;
}

/// Result of a document posting.
@immutable
class PostingResult {
  const PostingResult({
    required this.object,
    required this.docNum,
    required this.postedAt,
    required this.lineCount,
    required this.quantity,
    this.summary = '',
    this.partial = false,
    this.alreadySaved = false,
  });

  final SapObject object;
  final int docNum;
  final DateTime postedAt;
  final int lineCount;
  final double quantity;
  final String summary;

  /// Saved with lines still open (a partial pick).
  final bool partial;

  /// Nothing was sent: SAP had saved it the time before, without an answer.
  /// Its number is not known then.
  final bool alreadySaved;
}
