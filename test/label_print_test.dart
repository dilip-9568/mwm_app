import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/mock_data/demo_barcodes.dart';
import 'package:mwm_app/core/printing/item_label.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/core/scanner/scan_notice.dart';
import 'package:mwm_app/features/label_print/application/label_print_controller.dart';
import 'package:mwm_app/shared/repositories/providers.dart';
import 'package:mwm_app/shared/repositories/settings_repository.dart';
import 'package:mwm_app/shared/state/settings_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _container() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
  addTearDown(c.dispose);
  return c;
}

void main() {
  const parser = BarcodeParser();

  group('ItemLabel', () {
    test('SAP add-on example encodes like the Hubergroup label and scans back', () {
      final label = ItemLabel(
        itemCode: '49UEL5010-0132',
        batch: 'TEST',
        quantity: 1,
        byWeight: true,
        expiry: DateTime(2028, 12, 31),
        batchRequired: true,
      );
      expect(label.isValid, isTrue);
      expect(label.humanReadable, '(240)49UEL5010-0132(10)TEST(3103)001000(15)281231');
      expect(label.scanData, startsWith('24049UEL5010-')); // as printed under the code

      final r = parser.parse(label.scanData);
      expect(r.format, BarcodeFormat.gs1);
      expect(r.itemCode, '49UEL5010-0132');
      expect(r.batch, 'TEST');
      expect(r.quantity, closeTo(1, 1e-9));
      expect(r.expiry, DateTime(2028, 12, 31));
    });

    test('count items use AI 30 last, after the fixed-length expiry', () {
      final label = ItemLabel(itemCode: 'FAS-1001', quantity: 12, byWeight: false, expiry: DateTime(2027, 3, 1));
      expect(label.humanReadable, '(240)FAS-1001(15)270301(30)12');
      final r = parser.parse(label.scanData);
      expect(r.itemCode, 'FAS-1001');
      expect(r.quantity, 12);
      expect(r.expiry, DateTime(2027, 3, 1));
      expect(r.batch, isNull);
    });

    test('large weights drop decimals to fit six digits', () {
      const label = ItemLabel(itemCode: 'X', quantity: 1250.5, byWeight: true);
      expect(label.humanReadable, '(240)X(3102)125050');
      expect(parser.parse(label.scanData).quantity, closeTo(1250.5, 1e-9));
      expect(const ItemLabel(itemCode: 'X', quantity: 1e7, byWeight: true).issues, [LabelIssue.qtyTooLarge]);
    });

    test('issues block printing', () {
      expect(const ItemLabel(itemCode: 'B', quantity: 1, byWeight: false, batchRequired: true).issues,
          [LabelIssue.batchRequired]);
      expect(const ItemLabel(itemCode: 'B', quantity: 1.5, byWeight: false).issues, [LabelIssue.qtyNotWhole]);
      expect(const ItemLabel(itemCode: 'B', quantity: 0, byWeight: true).issues, [LabelIssue.qtyNotPositive]);
      expect(ItemLabel(itemCode: 'B', batch: 'x' * 21, quantity: 1, byWeight: true).issues, [LabelIssue.batchTooLong]);
    });

    test('GS1 DataMatrix starts with FNC1 and renders modules', () {
      const label = ItemLabel(itemCode: '49UEL5010-0132', batch: 'TEST', quantity: 1, byWeight: true);
      expect(label.dataMatrixCodewords.first, 232);
      final bars = label.dataMatrix(100).toList();
      expect(bars, isNotEmpty);
      for (final b in bars) {
        expect(b.right, lessThanOrEqualTo(100.001));
        expect(b.bottom, lessThanOrEqualTo(100.001));
      }
    });
  });

  test('YYMMDD entry is strict', () {
    expect(LabelPrintState.parseYymmdd('281231'), DateTime(2028, 12, 31));
    expect(LabelPrintState.parseYymmdd('280200'), DateTime(2028, 2, 29));
    expect(LabelPrintState.parseYymmdd('280231'), isNull);
    expect(LabelPrintState.parseYymmdd('281300'), isNull);
    expect(LabelPrintState.parseYymmdd('2812'), isNull);
  });

  test('batch master lists stocked batches, earliest expiry first', () async {
    final c = await _container();
    final batches = await c.read(inventoryRepositoryProvider).batches('49UEL5010-0132');
    expect(batches.map((b) => b.batch), ['281024-01', '030225-02']);
    expect(batches.first.onHand, 12.5);
    expect(batches.every((b) => b.expiry != null), isTrue);
  });

  test('scan fills the form, expiry comes from the batch master, then prints', () async {
    final c = await _container();
    final sub = c.listen(labelPrintProvider, (_, _) {});
    addTearDown(sub.close);
    final ctrl = c.read(labelPrintProvider.notifier);
    final demo = c.read(demoBarcodesProvider);
    await c.read(labelPrintersProvider.future);

    // A bin is not a label.
    expect(await ctrl.lookup('MGS9104'), ScanTone.warning);
    expect(c.read(labelPrintProvider).notice?.code, NoticeCode.scanItemLabel);

    // Label without expiry: batch master supplies it.
    expect(await ctrl.lookup(demo.gs1Ident('49UEL5010-0132', batch: '281024-01', qty: 2.5).code), ScanTone.success);
    var s = c.read(labelPrintProvider);
    expect(s.item?.code, '49UEL5010-0132');
    expect(s.batch, '281024-01');
    expect(s.quantity, 2.5);
    final master = await c.read(inventoryRepositoryProvider).batches('49UEL5010-0132');
    expect(s.expiry, master.first.expiry);
    expect(s.canPrint, isTrue);

    // Typed garbage expiry blocks printing.
    ctrl.setExpiryText('289999');
    expect(c.read(labelPrintProvider).expiryInvalid, isTrue);
    expect(await ctrl.print(), isA<PrintBlocked>());
    ctrl.setExpiryText('281231');
    ctrl.setCopies(3);

    // Without a session the first online printer is used.
    expect(c.read(selectedLabelPrinterProvider)?.id, 'PRN-01-GI');
    final outcome = await ctrl.print();
    expect(outcome, isA<PrintDone>());
    final job = (outcome as PrintDone).job;
    expect(job.copies, 3);
    expect(job.printer.id, 'PRN-01-GI');
    s = c.read(labelPrintProvider);
    expect(s.lastJob?.jobId, job.jobId);
    expect(s.printing, isFalse);

    // Choosing another printer is remembered on the device.
    final settings = c.read(settingsProvider.notifier);
    await settings.update(c.read(settingsProvider).copyWith(labelPrinterId: 'PRN-01-MX'));
    expect(c.read(selectedLabelPrinterProvider)?.id, 'PRN-01-MX');
    // An offline printer is never selected.
    await settings.update(c.read(settingsProvider).copyWith(labelPrinterId: 'PRN-03-QA'));
    expect(c.read(selectedLabelPrinterProvider)?.id, 'PRN-01-GI');
  });

  test('picking a batch-managed item requires a batch', () async {
    final c = await _container();
    final sub = c.listen(labelPrintProvider, (_, _) {});
    addTearDown(sub.close);
    final ctrl = c.read(labelPrintProvider.notifier);
    final item = c.read(mockStoreProvider).items['LUB-8001']!;
    ctrl.selectItem(item);
    expect(c.read(labelPrintProvider).issues, [LabelIssue.batchRequired]);
    final batches = await c.read(inventoryRepositoryProvider).batches('LUB-8001');
    ctrl.selectBatch(batches.first);
    final s = c.read(labelPrintProvider);
    expect(s.batch, batches.first.batch);
    expect(s.expiry, batches.first.expiry);
    expect(s.canPrint, isTrue);
  });
}
