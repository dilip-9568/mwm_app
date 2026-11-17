import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/mock_data/demo_barcodes.dart';
import 'package:mwm_app/core/scanner/scan_notice.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/repositories/settings_repository.dart';
import 'package:mwm_app/shared/transaction/tx_session_controller.dart';
import 'package:mwm_app/shared/validation/validators.dart';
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

    // Item before any bin: the row is added with an orange ⚠ and selected.
    expect(await ctrl.handleScan(demo.item('BRG-2001').code), ScanTone.warning);
    var s = c.read(provider);
    expect(s.notice?.code, NoticeCode.rowLocationMissing);
    expect(s.selected?.missingLocation(TxKind.stockTransfer), isTrue);

    // The next bins go to that row (⊖ first, then ⊕), not to the header.
    await ctrl.handleScan('01-B-02-03');
    expect(c.read(provider).lines.single.from?.binCode, '01-B-02-03');
    expect(c.read(provider).lines.single.batch, isNotNull, reason: 'batch suggested from the source bin');
    await ctrl.handleScan('01-B-03-01');
    s = c.read(provider);
    expect(s.lines.single.to?.binCode, '01-B-03-01');
    expect(s.selectedId, isNull, reason: 'complete row is released');
    expect(s.from, isNull);
    ctrl.clear();

    // With no row selected, bins lock the header.
    await ctrl.handleScan('01-B-02-03');
    await ctrl.handleScan('01-B-03-01');
    s = c.read(provider);
    expect(s.from?.binCode, '01-B-02-03');
    expect(s.to?.binCode, '01-B-03-01');
    expect(s.fromLocked && s.toLocked, isTrue);

    final out = await ctrl.handleScan(demo.gs1('BRG-2001', batch: 'B2410-017', count: 10).code);
    expect(out, ScanTone.success);
    s = c.read(provider);
    expect(s.lines.single.quantity, 10);
    expect(s.lines.single.batch, 'B2410-017');

    final tooMuch = await ctrl.handleScan(demo.gs1('BRG-2001', batch: 'B2410-017', count: 5000).code);
    expect(tooMuch, ScanTone.error);
    expect(c.read(provider).notice?.code, NoticeCode.insufficientStock);

    expect(await ctrl.handleScan('NOT-A-REAL-CODE'), ScanTone.error);
  });

  test('goods receipt: a real label not in the demo data is booked as scanned', () async {
    final c = await _container();
    final provider = txSessionProvider(TxKind.goodsReceipt);
    final sub = c.listen(provider, (_, _) {});
    addTearDown(sub.close);
    final ctrl = c.read(provider.notifier);
    const gs = '\u001D';

    await ctrl.handleScan('01-RECV');
    // "2D Barcode Details.xlsx", Sheet3.
    final tone = await ctrl.handleScan('${gs}24046MGA8250${gs}910101${gs}1036220085${gs}31030011131123072715240123');
    expect(tone, isNot(ScanTone.error));
    final line = c.read(provider).lines.single;
    expect(line.item.code, '46MGA8250-0101');
    expect(line.item.uom, 'kg');
    expect(line.batch, '36220085');
    expect(line.quantity, closeTo(1.113, 0.00001));
    expect(line.to?.binCode, '01-RECV');
  });

  test('goods receipt: serial duplicates and pallet scans', () async {
    final c = await _container();
    final provider = txSessionProvider(TxKind.goodsReceipt);
    final sub = c.listen(provider, (_, _) {});
    addTearDown(sub.close);
    final ctrl = c.read(provider.notifier);
    final demo = c.read(demoBarcodesProvider);
    TxSessionState s;

    // No bin and no lock until the user picks or scans one.
    expect(c.read(provider).to, isNull);
    expect(c.read(provider).toLocked, isFalse);
    expect(await ctrl.handleScan(demo.item('FAS-1001').code), ScanTone.warning);
    expect(c.read(provider).lines.single.to, isNull);
    expect(ctrl.validate().map((i) => i.code), contains(IssueCode.missingTarget));

    // First bin scan fills the selected row; the second one locks the header.
    await ctrl.handleScan(demo.bin('01-A-03-02').code);
    expect(c.read(provider).lines.single.to?.binCode, '01-A-03-02');
    expect(c.read(provider).to, isNull);
    await ctrl.handleScan(demo.bin('01-RECV').code);
    expect(c.read(provider).to?.binCode, '01-RECV');
    expect(c.read(provider).toLocked, isTrue);

    await ctrl.handleScan(demo.gs1('HYD-3010', serial: 'SN-NEW-1').code);
    final dup = await ctrl.handleScan(demo.gs1('HYD-3010', serial: 'SN-NEW-1').code);
    expect(dup, ScanTone.error);

    await ctrl.handleScan(demo.pallet(1).code);
    final again = await ctrl.handleScan(demo.pallet(1).code);
    expect(again, ScanTone.warning);
    s = c.read(provider);
    expect(s.lines.length, 5);
    // Rows keep the bin they were scanned with.
    expect(s.lines.where((l) => l.to?.binCode == '01-A-03-02').map((l) => l.item.code), ['FAS-1001']);
    expect(s.lines.where((l) => l.to?.binCode == '01-RECV').length, 4);
    expect(ctrl.validate(), isEmpty);
  });

  test('legacy label: AI 240 + AI 91 container resolves the item code', () async {
    final c = await _container();
    final provider = txSessionProvider(TxKind.goodsReceipt);
    final sub = c.listen(provider, (_, _) {});
    addTearDown(sub.close);
    final ctrl = c.read(provider.notifier);
    final demo = c.read(demoBarcodesProvider);

    await ctrl.handleScan(demo.bin('01-RECV').code);
    await ctrl.handleScan(demo.gs1Ident('41UGB5000M-0132', container: 'L', batch: '150923-01', qty: 2.5).code);
    final line = c.read(provider).lines.single;
    expect(line.item.code, '41UGB5000M-0132-L');
    expect(line.item.description, 'NEWV PACK EB MGA YELLOW (2.5)');
    expect(line.batch, '150923-01');
    expect(line.quantity, 2.5);
    expect(line.to?.binCode, '01-RECV');

    // PKG- is on the no-container list: (240)PKG-6002(91)R → PKG-6002.
    await ctrl.handleScan(demo.gs1Ident('PKG-6002', container: 'R', batch: 'F2409-03', qty: 2).code);
    expect(c.read(provider).lines.first.item.code, 'PKG-6002');
  });

  test('header lock: rescanning a locked bin releases it, toggle locks both', () async {
    final c = await _container();
    final provider = txSessionProvider(TxKind.stockTransfer);
    final sub = c.listen(provider, (_, _) {});
    addTearDown(sub.close);
    final ctrl = c.read(provider.notifier);

    await ctrl.handleScan('01-B-02-03');
    expect(c.read(provider).locked, isTrue);

    // Same bin again unlocks the source instead of moving on to the target.
    expect(await ctrl.handleScan('01-B-02-03'), ScanTone.info);
    var s = c.read(provider);
    expect(s.notice?.code, NoticeCode.locationUnlocked);
    expect(s.fromLocked, isFalse);
    expect(s.to, isNull);

    await ctrl.handleScan('01-B-03-01');
    expect(c.read(provider).from?.binCode, '01-B-03-01');
    await ctrl.handleScan('01-B-02-03');
    s = c.read(provider);
    expect(s.fromLocked && s.toLocked, isTrue);

    ctrl.toggleLock();
    s = c.read(provider);
    expect(s.locked || s.fromLocked || s.toLocked, isFalse);
    ctrl.toggleLock();
    expect(c.read(provider).fromLocked && c.read(provider).toLocked, isTrue);
  });

  test('warehouse scan stands for its default bin; no default bin is an error', () async {
    final c = await _container();

    // Goods receipt (bin level): "01" means its default bin 01-RECV.
    final gr = txSessionProvider(TxKind.goodsReceipt);
    final grSub = c.listen(gr, (_, _) {});
    addTearDown(grSub.close);
    expect(await c.read(gr.notifier).handleScan('01'), ScanTone.success);
    expect(c.read(gr).to, const LocationRef('01', '01-RECV'));

    // Warehouse 03 uses bins but has no default bin: legacy error, the
    // location stays as it was.
    expect(await c.read(gr.notifier).handleScan('03'), ScanTone.error);
    expect(c.read(gr).notice?.code, NoticeCode.noDefaultBin);
    expect(c.read(gr).to, const LocationRef('01', '01-RECV'));

    // Transfer requests are planned per warehouse, so "03" stays a warehouse.
    final tr = txSessionProvider(TxKind.transferRequest);
    final trSub = c.listen(tr, (_, _) {});
    addTearDown(trSub.close);
    expect(await c.read(tr.notifier).handleScan('03'), ScanTone.success);
    // (The source starts as the user's warehouse 01, so 03 is the target.)
    expect(c.read(tr).to, const LocationRef('03'));
  });
}
