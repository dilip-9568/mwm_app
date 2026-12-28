import 'package:flutter/foundation.dart';

import '../models/documents.dart';
import '../models/item.dart';
import '../models/location.dart';
import '../models/transaction.dart';

// Pure validation rules, independent of widgets. The UI maps issue codes
// to localized text (see core/utilities/message_text.dart). The same rules
// will apply when postings go to the real CIT_EWS service.

enum IssueSeverity { error, warning }

enum IssueCode {
  noLines,
  missingSource,
  missingTarget,
  missingBin,
  sameLocation,
  qtyNotPositive,
  batchRequired,
  serialRequired,
  serialQtyOne,
  duplicateSerial,
  insufficientStock,
  exceedsOpen,
  serialCountMismatch,
  notVerified,
  partialDelivery,
  incompleteLines,
  binsNotCounted,
  noUnitPrice,
  overPicked,
}

@immutable
class ValidationIssue {
  const ValidationIssue(this.severity, this.code, [this.args = const {}]);
  const ValidationIssue.error(this.code, [this.args = const {}]) : severity = IssueSeverity.error;
  const ValidationIssue.warning(this.code, [this.args = const {}]) : severity = IssueSeverity.warning;

  final IssueSeverity severity;
  final IssueCode code;
  final Map<String, String> args;

  bool get isError => severity == IssueSeverity.error;
}

extension IssueListX on List<ValidationIssue> {
  bool get hasErrors => any((i) => i.isError);
}

