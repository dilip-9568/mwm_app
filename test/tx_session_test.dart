import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/mock_data/demo_barcodes.dart';
import 'package:mwm_app/core/scanner/scan_notice.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/repositories/settings_repository.dart';
import 'package:mwm_app/shared/transaction/tx_session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _container() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('stock transfer: bins lock in order, items validated against source', () async {
    final c = await _container();
    final provider = txSessionProvider(TxKind.stockTransfer);
    final sub = c.listen(provider, (_, _) {});
    addTearDown(sub.close);
    final ctrl = c.read(provider.notifier);
    final demo = c.read(demoBarcodesProvider);

    expect((await ctrl.handleScan(demo.item('BRG-2001').code)).tone, ScanTone.warning);

    await ctrl.handleScan('01-B-02-03');
    await ctrl.handleScan('01-B-03-01');
    var s = c.read(provider);
    expect(s.from?.binCode, '01-B-02-03');
    expect(s.to?.binCode, '01-B-03-01');
    expect(s.fromLocked && s.toLocked, isTrue);

    final out = await ctrl.handleScan(demo.gs1('BRG-2001', batch: 'B2410-017', count: 10).code);
    expect(out.tone, ScanTone.success);
    s = c.read(provider);
    expect(s.lines.single.quantity, 10);
    expect(s.lines.single.batch, 'B2410-017');

    final tooMuch = await ctrl.handleScan(demo.gs1('BRG-2001', batch: 'B2410-017', count: 5000).code);
    expect(tooMuch.tone, ScanTone.error);
    expect(c.read(provider).notice?.code, NoticeCode.insufficientStock);

    expect((await ctrl.handleScan('NOT-A-REAL-CODE')).tone, ScanTone.error);
  });

  test('goods receipt: serial duplicates and pallet scans', () async {
    final c = await _container();
    final provider = txSessionProvider(TxKind.goodsReceipt);
    final sub = c.listen(provider, (_, _) {});
    addTearDown(sub.close);
    final ctrl = c.read(provider.notifier);
    final demo = c.read(demoBarcodesProvider);

    // No bin and no lock until the user picks or scans one.
    expect(c.read(provider).to, isNull);
    expect(c.read(provider).toLocked, isFalse);
    expect((await ctrl.handleScan(demo.item('FAS-1001').code)).tone, ScanTone.warning);
    expect(c.read(provider).lines, isEmpty);

    await ctrl.handleScan(demo.bin('01-RECV').code);
    expect(c.read(provider).to?.binCode, '01-RECV');
    expect(c.read(provider).toLocked, isTrue);

    await ctrl.handleScan(demo.gs1('HYD-3010', serial: 'SN-NEW-1').code);
    final dup = await ctrl.handleScan(demo.gs1('HYD-3010', serial: 'SN-NEW-1').code);
    expect(dup.tone, ScanTone.error);

    await ctrl.handleScan(demo.pallet(1).code);
    final again = await ctrl.handleScan(demo.pallet(1).code);
    expect(again.tone, ScanTone.warning);
    expect(c.read(provider).lines.length, 4);
    expect(ctrl.validate(), isEmpty);
  });

  test('info mode does not add lines', () async {
    final c = await _container();
    final provider = txSessionProvider(TxKind.goodsReceipt);
    final sub = c.listen(provider, (_, _) {});
    addTearDown(sub.close);
    final ctrl = c.read(provider.notifier)..setInfoMode(true);
    final out = await ctrl.handleScan(c.read(demoBarcodesProvider).item('FAS-1001').code);
    expect(out.info?.item?.code, 'FAS-1001');
    expect(c.read(provider).lines, isEmpty);
  });
}
