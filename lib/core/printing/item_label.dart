import 'package:barcode/barcode.dart';
import 'package:flutter/foundation.dart';

import '../scanner/barcode_parser.dart';

/// Why an [ItemLabel] cannot be printed yet.
enum LabelIssue { itemMissing, itemCodeTooLong, batchRequired, batchTooLong, qtyNotPositive, qtyNotWhole, qtyTooLarge }

/// Content of one Hubergroup item label, as entered in the SAP B1
/// "Select Params" dialog: Item · Batch · Quantity · Expiry (YYMMDD).
///
/// Encoded as GS1 DataMatrix in the same element order as the real labels
/// ("2D Barcode Details.xlsx", Sheet3) so the app's own scanner reads a
/// printed label straight back:
///
/// `FNC1 240<item> FNC1 10<batch> FNC1 3103<kg> 15<YYMMDD>`
///
/// The whole SAP item code goes into AI 240 (no AI 91 container), like the
/// SAP add-on label `24049UEL5010-0132…`. Weight items use AI 310n, count
/// items AI 30.
@immutable
class ItemLabel {
  const ItemLabel({
    required this.itemCode,
    this.batch,
    required this.quantity,
    required this.byWeight,
    this.expiry,
    this.batchRequired = false,
  });

  final String itemCode;
  final String? batch;
  final double quantity;

  /// Net weight (AI 310n, up to 3 decimals) instead of a count (AI 30).
  final bool byWeight;
  final DateTime? expiry;

  /// The item is batch-managed, so a label without batch is rejected.
  final bool batchRequired;

  static const maxItemCode = 30;
  static const maxBatch = 20;

  String? get _batch => (batch == null || batch!.trim().isEmpty) ? null : batch!.trim();

  List<LabelIssue> get issues => [
        if (itemCode.isEmpty) LabelIssue.itemMissing,
        if (itemCode.length > maxItemCode) LabelIssue.itemCodeTooLong,
        if (batchRequired && _batch == null) LabelIssue.batchRequired,
        if ((_batch?.length ?? 0) > maxBatch) LabelIssue.batchTooLong,
        if (quantity <= 0) LabelIssue.qtyNotPositive,
        if (quantity > 0 && !byWeight && quantity != quantity.roundToDouble()) LabelIssue.qtyNotWhole,
        if (quantity > 0 && _quantityElement == null) LabelIssue.qtyTooLarge,
      ];

  bool get isValid => issues.isEmpty;

  /// AI 3103 (kg, 3 decimals) when it fits in six digits, otherwise fewer
  /// decimals; AI 30 for counts.
  Gs1Element? get _quantityElement {
    if (quantity <= 0) return null;
    if (!byWeight) {
      final n = quantity.round();
      return n > 99999999 ? null : Gs1Element('30', '$n');
    }
    for (var d = 3; d >= 0; d--) {
      final v = (quantity * _pow10[d]).round();
      if (v <= 999999) return Gs1Element('310$d', v.toString().padLeft(6, '0'));
    }
    return null;
  }

  static const _pow10 = [1, 10, 100, 1000];

  static String yymmdd(DateTime d) =>
      '${(d.year % 100).toString().padLeft(2, '0')}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

  /// Elements in print order. Fixed-length fields come before a trailing
  /// variable-length one so as few separators as possible are needed.
  List<Gs1Element> get elements {
    final qty = _quantityElement;
    final variableQty = qty != null && BarcodeParser.fixedLength(qty.ai) == null;
    return [
      Gs1Element('240', itemCode),
      if (_batch != null) Gs1Element('10', _batch!),
      if (qty != null && !variableQty) qty,
      if (expiry != null) Gs1Element('15', yymmdd(expiry!)),
      if (variableQty) qty,
    ];
  }

  bool _needsSeparator(int i, List<Gs1Element> els) =>
      i < els.length - 1 && BarcodeParser.fixedLength(els[i].ai) == null;

  /// What a scanner transmits for the printed code (GS between fields, no
  /// AIM prefix) – parses back to the same item, batch, quantity, expiry.
  String get scanData {
    final els = elements;
    final b = StringBuffer();
    for (var i = 0; i < els.length; i++) {
      b
        ..write(els[i].ai)
        ..write(els[i].value);
      if (_needsSeparator(i, els)) b.write(BarcodeParser.gs);
    }
    return b.toString();
  }

  /// `(240)49UEL5010-0132(10)TEST(3103)001000(15)281231`
  String get humanReadable => elements.map((e) => '(${e.ai})${e.value}').join();

  /// GS1 DataMatrix codewords: leading FNC1 marks GS1 data, FNC1 also
  /// terminates variable-length fields.
  Uint8List get dataMatrixCodewords {
    final els = elements;
    final enc = DataMatrixEncoder()..fnc1();
    for (var i = 0; i < els.length; i++) {
      enc.ascii('${els[i].ai}${els[i].value}');
      if (_needsSeparator(i, els)) enc.fnc1();
    }
    return enc.toBytes();
  }

  /// Modules along one side of the DataMatrix.
  int get dataMatrixModules => (1 / dataMatrix(1).first.height).round();

  /// Dark modules of the DataMatrix, laid out in a [size] × [size] box.
  Iterable<BarcodeBar> dataMatrix(double size) => Barcode.dataMatrix()
      .makeBytes(dataMatrixCodewords, width: size, height: size)
      .whereType<BarcodeBar>()
      .where((b) => b.black);
}
