import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/core/scanner/scan_notice.dart';
import 'package:mwm_app/shared/models/item.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/scan_resolution.dart';
import 'package:mwm_app/shared/models/stock.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/repositories/document_repositories.dart';
import 'package:mwm_app/shared/repositories/inventory_repository.dart';
import 'package:mwm_app/shared/repositories/providers.dart';
import 'package:mwm_app/shared/state/settings_controller.dart';
import 'package:mwm_app/shared/transaction/tx_session_controller.dart';

/// Item with default warehouse MGS (default bin MGS-DEF).
const _withDefault = Item(code: 'D', description: 'Default', group: '', uom: 'Kg', gtin: '', defaultWarehouse: 'MGS');

/// Item without a default warehouse.
const _noDefault = Item(code: 'N', description: 'None', group: '', uom: 'Kg', gtin: '');

/// Batch-managed item without a default warehouse.
const _batchItem =
    Item(code: 'B', description: 'Batch', group: '', uom: 'Kg', gtin: '', management: ItemManagement.batch);

/// Codes starting with "MGS" are bins of warehouse MGS; "RMS" is a
/// warehouse; D and N are items.
class _Scans implements InventoryRepository {
  final availableAt = <LocationRef>[];

  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async {
    final parsed = ParsedBarcode(raw: raw, normalized: raw, format: BarcodeFormat.plain, symbology: '');
    if (raw.startsWith('MGS')) {
      return ScanResolution(
        parsed: parsed,
        target: ScanTarget.bin,
        bin: BinLocation(code: raw, warehouseCode: 'MGS', zone: ''),
      );
    }
    if (raw == 'RMS') {
      return ScanResolution(
        parsed: parsed,
        target: ScanTarget.warehouse,
        warehouse: const Warehouse(code: 'RMS', name: 'RMS', city: '', country: ''),
      );
    }
    // "D/X1": item D from a label carrying batch X1 (GS1 AI 10).
    final [code, ...batch] = raw.split('/');
    return ScanResolution(
      parsed: ParsedBarcode(
        raw: raw,
        normalized: raw,
        format: BarcodeFormat.plain,
        symbology: '',
        elements: [for (final b in batch) Gs1Element('10', b)],
      ),
      target: ScanTarget.item,
      item: {'D': _withDefault, 'N': _noDefault, 'B': _batchItem}[code],
    );
  }

  @override
  Future<List<Warehouse>> warehouses() async =>
      const [Warehouse(code: 'MGS', name: 'MGS', city: '', country: '', defaultBin: 'MGS-DEF')];

  @override
  Future<double> available(String itemCode, LocationRef at, {String? batch, String? serial}) async {
    availableAt.add(at);
    return 100;
  }

  /// No stock rows: a batch cannot be suggested.
  @override
  Future<List<StockRecord>> stockInLocation(String warehouseCode, [String? binCode]) async => const [];

  /// "item|warehouse" pairs whose item cost (OITW.AvgPrice) is zero.
  final noCost = <String>{};

  /// False: the company keeps no perpetual inventory (no cost check).
  bool perpetual = true;

