// Live test against a real SAP Business One Service Layer.
//
// Skipped unless credentials are given through the environment, so no
// password is stored in the repository:
//
//   MWM_SL_URL=https://host:50000/b1s/v1 MWM_SL_DB=SBODEMOGB \
//   MWM_SL_USER=manager MWM_SL_PASSWORD=... flutter test test/service_layer_live_test.dart
//
// MWM_SL_WRITE=1 also posts documents (use a test company only), and
// MWM_SL_POSTING_DATE=2022-12-31 fixes the document date for test companies
// whose posting periods do not cover today. Written for SBODEMOGB (UK demo).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/shared/models/documents.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/scan_resolution.dart';
import 'package:mwm_app/shared/models/transaction.dart';
import 'package:mwm_app/shared/repositories/document_repositories.dart';
import 'package:mwm_app/shared/repositories/service_layer/local_activity_repository.dart';
import 'package:mwm_app/shared/repositories/service_layer/service_layer_client.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_document_repositories.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_inventory_repository.dart';
import 'package:mwm_app/shared/repositories/service_layer/sl_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final env = Platform.environment;
  final url = env['MWM_SL_URL'];
  final password = env['MWM_SL_PASSWORD'];
  final skip = url == null || password == null ? 'Set MWM_SL_URL and MWM_SL_PASSWORD to run' : null;
  final write = env['MWM_SL_WRITE'] == '1';
  final postingDate = DateTime.tryParse(env['MWM_SL_POSTING_DATE'] ?? '');

  late SlSession session;
  late SlInventoryRepository inv;
  late LocalActivityRepository activity;
  const parser = BarcodeParser();

  setUpAll(() async {
    if (skip != null) return;
    final client = ServiceLayerClient(baseUrl: url!, trustSelfSigned: true);
    await client.login(companyDb: env['MWM_SL_DB'] ?? 'SBODEMOGB', user: env['MWM_SL_USER'] ?? 'manager', password: password!);
    session = SlSession(client, companyDb: env['MWM_SL_DB'] ?? 'SBODEMOGB', postingDate: postingDate);
    inv = SlInventoryRepository(session);
    SharedPreferences.setMockInitialValues({});
    activity = LocalActivityRepository(await SharedPreferences.getInstance(), companyDb: 'test');
  });

  tearDownAll(() async {
    if (skip == null) await session.client.logout();
  });

  test('master data, scanning and stock', () async {
    final whs = await inv.warehouses();
    expect(whs.map((w) => w.code), containsAll(['01', '05']));
    expect(whs.firstWhere((w) => w.code == '05').binManaged, isTrue);
    expect(whs.firstWhere((w) => w.code == '01').binManaged, isFalse);
    final bins05 = await inv.bins('05');
    expect(bins05, isNotEmpty);
    expect(bins05.where((b) => b.type == BinType.receiving).map((b) => b.code), contains('05-A1-S1-L1'));
    expect(bins05.firstWhere((b) => b.code == '05-A2-S1-L1').type, BinType.storage);
    expect((await inv.bins('01')).single.code, '01', reason: 'non-bin warehouse is one pseudo bin');
    expect((await inv.itemCatalog()).length, greaterThan(10));

    final bin = await inv.resolve('05-A1-S1-L1', parser);
    expect(bin.target, ScanTarget.bin);
    final w01 = (await inv.resolve('01', parser)).asLocationScan;
    expect(w01.target, ScanTarget.bin);
    expect(w01.bin!.code, '01');
    expect((await inv.resolve('A00001', parser)).target, ScanTarget.item);
    expect((await inv.resolve('NO-SUCH-CODE-42', parser)).target, ScanTarget.unknown);

    final inBin = await inv.stockInLocation('05', '05-A1-S1-L1');
    expect(inBin, isNotEmpty);
    expect(inBin.every((r) => r.binCode == '05-A1-S1-L1'), isTrue);
    final batch = await inv.stockForItem('B10000');
    expect(batch.every((r) => r.batch != null), isTrue);
    expect(await inv.batches('B10000'), isNotEmpty);
    expect(await inv.available('C00001', const LocationRef('05', '05-A1-S1-L1')), greaterThan(0));
    expect(await inv.available('A00001', const LocationRef('01', '01')), greaterThan(0));
    expect(await inv.searchItems(query: 'A000'), isNotEmpty);
    expect((await inv.summary('A00001')).onHand, greaterThan(0));
    expect((await inv.binItemCounts('05')), isNotEmpty);
    final overview = await inv.overview();
    expect(overview.itemCount, greaterThan(10));
    expect(overview.occupiedBins, greaterThan(0));
  }, skip: skip);

  test('document lists', () async {
    final po = SlPurchaseOrderRepository(session, activity, inv);
    final orders = await po.openOrders();
    expect(orders, isNotEmpty);
    expect(orders.where((o) => o.vendor.city.isNotEmpty), isNotEmpty, reason: 'vendor city from BusinessPartners');
    final first = await po.order(orders.first.docEntry);
    expect(first.lines, isNotEmpty);
    expect(first.vendor.city, orders.first.vendor.city);
    final picks = await SlPickListRepository(session, activity, inv).openPickLists();
    final deliverable = await SlDeliveryRepository(session, activity, inv).deliverable();
    final requests = await SlTransferRequestRepository(session, activity, inv).requests();
    final countings = await SlCountingRepository(session, activity, inv).countings();

    // The $batch counters agree with the lists the screens show.
    final stats = await SlDashboardRepository(session, inv).summary();
    expect(stats.openOrders, greaterThanOrEqualTo(orders.length));
    expect(stats.openPickLists, picks.length);
    expect(stats.deliverable, deliverable.length);
    expect(stats.openRequests, requests.where((r) => r.status != RequestStatus.closed).length);
    expect(stats.openCounts, countings.where((c) => !c.completed).length);
    expect(stats.overview.itemCount, greaterThan(10));

    // A receipt above the open quantity is refused before anything is posted.
    final line = first.lines.firstWhere((l) => l.openQty > 0);
    await expectLater(
      po.postReceipt(first.docEntry, LocationRef(first.warehouseCode), [
        ReceiptLineInput(lineNum: line.lineNum, quantity: line.openQty + 1),
      ], user: 'test'),
      throwsA(isA<SapException>().having((e) => e.message, 'message', contains('reload it'))),
    );
  }, skip: skip);

  test('postings', () async {
    final items = await inv.itemCatalog();
    final tx = SlTransactionRepository(session, activity, inv);
    const a = LocationRef('05', '05-A1-S1-L1');
    const b = LocationRef('05', '05-A2-S1-L1');
    TxLine line(String code, {LocationRef? from, LocationRef? to, String? batch, DateTime? expiry}) =>
        TxLine(id: code, item: items[code]!, quantity: 1, from: from, to: to, batch: batch, expiry: expiry);

    final gr = await tx.post(
      TxDraft(kind: TxKind.goodsReceipt, lines: [
        line('C00001', to: a),
        line('B10000', to: a, batch: 'MWM-LIVE', expiry: DateTime(2028)),
        line('A00001', to: const LocationRef('01', '01')),
      ], reference: 'live test'),
      user: 'test',
    );
    expect(gr.docNum, greaterThan(0));
    final gi = await tx.post(
      TxDraft(kind: TxKind.goodsIssue, lines: [line('C00001', from: a), line('B10000', from: a, batch: 'MWM-LIVE')]),
      user: 'test',
    );
    expect(gi.docNum, greaterThan(0));
    final st = await tx.post(
      TxDraft(kind: TxKind.stockTransfer, lines: [line('C00001', from: a, to: b), line('A00001', from: const LocationRef('01', '01'), to: a)]),
      user: 'test',
    );
    expect(st.docNum, greaterThan(0));

    // Goods Receipt PO into a warehouse without bins.
    final poRepo = SlPurchaseOrderRepository(session, activity, inv);
    // PO 680 is in GBP (local currency); EUR/USD orders need exchange rates
    // that SBODEMOGB does not have.
    final po = await poRepo.order(int.parse(env['MWM_SL_PO'] ?? '680'));
    final poLine = po.lines.firstWhere((l) => l.openQty >= 1);
    final grpo = await poRepo.postReceipt(
        po.docEntry, const LocationRef('01', '01'), [ReceiptLineInput(lineNum: poLine.lineNum, quantity: 1)],
        user: 'test');
    expect(grpo.docNum, greaterThan(0));
    expect((await poRepo.order(po.docEntry)).lines.firstWhere((l) => l.lineNum == poLine.lineNum).openQty,
        poLine.openQty - 1);

    // Transfer request 05 → 01, then transfer from bin A.
    final tr = SlTransferRequestRepository(session, activity, inv);
    final created = await tr.create(
      TxDraft(kind: TxKind.transferRequest, lines: [line('C00001', from: const LocationRef('05'), to: const LocationRef('01'))]),
      user: 'test',
    );
    final req = (await tr.requests()).firstWhere((r) => r.docNum == created.docNum);
    expect(req.createdOnDevice, isTrue);
    final moved = await tr.transferFromRequest(
        req.docEntry, '01', [RequestTransferInput(lineNum: req.lines.first.lineNum, quantity: 1, fromBin: a.binCode!)],
        user: 'test');
    expect(moved.docNum, greaterThan(0));
    expect((await tr.request(req.docEntry)).lines.first.openQty, 0);

    // Inventory counting: SAP creates it (the app only counts), then count and post.
    final sl = session.client;
    final doc = await sl.post('InventoryCountings', {
      if (postingDate != null) 'CountDate': sapDate(postingDate),
      'Remarks': 'CIT MWM live test',
      'InventoryCountingLines': [
        {'ItemCode': 'C00002', 'WarehouseCode': '05', 'BinEntry': (await session.master).binAbsByCode[a.binCode]},
      ],
    });
    final counting = SlCountingRepository(session, activity, inv);
    final c = await counting.counting((doc['DocumentEntry'] as num).toInt());
    final l = c.lines.single;
    await counting.saveBinCount(c.docEntry, a.binCode!, {l.lineNum: l.expectedQty - 1}, const []);
    expect((await counting.counting(c.docEntry)).countedBins, contains(a.binCode));
    final done = await counting.complete(c.docEntry, user: 'test');
    expect(done.docNum, c.docNum);
    expect((await counting.counting(c.docEntry)).completed, isTrue);

    // Picking and delivery: SAP releases a pick list from a sales order,
    // the app picks it from a bin and delivers it.
    final dates = postingDate == null
        ? const <String, Object?>{}
        : {'DocDate': sapDate(postingDate), 'TaxDate': sapDate(postingDate), 'DocDueDate': sapDate(postingDate)};
    final order = await sl.post('Orders', {
      ...dates,
      'CardCode': 'C20000',
      'Comments': 'CIT MWM live test',
      'DocumentLines': [
        {'ItemCode': 'I00013', 'Quantity': 2, 'WarehouseCode': '05', 'UnitPrice': 10},
      ],
    });
    await sl.postNoContent('PickLists', {
      if (postingDate != null) 'PickDate': sapDate(postingDate),
      'PickListsLines': [
        {'BaseObjectType': '17', 'OrderEntry': order['DocEntry'], 'OrderRowID': 0, 'ReleasedQuantity': 2},
      ],
    });
    final picking = SlPickListRepository(session, activity, inv);
    final pl = (await picking.openPickLists()).lastWhere((p) => p.salesOrderNum == order['DocNum']);
    expect(pl.lines.single.itemCode, 'I00013');
    await picking.savePick(pl.absEntry, [PickInput(lineNum: pl.lines.single.lineNum, pickedQty: 2, binCode: '05-A1-S2-L1')],
        user: 'test');
    final delivery = SlDeliveryRepository(session, activity, inv);
    expect((await delivery.deliverable()).map((p) => p.absEntry), contains(pl.absEntry));
    final dn = await delivery.postDelivery(pl.absEntry, user: 'test');
    expect(dn.docNum, greaterThan(0));
    expect((await delivery.deliverable()).map((p) => p.absEntry), isNot(contains(pl.absEntry)));

    expect((await activity.recent()).length, 9);
  }, skip: skip ?? (write ? null : 'Set MWM_SL_WRITE=1 to post documents'));
}
