import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/app/theme/app_theme.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/core/widgets/quantity.dart';
import 'package:mwm_app/l10n/app_localizations.dart';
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
import 'package:mwm_app/shared/validation/validators.dart';

const _tin = Item(code: 'T', description: 'Tin', group: '', uom: 'Kg', gtin: '', defaultWarehouse: 'MGS');

/// The label of a 2.5 kg tin: AI 3101 (net kg, 1 decimal) = 000025.
ParsedBarcode _label(String raw, {bool withQty = true}) => ParsedBarcode(
      raw: raw,
      normalized: raw,
      format: BarcodeFormat.gs1,
      symbology: 'GS1 DataMatrix',
      elements: [if (withQty) const Gs1Element('3101', '000025')],
    );

/// "T" scans a 2.5 kg tin label; "T0" scans the item without a quantity.
class _Scans implements InventoryRepository {
  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async =>
      ScanResolution(parsed: _label(raw, withQty: raw == 'T'), target: ScanTarget.item, item: _tin);

  @override
  Future<List<Warehouse>> warehouses() async =>
      const [Warehouse(code: 'MGS', name: 'MGS', city: '', country: '', defaultBin: 'MGS-DEF')];

  @override
  Future<double?> warehouseCost(String itemCode, String warehouseCode) async => 12.5;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Posts implements TransactionRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pumpStepper(WidgetTester tester, double value, double step, ValueChanged<double> onChanged) =>
    tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: Center(child: QuantityStepper(value: value, step: step, onChanged: onChanged))),
    ));

void main() {
  group('packQuantity', () {
    test('is the quantity on a 2D label', () {
      final res = ScanResolution(parsed: _label('T'), target: ScanTarget.item, item: _tin);
      expect(res.packQuantity, 2.5);
    });

    test('is null for a label without a quantity', () {
      final res = ScanResolution(parsed: _label('T0', withQty: false), target: ScanTarget.item, item: _tin);
      expect(res.packQuantity, isNull);
    });

    test('is null for a pallet row, whose quantity is the row total', () {
      final res = ScanResolution.palletLine(
        parsed: _label('NVE', withQty: false),
        item: _tin,
        palletLine: const PalletLine(itemCode: 'T', quantity: 40),
      );
      expect(res.quantity, 40);
      expect(res.packQuantity, isNull);
    });
  });

  group('scan rows', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(overrides: [
        inventoryRepositoryProvider.overrideWithValue(_Scans()),
        transactionRepositoryProvider.overrideWithValue(_Posts()),
        barcodeParserProvider.overrideWithValue(const BarcodeParser()),
      ]);
    });
    tearDown(() => container.dispose());

    TxSessionController session() {
      container.listen(txSessionProvider(TxKind.goodsReceipt), (_, _) {});
      return container.read(txSessionProvider(TxKind.goodsReceipt).notifier);
    }

    TxLine line() => container.read(txSessionProvider(TxKind.goodsReceipt)).lines.single;

    test('a row steps by the quantity of its scanned label', () async {
      await session().handleScan('T');
      expect(line().quantity, 2.5);
      expect(line().step, 2.5);
    });

    test('every scan is its own row, and changing one keeps the others', () async {
      final c = session();
      await c.handleScan('T');
      await c.handleScan('T');
      await c.handleScan('T');
      List<double> qty() => [for (final l in container.read(txSessionProvider(TxKind.goodsReceipt)).lines) l.quantity];
      expect(qty(), [2.5, 2.5, 2.5]);

      final middle = container.read(txSessionProvider(TxKind.goodsReceipt)).lines[1].id;
      c.updateQty(middle, 1);
      expect(qty(), [2.5, 1, 2.5]);
      c.updateQty(middle, 5);
      expect(qty(), [2.5, 5, 2.5]);
    });

    test('rows of the same stock are checked together against what the source holds', () {
      const bin = LocationRef('MGS', 'MGS-1');
      TxLine row(String id, double q, {String? batch}) =>
          TxLine(id: id, item: _tin, quantity: q, from: bin, batch: batch);
      final lines = [row('1', 3), row('2', 3), row('3', 3, batch: 'X')];
      const available = {'1': 5.0, '2': 5.0, '3': 5.0};
      final s = TxSessionState(kind: TxKind.goodsIssue, lines: lines, available: available);

      expect(s.roomFor(lines[0]), 2);
      expect(s.roomFor(lines[2]), 5);
      final issues = TxValidator.validate(s.draft, available: available);
      expect(issues.where((i) => i.code == IssueCode.insufficientStock), hasLength(1));
    });

    test('a row scanned without a label quantity steps by 1', () async {
      await session().handleScan('T0');
      expect(line().quantity, 1);
      expect(line().step, 1);
    });
  });

  group('QuantityStepper', () {
    testWidgets('+ adds the step: 2.5 kg tin → 5 kg', (tester) async {
      double? got;
      await _pumpStepper(tester, 2.5, 2.5, (v) => got = v);
      await tester.tap(find.byIcon(Icons.add_rounded));
      expect(got, 5);
    });

    testWidgets('− takes the step away', (tester) async {
      double? got;
      await _pumpStepper(tester, 5, 2.5, (v) => got = v);
      await tester.tap(find.byIcon(Icons.remove_rounded));
      expect(got, 2.5);
    });

    testWidgets('− is off when a step would go below zero', (tester) async {
      double? got;
      await _pumpStepper(tester, 2, 2.5, (v) => got = v);
      await tester.tap(find.byIcon(Icons.remove_rounded));
      expect(got, isNull);
    });

    testWidgets('steps carry no float noise', (tester) async {
      double? got;
      await _pumpStepper(tester, 0.1, 0.2, (v) => got = v);
      await tester.tap(find.byIcon(Icons.add_rounded));
      expect(got, 0.3);
    });
  });
}