  @override
  Future<double?> warehouseCost(String itemCode, String warehouseCode) async =>
      !perpetual ? null : (noCost.contains('$itemCode|$warehouseCode') ? 0 : 12.5);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Posts implements TransactionRepository {
  @override
  Future<PostingResult> post(TxDraft draft, {required String user}) async => PostingResult(
        object: draft.kind.sapObject,
        docNum: 1,
        postedAt: DateTime(2026),
        lineCount: draft.lines.length,
        quantity: draft.lines.fold(0, (s, l) => s + l.quantity),
      );
}

void main() {
  late ProviderContainer container;
  late _Scans repo;

  setUp(() {
    repo = _Scans();
    container = ProviderContainer(overrides: [
      inventoryRepositoryProvider.overrideWithValue(repo),
      transactionRepositoryProvider.overrideWithValue(_Posts()),
      barcodeParserProvider.overrideWithValue(const BarcodeParser()),
    ]);
  });
  tearDown(() => container.dispose());

  TxSessionController session(TxKind kind) {
    container.listen(txSessionProvider(kind), (_, _) {});
    return container.read(txSessionProvider(kind).notifier);
  }

  TxSessionState state(TxKind kind) => container.read(txSessionProvider(kind));

  test('with no bin locked an item goes to its default bin', () async {
    final c = session(TxKind.goodsReceipt);

    expect(await c.handleScan('D'), ScanTone.success);
    expect(state(TxKind.goodsReceipt).lines.single.to, const LocationRef('MGS', 'MGS-DEF'));
  });

  test('a locked bin wins over the default bin', () async {
    final c = session(TxKind.goodsReceipt);
    await c.handleScan('MGS0101');
    await c.handleScan('D');

    expect(state(TxKind.goodsReceipt).lines.single.to, const LocationRef('MGS', 'MGS0101'));
  });

  test('an unlocked header bin is not used for new rows', () async {
    final c = session(TxKind.goodsReceipt);
    await c.handleScan('MGS0101');
    await c.handleScan('MGS0101');
    await c.handleScan('D');

    expect(state(TxKind.goodsReceipt).lines.single.to, const LocationRef('MGS', 'MGS-DEF'));
  });

  test('without a default bin the row waits for its bin before the next item', () async {
    final c = session(TxKind.goodsReceipt);

    // No warning at the scan: the plain "item added" stands.
    expect(await c.handleScan('N'), ScanTone.success);
    expect(state(TxKind.goodsReceipt).notice?.code, NoticeCode.itemAdded);
    expect(state(TxKind.goodsReceipt).lines.single.to, isNull);

    expect(await c.handleScan('D'), ScanTone.error);
    expect(state(TxKind.goodsReceipt).lines, hasLength(1));

    await c.handleScan('MGS0102');
    final s = state(TxKind.goodsReceipt);
    expect(s.lines.single.to, const LocationRef('MGS', 'MGS0102'));
    expect(s.locked, isFalse);

    expect(await c.handleScan('D'), ScanTone.success);
    expect(state(TxKind.goodsReceipt).lines, hasLength(2));
  });

  test('goods receipt: an item without cost in the warehouse is refused at the scan', () async {
    repo.noCost.add('D|MGS');
    final c = session(TxKind.goodsReceipt);
    await c.handleScan('MGS0101');

    expect(await c.handleScan('D'), ScanTone.error);
    final s = state(TxKind.goodsReceipt);
    expect(s.notice!.code, NoticeCode.noItemCost);
    expect(s.notice!.arg('item'), 'D');
    expect(s.notice!.arg('warehouse'), 'MGS');
    expect(s.lines, isEmpty);

    // An item with a cost still goes in.
    expect(await c.handleScan('N'), ScanTone.success);
    expect(state(TxKind.goodsReceipt).lines.single.item.code, 'N');

    // Once a price is entered in SAP, the next scan takes it.
    repo.noCost.clear();
    expect(await c.handleScan('D'), ScanTone.success);
    expect(state(TxKind.goodsReceipt).lines, hasLength(2));
  });

  test('goods receipt: the default bin warehouse is checked too', () async {
    repo.noCost.add('D|MGS');
    final c = session(TxKind.goodsReceipt);

    expect(await c.handleScan('D'), ScanTone.error);
    expect(state(TxKind.goodsReceipt).notice!.code, NoticeCode.noItemCost);
    expect(state(TxKind.goodsReceipt).lines, isEmpty);
  });

  test('goods receipt: a row waiting for its bin is checked when the bin is scanned', () async {
    repo.noCost.add('N|MGS');
    final c = session(TxKind.goodsReceipt);

    expect(await c.handleScan('N'), ScanTone.success); // no default bin: row ⚠
    expect(await c.handleScan('MGS0102'), ScanTone.error);
    final s = state(TxKind.goodsReceipt);
    expect(s.notice!.code, NoticeCode.noItemCost);
    expect(s.lines.single.to, isNull);
  });

  test('goods issue: an item without cost in the warehouse is refused at the scan', () async {
    repo.noCost.add('D|MGS');
    final c = session(TxKind.goodsIssue);
    await c.handleScan('MGS0101');

    expect(await c.handleScan('D'), ScanTone.error);
    expect(state(TxKind.goodsIssue).notice!.code, NoticeCode.noItemCost);
    expect(state(TxKind.goodsIssue).lines, isEmpty);
    expect(repo.availableAt, isEmpty); // refused before the stock check
  });

  test('without perpetual inventory no cost is needed', () async {
    repo
      ..perpetual = false
      ..noCost.add('D|MGS');
    final c = session(TxKind.goodsReceipt);

    expect(await c.handleScan('D'), ScanTone.success);
  });

  test('a label batch is not kept for an item that is not batch-managed', () async {
    final c = session(TxKind.goodsReceipt);

    expect(await c.handleScan('D/X1'), ScanTone.success);
    expect(state(TxKind.goodsReceipt).lines.single.batch, isNull);

    // A batch-managed item keeps it.
    await c.handleScan('MGS0101');
    expect(await c.handleScan('B/X1'), ScanTone.success);
    expect(state(TxKind.goodsReceipt).lines.firstWhere((l) => l.item.code == 'B').batch, 'X1');
  });

  test('stock transfer has no cost check', () async {
    repo.noCost.add('D|MGS');
    final c = session(TxKind.stockTransfer);
    await c.handleScan('MGS0100');

    expect(await c.handleScan('D'), ScanTone.success);
  });

  test('after save the locked bin is released and cleared', () async {
    final c = session(TxKind.goodsReceipt);
    await c.handleScan('MGS0101');
    await c.handleScan('D');
    expect(state(TxKind.goodsReceipt).locked, isTrue);

    await c.post();
    final s = state(TxKind.goodsReceipt);
    expect(s.lines, isEmpty);
    expect(s.to, isNull);
    expect(s.locked, isFalse);

    // The next item goes to its default bin again, not the old one.
    await c.handleScan('D');
    expect(state(TxKind.goodsReceipt).lines.single.to, const LocationRef('MGS', 'MGS-DEF'));
  });

  test('goods issue: after save the locked bin is released and cleared', () async {
    final c = session(TxKind.goodsIssue);
    await c.handleScan('MGS0101');
    await c.handleScan('D');
    expect(state(TxKind.goodsIssue).lines.single.from, const LocationRef('MGS', 'MGS0101'));
    expect(state(TxKind.goodsIssue).locked, isTrue);

    await c.post();
    final s = state(TxKind.goodsIssue);
    expect(s.lines, isEmpty);
    expect(s.from, isNull);
    expect(s.locked, isFalse);

    await c.handleScan('D');
    expect(state(TxKind.goodsIssue).lines.single.from, const LocationRef('MGS', 'MGS-DEF'));
  });

  test('stock transfer: after save both bins are cleared', () async {
    final c = session(TxKind.stockTransfer);
    await c.handleScan('MGS0100');
    c.setTo(const LocationRef('MGS', 'MGS0200'));
    await c.handleScan('D');

    await c.post();
    final s = state(TxKind.stockTransfer);
    expect(s.from, isNull);
    expect(s.to, isNull);
    expect(s.locked, isFalse);
    expect(await c.handleScan('D'), ScanTone.error); // a source bin is needed again
  });

  test('goods receipt: save with a batch missing stays on the scan screen', () async {
    final c = session(TxKind.goodsReceipt);
    await c.handleScan('MGS0101');
    await c.handleScan('B'); // plain code: no batch
    await c.handleScan('D');

    expect(c.checkBeforeReview(), isFalse);
    final s = state(TxKind.goodsReceipt);
    expect(s.notice!.code, NoticeCode.saveBatchMissing);
    expect(s.notice!.arg('items'), 'B');
    expect(s.selected!.item.code, 'B');

    await c.updateLine(s.selected!.copyWith(batch: 'X1'));
    expect(c.checkBeforeReview(), isTrue);
  });

  test('goods issue: save with a batch missing stays on the scan screen', () async {
    final c = session(TxKind.goodsIssue);
    await c.handleScan('B'); // no default bin: row waits for its bin
    await c.handleScan('MGS0101'); // no stock to suggest a batch from

    expect(state(TxKind.goodsIssue).lines.single.batch, isNull);
    expect(c.checkBeforeReview(), isFalse);
    expect(state(TxKind.goodsIssue).notice!.code, NoticeCode.saveBatchMissing);
  });

  test('a missing bin is reported before a missing batch', () async {
    final c = session(TxKind.goodsReceipt);
    await c.handleScan('B'); // no default bin and no batch

    expect(c.checkBeforeReview(), isFalse);
    expect(state(TxKind.goodsReceipt).notice!.code, NoticeCode.saveTargetBinMissing);
  });

  test('stock transfer: an item scanned before the bin is refused with an alert', () async {
    final c = session(TxKind.stockTransfer);

    expect(await c.handleScan('D'), ScanTone.error);
    final s = state(TxKind.stockTransfer);
    expect(s.notice!.code, NoticeCode.scanBinFirst);
    expect(s.notice!.arg('item'), 'D');
    // Not taken from the default bin: nothing is added.
    expect(s.lines, isEmpty);
    expect(repo.availableAt, isEmpty);

    await c.handleScan('MGS0100');
    expect(await c.handleScan('D'), ScanTone.success);
    expect(state(TxKind.stockTransfer).lines.single.from, const LocationRef('MGS', 'MGS0100'));
  });

  test('stock transfer: after a finished move the next item needs a bin again', () async {
    final c = session(TxKind.stockTransfer);
    await c.handleScan('MGS0100');
    await c.handleScan('D');
    await c.handleScan('MGS0200');
    expect(state(TxKind.stockTransfer).locked, isFalse);

    expect(await c.handleScan('D'), ScanTone.error);
    expect(state(TxKind.stockTransfer).notice!.code, NoticeCode.scanBinFirst);
    expect(state(TxKind.stockTransfer).lines, hasLength(1));
  });

  test('stock transfer: with both bins locked items keep going', () async {
    final c = session(TxKind.stockTransfer);
    await c.handleScan('MGS0100');
    c.setTo(const LocationRef('MGS', 'MGS0200'));

    expect(await c.handleScan('D'), ScanTone.success);
    expect(await c.handleScan('N'), ScanTone.success);
    expect(state(TxKind.stockTransfer).lines, hasLength(2));
  });

  test('stock transfer: source bin, items, then the destination fills every row', () async {
    final c = session(TxKind.stockTransfer);
    await c.handleScan('MGS0100');

    // No destination warning per item: it waits for Save.
    expect(await c.handleScan('D'), ScanTone.success);
    expect(state(TxKind.stockTransfer).notice!.code, NoticeCode.itemAdded);
    // The next item is not blocked by the row still waiting for its target.
    await c.handleScan('N');
    expect(state(TxKind.stockTransfer).lines, hasLength(2));

    expect(await c.handleScan('MGS0200'), ScanTone.success);
    final s = state(TxKind.stockTransfer);
    expect(s.notice!.code, NoticeCode.rowsTargetSet);
    for (final l in s.lines) {
      expect(l.from, const LocationRef('MGS', 'MGS0100'));
      expect(l.to, const LocationRef('MGS', 'MGS0200'));
    }
    // As on the legacy terminal, the move is done: both locks are released
    // and ⊖/⊕ are cleared from the header (SetLockOn(true, "", "")).
    expect(s.locked, isFalse);
    expect(s.from, isNull);
    expect(s.to, isNull);
  });

  test('stock transfer: saving without the destination bin alerts on the scan screen', () async {
    final c = session(TxKind.stockTransfer);
    await c.handleScan('MGS0100');
    await c.handleScan('D');
    await c.handleScan('N');

    expect(c.checkBeforeReview(), isFalse);
    var s = state(TxKind.stockTransfer);
    expect(s.notice!.tone, ScanTone.error);
    expect(s.notice!.code, NoticeCode.saveTargetBinMissing);
    expect(s.notice!.arg('count'), '2');
    expect(s.notice!.arg('items'), 'D');
    // The oldest waiting row is selected, ready for the bin scan.
    expect(s.selected!.item.code, 'D');

    await c.handleScan('MGS0200');
    s = state(TxKind.stockTransfer);
    expect(s.lines.every((l) => l.to == const LocationRef('MGS', 'MGS0200')), isTrue);
    expect(c.checkBeforeReview(), isTrue);
  });

  test('transfer request: items without a warning, then the destination fills every row', () async {
    const kind = TxKind.transferRequest;
    final c = session(kind);
    // The request starts with the user's default warehouse as source, unlocked.
    expect(state(kind).from, const LocationRef('01'));
    expect(state(kind).locked, isFalse);

    // No destination warning per item: it waits for Save.
    expect(await c.handleScan('D'), ScanTone.success);
    expect(state(kind).notice!.code, NoticeCode.itemAdded);
    expect(await c.handleScan('N'), ScanTone.success);

    expect(c.checkBeforeReview(), isFalse);
    var s = state(kind);
    expect(s.notice!.code, NoticeCode.saveTargetWhsMissing);
    expect(s.notice!.arg('count'), '2');

    expect(await c.handleScan('RMS'), ScanTone.success);
    s = state(kind);
    expect(s.notice!.code, NoticeCode.rowsTargetSet);
    for (final l in s.lines) {
      expect(l.from, const LocationRef('01'));
      expect(l.to, const LocationRef('RMS'));
    }
    // One request, one warehouse pair: the destination stays for later items.
    await c.handleScan('D');
    expect(state(kind).lines.first.to, const LocationRef('RMS'));
    expect(c.checkBeforeReview(), isTrue);
  });

  test('transfer request: a warehouse scanned before any row is the source', () async {
    const kind = TxKind.transferRequest;
    final c = session(kind);

    expect(await c.handleScan('RMS'), ScanTone.success);
    expect(state(kind).from, const LocationRef('RMS'));
    expect(state(kind).to, isNull);
  });

  test('transfer request: with the source unlocked, items still wait for the destination', () async {
    const kind = TxKind.transferRequest;
    final c = session(kind);
    expect(state(kind).fromLocked, isFalse);

    expect(await c.handleScan('D'), ScanTone.success);
    expect(state(kind).notice!.code, NoticeCode.itemAdded);
    expect(await c.handleScan('N'), ScanTone.success);

    // The next warehouse is the rows' destination, not a new source.
    expect(await c.handleScan('RMS'), ScanTone.success);
    final s = state(kind);
    expect(s.notice!.code, NoticeCode.rowsTargetSet);
    expect(s.from, const LocationRef('01'));
    for (final l in s.lines) {
      expect(l.to, const LocationRef('RMS'));
    }
  });

  test('goods issue checks stock in the default bin', () async {
    final c = session(TxKind.goodsIssue);

    expect(await c.handleScan('D'), ScanTone.success);
    expect(state(TxKind.goodsIssue).lines.single.from, const LocationRef('MGS', 'MGS-DEF'));
    expect(repo.availableAt, everyElement(const LocationRef('MGS', 'MGS-DEF')));
  });
}
