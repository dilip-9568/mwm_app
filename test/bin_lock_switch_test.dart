import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/scan_resolution.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/repositories/inventory_repository.dart';
import 'package:mwm_app/shared/repositories/providers.dart';
import 'package:mwm_app/shared/state/settings_controller.dart';
import 'package:mwm_app/shared/transaction/tx_session_controller.dart';

/// Resolves every scan as a bin of warehouse MGS with that code.
class _Bins implements InventoryRepository {
  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async => ScanResolution(
        parsed: ParsedBarcode(raw: raw, normalized: raw, format: BarcodeFormat.plain, symbology: ''),
        target: ScanTarget.bin,
        bin: BinLocation(code: raw, warehouseCode: 'MGS', zone: 'A'),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(overrides: [
      inventoryRepositoryProvider.overrideWithValue(_Bins()),
      barcodeParserProvider.overrideWithValue(const BarcodeParser()),
    ]);
  });
  tearDown(() => container.dispose());

  TxSessionController session(TxKind kind) {
    container.listen(txSessionProvider(kind), (_, _) {});
    return container.read(txSessionProvider(kind).notifier);
  }

  TxSessionState state(TxKind kind) => container.read(txSessionProvider(kind));

  test('a different bin replaces the locked source bin', () async {
    final c = session(TxKind.goodsIssue);
    await c.handleScan('A');
    await c.handleScan('B');

    expect(state(TxKind.goodsIssue).from, const LocationRef('MGS', 'B'));
    expect(state(TxKind.goodsIssue).fromLocked, isTrue);
  });

  test('a different bin replaces the locked target bin', () async {
    final c = session(TxKind.goodsReceipt);
    await c.handleScan('A');
    await c.handleScan('B');

    expect(state(TxKind.goodsReceipt).to, const LocationRef('MGS', 'B'));
    expect(state(TxKind.goodsReceipt).toLocked, isTrue);
  });

  test('with both sides locked a new bin replaces the target and keeps the source', () async {
    final c = session(TxKind.stockTransfer);
    await c.handleScan('A');
    await c.handleScan('B');
    await c.handleScan('C');

    final s = state(TxKind.stockTransfer);
    expect(s.from, const LocationRef('MGS', 'A'));
    expect(s.to, const LocationRef('MGS', 'C'));
    expect(s.fromLocked && s.toLocked, isTrue);
  });

  test('scanning the locked bin again still releases it', () async {
    final c = session(TxKind.goodsIssue);
    await c.handleScan('A');
    await c.handleScan('A');

    expect(state(TxKind.goodsIssue).from, const LocationRef('MGS', 'A'));
    expect(state(TxKind.goodsIssue).fromLocked, isFalse);
  });
}
