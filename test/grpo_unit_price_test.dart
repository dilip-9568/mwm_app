import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/item.dart';
import 'package:mwm_app/shared/validation/validators.dart';

const _items = {
  'A': Item(code: 'A', description: 'A', group: '', uom: 'Kg', gtin: ''),
  'B': Item(code: 'B', description: 'B', group: '', uom: 'Kg', gtin: ''),
};

PurchaseOrder _po(List<PoLine> lines) => PurchaseOrder(
      docEntry: 3,
      docNum: 3,
      vendor: const BusinessPartner(cardCode: 'S0004', name: 'Vendor', city: ''),
      docDate: DateTime(2026, 12, 16),
      dueDate: DateTime(2026, 12, 16),
      warehouseCode: 'MGS',
      lines: lines,
    );

List<ValidationIssue> _check(PurchaseOrder po, Map<int, double> qty) => DocumentValidators.goodsReceiptPo(
      po,
      [for (final e in qty.entries) (e.key, ReceiptLineDraft(quantity: e.value))],
      _items,
      hasBin: true,
    );

void main() {
  final po = _po(const [
    PoLine(lineNum: 0, itemCode: 'A', orderedQty: 10, unitPrice: 0),
    PoLine(lineNum: 1, itemCode: 'B', orderedQty: 10, unitPrice: 2.5),
  ]);

  test('a received line without a unit price in the PO blocks adding the GR from Order', () {
    final issues = _check(po, {0: 1});
    expect(issues.hasErrors, isTrue);
    final issue = issues.singleWhere((i) => i.code == IssueCode.noUnitPrice);
    expect(issue.args['item'], 'A');
  });

  test('lines with a unit price, and unscanned lines without one, do not block', () {
    expect(_check(po, {1: 1}), isEmpty);
  });
}