String _q(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

abstract final class TxValidator {
  /// Validates a free-entry transaction. [available] maps line id to the
  /// quantity available at the source location (only for stock-checked kinds).
  static List<ValidationIssue> validate(TxDraft d, {Map<String, double> available = const {}}) {
    final issues = <ValidationIssue>[];
    if (d.lines.isEmpty) issues.add(const ValidationIssue.error(IssueCode.noLines));
    // Every row carries its own ⊖/⊕ location (legacy ScanRow.FromLoc/ToLoc);
    // rows without one fall back to the draft's header location.
    LocationRef? fromOf(TxLine l) => l.from ?? d.from;
    LocationRef? toOf(TxLine l) => l.to ?? d.to;
    final rows = d.lines.isEmpty ? const <TxLine?>[null] : d.lines;
    bool any(bool Function(LocationRef? from, LocationRef? to) test) =>
        rows.any((l) => test(l == null ? d.from : fromOf(l), l == null ? d.to : toOf(l)));
    if (d.kind.usesSource && any((f, _) => f == null)) issues.add(const ValidationIssue.error(IssueCode.missingSource));
    if (d.kind.usesTarget && any((_, t) => t == null)) issues.add(const ValidationIssue.error(IssueCode.missingTarget));
    if (d.kind.binLevel) {
      if (d.kind.usesSource && any((f, _) => f != null && !f.hasBin)) {
        issues.add(const ValidationIssue.error(IssueCode.missingBin, {'side': 'source'}));
      }
      if (d.kind.usesTarget && any((_, t) => t != null && !t.hasBin)) {
        issues.add(const ValidationIssue.error(IssueCode.missingBin, {'side': 'target'}));
      }
    }
    final sameLocation = any((f, t) {
      if (f == null || t == null) return false;
      return d.kind.binLevel ? f == t : f.warehouseCode == t.warehouseCode;
    });
    if (sameLocation) issues.add(const ValidationIssue.error(IssueCode.sameLocation));
    if (d.kind == TxKind.transferRequest) {
      // Requests are planned per item; batches/serials are chosen when transferring.
      for (final l in d.lines) {
        if (l.quantity <= 0) issues.add(ValidationIssue.error(IssueCode.qtyNotPositive, {'item': l.item.code}));
      }
    } else {
      issues.addAll(validateLines(d.lines));
    }
    if (d.kind.checksStock) {
      // Rows of the same stock are checked together, and reported once.
      for (final (i, l) in d.lines.indexed) {
        final avail = available[l.id];
        if (d.lines.take(i).any(l.sameStock)) continue;
        final total = d.lines.where(l.sameStock).fold<double>(0, (s, x) => s + x.quantity);
        if (avail != null && total > avail + 1e-9) {
          issues.add(ValidationIssue.error(
              IssueCode.insufficientStock, {'item': l.item.code, 'available': _q(avail)}));
        }
      }
    }
    return issues;
  }

  static List<ValidationIssue> validateLines(List<TxLine> lines, {Set<String> checkSerialsAgainst = const {}}) {
    final issues = <ValidationIssue>[];
    final serials = <String>{...checkSerialsAgainst};
    for (final l in lines) {
      final item = l.item.code;
      if (l.quantity <= 0) issues.add(ValidationIssue.error(IssueCode.qtyNotPositive, {'item': item}));
      if (l.item.isBatch && (l.batch == null || l.batch!.isEmpty)) {
        issues.add(ValidationIssue.error(IssueCode.batchRequired, {'item': item}));
      }
      if (l.item.isSerial) {
        if (l.serial == null || l.serial!.isEmpty) {
          issues.add(ValidationIssue.error(IssueCode.serialRequired, {'item': item}));
        } else if (!serials.add(l.serial!)) {
          issues.add(ValidationIssue.error(IssueCode.duplicateSerial, {'serial': l.serial!}));
        }
        if (l.quantity != 1) issues.add(ValidationIssue.error(IssueCode.serialQtyOne, {'item': item}));
      }
    }
    return issues;
  }
}

/// One row being received against a purchase order line.
@immutable
class ReceiptLineDraft {
  const ReceiptLineDraft({this.quantity = 0, this.batch, this.serials = const [], this.expiry, this.step = 1});
  final double quantity;
  final String? batch;
  final List<String> serials;
  final DateTime? expiry;

  /// What +/− adds or takes away: the scanned label's quantity, else 1.
  final double step;

  ReceiptLineDraft copyWith({double? quantity, String? batch, List<String>? serials, DateTime? expiry, double? step}) =>
      ReceiptLineDraft(
        quantity: quantity ?? this.quantity,
        batch: batch ?? this.batch,
        serials: serials ?? this.serials,
        expiry: expiry ?? this.expiry,
        step: step ?? this.step,
      );
}

abstract final class DocumentValidators {
  static List<ValidationIssue> goodsReceiptPo(
      PurchaseOrder po, Iterable<(int lineNum, ReceiptLineDraft)> receipt, Map<String, Item> items,
      {required bool hasBin}) {
    final issues = <ValidationIssue>[];
    final active = receipt.where((r) => r.$2.quantity > 0).toList();
    if (active.isEmpty) issues.add(const ValidationIssue.error(IssueCode.noLines));
    if (!hasBin) issues.add(const ValidationIssue.error(IssueCode.missingBin, {'side': 'target'}));
    // A PO line may be received in several rows (one per scan): its open
    // quantity and price are checked once, over all of them.
    for (final lineNum in {for (final (n, _) in active) n}) {
      final line = po.lines.firstWhere((l) => l.lineNum == lineNum);
      final total = active.where((r) => r.$1 == lineNum).fold<double>(0, (s, r) => s + r.$2.quantity);
      if (total > line.openQty + 1e-9) {
        issues.add(ValidationIssue.error(IssueCode.exceedsOpen, {'item': line.itemCode, 'open': _q(line.openQty)}));
      }
      // A PO line without a unit price may not be received.
      if (line.unitPrice != null && line.unitPrice! <= 0) {
        issues.add(ValidationIssue.error(IssueCode.noUnitPrice, {'item': line.itemCode}));
      }
    }
    for (final (lineNum, d) in active) {
      final item = items[po.lines.firstWhere((l) => l.lineNum == lineNum).itemCode];
      if (item == null) continue;
      if (item.isBatch && (d.batch == null || d.batch!.isEmpty)) {
        issues.add(ValidationIssue.error(IssueCode.batchRequired, {'item': item.code}));
      }
      if (item.isSerial && d.serials.length != d.quantity) {
        issues.add(ValidationIssue.error(IssueCode.serialCountMismatch, {
          'item': item.code,
          'count': d.serials.length.toString(),
          'qty': _q(d.quantity),
        }));
      }
    }
    return issues;
  }

  /// [short] holds the stock (item -> available) of items more is picked of
  /// than their bin and batch hold, [scanned] the lines with something new to
  /// save.
  static List<ValidationIssue> picking(PickList pl, Map<int, double> picked, Map<int, List<String>> serials,
      Map<String, Item> items, Map<String, double> short, {required bool hasBin, required Set<int> scanned}) {
    final issues = <ValidationIssue>[];
    if (picked.values.every((q) => q <= 0)) issues.add(const ValidationIssue.error(IssueCode.noLines));
    if (!hasBin) issues.add(const ValidationIssue.error(IssueCode.missingBin, {'side': 'source'}));
    var incomplete = 0;
    for (final l in pl.lines) {
      final qty = picked[l.lineNum] ?? 0;
      if (qty < l.requiredQty) incomplete++;
      final item = items[l.itemCode];
      if (item != null && item.isSerial && qty > 0 && (serials[l.lineNum]?.length ?? 0) != qty) {
        issues.add(ValidationIssue.error(IssueCode.serialCountMismatch, {
          'item': item.code,
          'count': (serials[l.lineNum]?.length ?? 0).toString(),
          'qty': _q(qty),
        }));
      }
      if (qty > l.requiredQty + 1e-9) {
        // What SAP holds already can't be lowered here: that must not keep the
        // other lines from being saved.
        issues.add(scanned.contains(l.lineNum)
            ? ValidationIssue.error(IssueCode.exceedsOpen, {'item': l.itemCode, 'open': _q(l.requiredQty)})
            : ValidationIssue.warning(
                IssueCode.overPicked, {'item': l.itemCode, 'picked': _q(qty), 'required': _q(l.requiredQty)}));
      }
    }
    for (final MapEntry(key: item, value: available) in short.entries) {
      issues.add(ValidationIssue.error(IssueCode.insufficientStock, {'item': item, 'available': _q(available)}));
    }
    if (incomplete > 0) {
      issues.add(ValidationIssue.warning(IssueCode.incompleteLines, {'count': incomplete.toString()}));
    }
    return issues;
  }

  static List<ValidationIssue> delivery(PickList pl, Set<int> verified) {
    final issues = <ValidationIssue>[];
    final lines = pl.lines.where((l) => l.pickedQty > 0).toList();
    if (lines.isEmpty) issues.add(const ValidationIssue.error(IssueCode.noLines));
    final missing = lines.where((l) => !verified.contains(l.lineNum)).length;
    if (missing > 0) issues.add(ValidationIssue.error(IssueCode.notVerified, {'count': missing.toString()}));
    if (pl.lines.any((l) => l.pickedQty < l.requiredQty)) {
      issues.add(const ValidationIssue.warning(IssueCode.partialDelivery));
    }
    return issues;
  }

  /// [qty] per request line; [short] holds the stock (item -> available) of
  /// items the transfer takes more of than their bin and batch hold.
  static List<ValidationIssue> transferFromRequest(
      TransferRequest req, Map<int, double> qty, Map<String, double> short, {required bool hasBin}) {
    final issues = <ValidationIssue>[];
    if (qty.values.every((q) => q <= 0)) issues.add(const ValidationIssue.error(IssueCode.noLines));
    if (!hasBin) issues.add(const ValidationIssue.error(IssueCode.missingBin, {'side': 'target'}));
    for (final l in req.lines) {
      final q = qty[l.lineNum] ?? 0;
      if (q <= 0) continue;
      if (q > l.openQty + 1e-9) {
        issues.add(ValidationIssue.error(IssueCode.exceedsOpen, {'item': l.itemCode, 'open': _q(l.openQty)}));
      }
    }
    for (final MapEntry(key: item, value: available) in short.entries) {
      issues.add(ValidationIssue.error(IssueCode.insufficientStock, {'item': item, 'available': _q(available)}));
    }
    return issues;
  }

  static List<ValidationIssue> countingCompletion(InventoryCounting c) {
    final missing = c.bins.length - c.countedBins.length;
    return [
      if (c.countedBins.isEmpty) const ValidationIssue.error(IssueCode.noLines),
      if (missing > 0) ValidationIssue.warning(IssueCode.binsNotCounted, {'count': missing.toString()}),
    ];
  }
}
