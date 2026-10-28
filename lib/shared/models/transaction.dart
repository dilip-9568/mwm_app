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
  });

  final String id;
  final Item item;
  final double quantity;
  final String? batch;
  final String? serial;
  final DateTime? expiry;

  TxLine copyWith({
    double? quantity,
    String? batch,
    String? serial,
    DateTime? expiry,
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

/// Result of a (simulated) document posting.
@immutable
class PostingResult {
  const PostingResult({
    required this.object,
    required this.docNum,
    required this.postedAt,
    required this.lineCount,
    required this.quantity,
    this.summary = '',
  });

  final SapObject object;
  final int docNum;
  final DateTime postedAt;
  final int lineCount;
  final double quantity;
  final String summary;
}
