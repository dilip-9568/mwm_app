import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/mock_data/mock_store.dart';
import 'package:mwm_app/core/mock_data/seed_data.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/repositories/document_repositories.dart';
import 'package:mwm_app/shared/repositories/mock/mock_document_repositories.dart';
import 'package:mwm_app/shared/validation/validators.dart';

void main() {
  final now = DateTime(2026, 10, 27, 9);

  test('seed data is deterministic', () {
    final a = MockStore(now: now);
    final b = MockStore(now: now);
    expect(a.stock.length, b.stock.length);
    expect(a.onHand('BRG-2001'), b.onHand('BRG-2001'));
    expect(a.items.length, greaterThan(80));
  });

  test('every seeded pick list line points to a stocked bin', () {
    final s = MockStore(now: now);
    for (final pl in s.pickLists.values) {
      for (final line in pl.lines) {
        expect(s.available(line.itemCode, pl.warehouseCode, bin: line.binCode), greaterThan(0),
            reason: 'OPKL ${pl.absEntry} line ${line.lineNum}');
      }
    }
  });

  test('demo GTINs and pallets resolve', () {
    final s = MockStore(now: now);
    final item = s.items['FAS-1001']!;
    expect(s.itemByGtin(item.gtin)?.code, 'FAS-1001');
    expect(s.pallets.containsKey(demoSscc(1)), isTrue);
    expect(s.recordForSerial('SN-HYD3010-0007')?.binCode, '01-B-01-02');
  });

  test('stock transfer moves batch stock between bins', () async {
    final s = MockStore(now: now);
    final repo = MockTransactionRepository(s);
    final item = s.items['BRG-2001']!;
    final before = s.available('BRG-2001', '01', bin: '01-B-02-03', batch: 'B2410-017');
    await repo.post(
      TxDraft(
        kind: TxKind.stockTransfer,
        from: const LocationRef('01', '01-B-02-03'),
        to: const LocationRef('01', '01-C-01-01'),
        lines: [TxLine(id: 'x', item: item, quantity: 10, batch: 'B2410-017')],
      ),
      user: 'test',
    );
    expect(s.available('BRG-2001', '01', bin: '01-B-02-03', batch: 'B2410-017'), before - 10);
    expect(s.available('BRG-2001', '01', bin: '01-C-01-01', batch: 'B2410-017'), 10);
    expect(s.activities.first.object, SapObject.stockTransfer);
  });

  test('goods receipt PO updates open quantity and stock', () async {
    final s = MockStore(now: now);
    final repo = MockPurchaseOrderRepository(s);
    final before = s.available('FAS-1001', '01', bin: '01-RECV');
    await repo.postReceipt(512, const LocationRef('01', '01-RECV'), const [ReceiptLineInput(lineNum: 0, quantity: 500)],
        user: 'test');
    expect(s.purchaseOrders[512]!.lines.first.openQty, 1500);
    expect(s.purchaseOrders[512]!.status, PoStatus.partiallyReceived);
    expect(s.available('FAS-1001', '01', bin: '01-RECV'), before + 500);
  });

  group('validation', () {
    final s = MockStore(now: now);

    test('stock transfer needs distinct bins and enough stock', () {
      final issues = TxValidator.validate(
        TxDraft(
          kind: TxKind.stockTransfer,
          from: const LocationRef('01', '01-A-01-01'),
          to: const LocationRef('01', '01-A-01-01'),
          lines: [TxLine(id: 'a', item: s.items['FAS-1001']!, quantity: 50)],
        ),
        available: const {'a': 20},
      );
      expect(issues.map((i) => i.code), containsAll([IssueCode.sameLocation, IssueCode.insufficientStock]));
    });

    test('batch and serial items need tracking data', () {
      final issues = TxValidator.validateLines([
        TxLine(id: 'a', item: s.items['BRG-2001']!, quantity: 2),
        TxLine(id: 'b', item: s.items['HYD-3010']!, quantity: 2, serial: 'SN-1'),
      ]);
      expect(issues.map((i) => i.code), containsAll([IssueCode.batchRequired, IssueCode.serialQtyOne]));
    });

    test('transfer requests ignore batch rules', () {
      final issues = TxValidator.validate(TxDraft(
        kind: TxKind.transferRequest,
        from: const LocationRef('01'),
        to: const LocationRef('02'),
        lines: [TxLine(id: 'a', item: s.items['BRG-2001']!, quantity: 5)],
      ));
      expect(issues, isEmpty);
    });
  });
}
