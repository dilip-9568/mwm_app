// Live test against a real SAP Business One Service Layer.
//
// Skipped unless credentials are given through the environment, so no
// password is stored in the repository:
//
//   MWM_SL_URL=https://host:50000/b1s/v1 MWM_SL_DB=SBODEMO \
//   MWM_SL_USER=manager MWM_SL_PASSWORD=... flutter test test/service_layer_live_test.dart
//
// The test finds its own fixtures (warehouses, bins, items in stock) in the
// company, so it does not depend on one demo database. Checks the company
// has no data for (no open purchase order, no warehouse without bins, no
// customer) are left out and printed.
//
// MWM_SL_WRITE=1 also posts documents (use a test company only), and
// MWM_SL_POSTING_DATE=yyyy-mm-dd fixes the document date for companies whose
// posting periods do not cover today. MWM_SL_PO and MWM_SL_CUSTOMER choose
// the purchase order and customer used by the postings.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mwm_app/core/scanner/barcode_parser.dart';
import 'package:mwm_app/core/scanner/scan_notice.dart';
import 'package:mwm_app/shared/models/item.dart';
import 'package:mwm_app/shared/models/location.dart';
import 'package:mwm_app/shared/models/scan_resolution.dart';
import 'package:mwm_app/shared/models/stock.dart';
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
  final companyDb = env['MWM_SL_DB'] ?? 'SBODEMO';

  late SlSession session;
  late SlInventoryRepository inv;
  late LocalActivityRepository activity;
  const parser = BarcodeParser();

  // Fixtures found in the company.
  late Map<String, Item> items;
  late List<Warehouse> warehouses;
  late StockRecord binStock; // stock in a bin of a bin-managed warehouse
  Warehouse? plainWhs; // a warehouse without bins

  // ignore: avoid_print
  void note(String msg) => print('live test: $msg');

  setUpAll(() async {
    if (skip != null) return;
    final client = ServiceLayerClient(baseUrl: url!, trustSelfSigned: true);
    await client.login(companyDb: companyDb, user: env['MWM_SL_USER'] ?? 'manager', password: password!);
    final watch = Stopwatch()..start();
    session = await SlSession.open(client, companyDb: companyDb, postingDate: postingDate);
    note('master data at sign-in: ${watch.elapsedMilliseconds} ms');
    inv = SlInventoryRepository(session);
    SharedPreferences.setMockInitialValues({});
    activity = LocalActivityRepository(await SharedPreferences.getInstance(), companyDb: 'test');

    warehouses = await inv.warehouses();
    final binManaged = {for (final w in warehouses) w.code: w.binManaged};
    final stock = await inv.stockRows();
    watch.reset();
    items = await inv.items(stock.map((r) => r.itemCode));
    note('${items.length} items of ${stock.length} stock rows read on demand: ${watch.elapsedMilliseconds} ms');
    binStock = stock.firstWhere(
      (r) => binManaged[r.warehouseCode] == true && r.serial == null && r.quantity >= 2 && items.containsKey(r.itemCode),
      orElse: () => throw StateError('$companyDb has no stock in a bin to test with'),
    );
    plainWhs = warehouses.where((w) => !w.binManaged).firstOrNull;
    note('$companyDb: item ${binStock.itemCode} in ${binStock.warehouseCode}/${binStock.binCode}, '
        'warehouse without bins: ${plainWhs?.code ?? 'none'}');
  });

  tearDownAll(() async {
    if (skip == null) await session.client.logout();
  });

  test('master data, scanning and stock', () async {
    final item = binStock.itemCode;
    final here = LocationRef(binStock.warehouseCode, binStock.binCode);
    expect(items, isNotEmpty);
    expect(warehouses.firstWhere((w) => w.code == here.warehouseCode).binManaged, isTrue);
    expect((await inv.bins(here.warehouseCode)).map((b) => b.code), contains(here.binCode));
    if (plainWhs case final w?) {
      expect((await inv.bins(w.code)).single.code, w.code, reason: 'non-bin warehouse is one pseudo bin');
      final scan = (await inv.resolve(w.code, parser)).asLocationScan;
      expect(scan.target, ScanTarget.bin);
      expect(scan.bin!.code, w.code);
    }

    expect((await inv.resolve(here.binCode!, parser)).target, ScanTarget.bin);
    expect((await inv.resolve(item, parser)).target, ScanTarget.item);
    // A new session looks a scanned item up in SAP, in any letter case.
    final fresh = SlInventoryRepository(SlSession(session.client, await SlMasterData.load(session.client), companyDb: companyDb));
    final watch = Stopwatch()..start();
    final cold = await fresh.resolve(item.toLowerCase(), parser);
    note('first scan of $item in a new session: ${watch.elapsedMilliseconds} ms');
    expect(cold.item?.code, item);
    expect((await fresh.resolve(here.binCode!, parser)).target, ScanTarget.bin);
    expect((await fresh.findItems(item)).map((i) => i.code), contains(item));
    expect((await inv.resolve('NO-SUCH-CODE-42', parser)).target, ScanTarget.unknown);

    final inBin = await inv.stockInLocation(here.warehouseCode, here.binCode);
    expect(inBin.map((r) => r.itemCode), contains(item));
    expect(inBin.every((r) => r.binCode == here.binCode), isTrue);
    final forItem = await inv.stockForItem(item);
    expect(forItem, isNotEmpty);
    if (items[item]!.management == ItemManagement.batch) {
      expect(forItem.every((r) => r.batch != null), isTrue);
      expect(await inv.batches(item), isNotEmpty);
    }
    expect(await inv.available(item, here, batch: binStock.batch), greaterThan(0));
    expect(await inv.searchItems(query: item), isNotEmpty);
    expect((await inv.summary(item)).onHand, greaterThan(0));
    expect(await inv.binItemCounts(here.warehouseCode), isNotEmpty);
    expect(await inv.lowStockCount(), greaterThanOrEqualTo(0));
  }, skip: skip);

  test('item cost per warehouse (scan price rule)', () async {
    final cost = await inv.warehouseCost(binStock.itemCode, binStock.warehouseCode);
    note('cost of ${binStock.itemCode} in ${binStock.warehouseCode}: ${cost ?? 'no perpetual inventory'}');
    if (cost != null) expect(cost, greaterThanOrEqualTo(0));
    expect(await inv.warehouseCost('NO-SUCH-ITEM-42', binStock.warehouseCode), anyOf(isNull, 0));
  }, skip: skip);

  test('NVE table (pallet and box scans)', () async {
    // Companies without the Hubergroup NVE table have no pallets: the scan
    // stays unknown instead of failing.
    final List<Json> rows;
    try {
      rows = await session.client.getAll(SlInventoryRepository.nveTable, query: {r'$top': '1'});
    } on SapException catch (e) {
      note('$companyDb has no NVE table: ${e.message}');
      expect((await inv.resolve('00140428710240035469', parser)).target, ScanTarget.unknown);
      return;
    }
    if (rows.isEmpty) return note('$companyDb: NVE table is empty');
    final row = rows.first;
    note('NVE row: $row');
    for (final code in {row['U_VPS_PARENT'], row['U_VPS_CHILD']}.whereType<String>()) {
      final res = await inv.resolve(code, parser);
      expect(res.target, ScanTarget.pallet, reason: code);
      expect(res.pallet!.lines, isNotEmpty);
      expect(res.contents.map((c) => c.code), contains(row['U_VPS_ITEMCODE']));
    }
    // Some rows hold the SSCC without its `00`; the scan (with it) finds them.
    final bare = await session.client.getAll(SlInventoryRepository.nveTable,
        query: {r'$filter': "startswith(U_VPS_CHILD,'14')", r'$top': '1'});
    if (bare.firstOrNull?['U_VPS_CHILD'] case final String child when child.length == 18) {
      final res = await inv.resolve('00$child', parser);
      expect(res.target, ScanTarget.pallet, reason: '00$child');
      expect(res.pallet!.isPallet, isFalse);
    }
    // A label whose NVE SAP does not list says so.
    expect((await inv.resolve('00140428710240035469', parser)).unknownNotice, NoticeCode.nveNotFound);
  }, skip: skip);

  test('document lists', () async {
    final po = SlPurchaseOrderRepository(session, activity, inv);
    final orders = await po.openOrders();
    final picks = await SlPickListRepository(session, activity, inv).openPickLists();
    final deliverable = await SlDeliveryRepository(session, activity, inv).deliverable();
    await SlTransferRequestRepository(session, activity, inv).requests();
    final transfers = await SlPickedTransferRepository(session, activity, inv).transferable();
    expect(transfers.where((p) => p.lines.any((l) => l.request == null)), isEmpty);
    final countings = await SlCountingRepository(session, activity, inv).countings();

    // The $batch counters agree with the lists the screens show.
    final stats = await SlDashboardRepository(session, inv).summary();
    expect(stats.openOrders, greaterThanOrEqualTo(orders.length));
    expect(stats.openPickLists, picks.length);
    expect(stats.deliverable, deliverable.length);
    expect(stats.openCounts, countings.where((c) => !c.completed).length);
    expect(stats.lowStockCount, greaterThanOrEqualTo(0));

    if (orders.isEmpty) return note('no open purchase orders: receipt checks left out');
    final first = await po.order(orders.first.docEntry);
    expect(first.lines, isNotEmpty);
    expect(first.vendor.city, orders.first.vendor.city);

    // A receipt above the open quantity is refused before anything is posted.
    final line = first.lines.firstWhere((l) => l.openQty > 0);
    await expectLater(
      po.postReceipt(first.docEntry, LocationRef(first.warehouseCode), [
        ReceiptLineInput(lineNum: line.lineNum, quantity: line.openQty + 1),
      ], user: 'test'),
      throwsA(isA<SapException>().having((e) => e.message, 'message', contains('open it again'))),
    );
  }, skip: skip);

  test('postings', () async {
    final sl = session.client;
    final tx = SlTransactionRepository(session, activity, inv);
    final item = items[binStock.itemCode]!;
    final batched = item.management == ItemManagement.batch;
    final a = LocationRef(binStock.warehouseCode, binStock.binCode);
    final b = LocationRef(
      a.warehouseCode,
      (await inv.bins(a.warehouseCode)).firstWhere((x) => x.code != a.binCode && x.type != BinType.receiving).code,
    );
    final plain = plainWhs == null ? null : LocationRef(plainWhs!.code, plainWhs!.code);
    final batch = batched ? 'MWM-LIVE-${DateTime.now().millisecondsSinceEpoch}' : null;
    var posted = 0;
    TxLine line({LocationRef? from, LocationRef? to}) => TxLine(
          id: item.code,
          item: item,
          quantity: 1,
          from: from,
          to: to,
          batch: batch,
          expiry: batched ? DateTime(2030) : null,
        );

    // Goods receipt of a new batch, issue and transfer of it.
    final gr = await tx.post(
      TxDraft(kind: TxKind.goodsReceipt, lines: [line(to: a), line(to: a), if (plain != null) line(to: plain)], reference: 'live test'),
      user: 'test',
    );
    expect(gr.docNum, greaterThan(0));
    final gi = await tx.post(TxDraft(kind: TxKind.goodsIssue, lines: [line(from: a)]), user: 'test');
    expect(gi.docNum, greaterThan(0));
    final st = await tx.post(
      TxDraft(kind: TxKind.stockTransfer, lines: [line(from: a, to: b), if (plain != null) line(from: plain, to: a)]),
      user: 'test',
    );
    expect(st.docNum, greaterThan(0));
    posted += 3;

    // Goods Receipt PO: the given order, else the first open one.
    final poRepo = SlPurchaseOrderRepository(session, activity, inv);
    final poEntry = int.tryParse(env['MWM_SL_PO'] ?? '') ?? (await poRepo.openOrders()).firstOrNull?.docEntry;
    if (poEntry == null) {
      note('no open purchase order: Goods Receipt PO left out');
    } else {
      final po = await poRepo.order(poEntry);
      final poLine = po.lines.firstWhere((l) => l.openQty >= 1);
      final poItem = items[poLine.itemCode];
      final to = warehouses.firstWhere((w) => w.code == po.warehouseCode).binManaged
          ? LocationRef(po.warehouseCode, (await inv.bins(po.warehouseCode)).first.code)
          : LocationRef(po.warehouseCode, po.warehouseCode);
      final grpo = await poRepo.postReceipt(
          po.docEntry,
          to,
          [
            ReceiptLineInput(
                lineNum: poLine.lineNum,
                quantity: 1,
                batch: poItem?.management == ItemManagement.batch ? 'MWM-LIVE-PO' : null),
          ],
          user: 'test');
      expect(grpo.docNum, greaterThan(0));
      expect((await poRepo.order(po.docEntry)).lines.firstWhere((l) => l.lineNum == poLine.lineNum).openQty,
          poLine.openQty - 1);
      posted++;
    }

    // Transfer request to the warehouse without bins: SAP releases a pick list
    // of it, the app picks it from bin A and transfers what was picked.
    if (plain == null) {
      note('no warehouse without bins: transfer request left out');
    } else {
      final tr = SlTransferRequestRepository(session, activity, inv);
      final created = await tr.create(
        TxDraft(kind: TxKind.transferRequest, lines: [
          TxLine(id: item.code, item: item, quantity: 1, from: LocationRef(a.warehouseCode), to: LocationRef(plain.warehouseCode)),
        ]),
        user: 'test',
      );
      final req = (await tr.requests()).firstWhere((r) => r.docNum == created.docNum);
      expect(req.createdOnDevice, isTrue);
      await sl.postNoContent('PickLists', {
        if (postingDate != null) 'PickDate': sapDate(postingDate),
        'PickListsLines': [
          {
            'BaseObjectType': '1250000001',
            'OrderEntry': req.docEntry,
            'OrderRowID': req.lines.first.lineNum,
            'ReleasedQuantity': 1,
          },
        ],
      });
      final picking = SlPickListRepository(session, activity, inv);
      final pl = (await picking.openPickLists()).lastWhere((p) => p.transferRequestNum == created.docNum);
      final transfers = SlPickedTransferRepository(session, activity, inv);
      Future<List<int>> listed() async => [for (final p in await transfers.transferable()) p.absEntry];
      expect(await listed(), isNot(contains(pl.absEntry)));
      final n = pl.lines.single.lineNum;
      await picking.savePick(pl.absEntry, [PickInput(lineNum: n, pickedQty: 1, binCode: a.binCode!)], user: 'test');
      expect(await listed(), contains(pl.absEntry));
      final moved = await transfers.postTransfer(
          pl.absEntry, [PickedTransferInput(lineNum: n, quantity: 1, fromBin: a.binCode!)], user: 'test');
      expect(moved.docNum, greaterThan(0));
      expect(await listed(), isNot(contains(pl.absEntry)));
      posted += 3;
    }

    // Inventory counting: SAP creates it (the app only counts), then count.
    final doc = await sl.post('InventoryCountings', {
      if (postingDate != null) 'CountDate': sapDate(postingDate),
      'Remarks': 'MWM live test',
      'InventoryCountingLines': [
        {'ItemCode': item.code, 'WarehouseCode': a.warehouseCode, 'BinEntry': await session.master.binAbs(a.warehouseCode, a.binCode)},
      ],
    });
    final counting = SlCountingRepository(session, activity, inv);
    final c = await counting.counting((doc['DocumentEntry'] as num).toInt());
    final l = c.lines.single;
    await counting.saveBinCount(
        c.docEntry, a.binCode!, [CountInput(lineNum: l.lineNum, itemCode: l.itemCode, quantity: l.expectedQty + 1)]);
    expect((await counting.counting(c.docEntry)).countedBins, contains(a.binCode));
    // The app leaves the document open; the test closes the one it made.
    expect((await counting.counting(c.docEntry)).completed, isFalse);
    await sl.postNoContent('InventoryCountings(${c.docEntry})/Close');
    expect((await counting.counting(c.docEntry)).completed, isTrue);
    posted++;

    // A batch and a serial counted must still be there when read back.
    for (final (entity, field, isSerial) in [
      ('BatchNumberDetails', 'Batch', false),
      ('SerialNumberDetails', 'SerialNumber', true),
    ]) {
      final known = ((await sl.get(entity, query: {r'$select': 'ItemCode,$field', r'$top': '1'}))['value'] as List)
          .cast<Map<String, dynamic>>()
          .firstOrNull;
      if (known == null) {
        note('no $entity: counting them left out');
        continue;
      }
      final code = '${known['ItemCode']}', number = '${known[field]}';
      final tracked = await sl.post('InventoryCountings', {
        if (postingDate != null) 'CountDate': sapDate(postingDate),
        'Remarks': 'MWM live test',
        'InventoryCountingLines': [
          {'ItemCode': code, 'WarehouseCode': a.warehouseCode, 'BinEntry': await session.master.binAbs(a.warehouseCode, a.binCode)},
        ],
      });
      final entry = (tracked['DocumentEntry'] as num).toInt();
      final first = (await counting.counting(entry)).lines.single;
      await counting.saveBinCount(entry, a.binCode!, [
        CountInput(
          lineNum: first.lineNum,
          itemCode: code,
          quantity: 1,
          batches: isSerial ? const {} : {number: 1},
          serials: isSerial ? [number] : const [],
        ),
      ]);
      final saved = (await counting.counting(entry)).lines.single;
      expect(isSerial ? saved.serials : saved.batches.keys.toList(), [number]);
      await sl.postNoContent('InventoryCountings($entry)/Close');
      posted++;
    }

    // Picking and delivery: SAP releases a pick list from a sales order,
    // the app picks it from bin B and delivers it.
    final customer = env['MWM_SL_CUSTOMER'] ??
        ((await sl.get('BusinessPartners', query: {
          r'$select': 'CardCode',
          r'$filter': "CardType eq 'cCustomer'",
          r'$top': '1',
        }))['value'] as List?)
            ?.cast<Map<String, Object?>>()
            .firstOrNull?['CardCode'] as String?;
    if (customer == null) {
      note('no customer: picking and delivery left out');
    } else {
      final dates = postingDate == null
          ? const <String, Object?>{}
          : {'DocDate': sapDate(postingDate), 'TaxDate': sapDate(postingDate), 'DocDueDate': sapDate(postingDate)};
      final order = await sl.post('Orders', {
        ...dates,
        'CardCode': customer,
        'Comments': 'MWM live test',
        'DocumentLines': [
          {'ItemCode': item.code, 'Quantity': 1, 'WarehouseCode': a.warehouseCode, 'UnitPrice': 10},
        ],
      });
      await sl.postNoContent('PickLists', {
        if (postingDate != null) 'PickDate': sapDate(postingDate),
        'PickListsLines': [
          {'BaseObjectType': '17', 'OrderEntry': order['DocEntry'], 'OrderRowID': 0, 'ReleasedQuantity': 1},
        ],
      });
      final picking = SlPickListRepository(session, activity, inv);
      final pl = (await picking.openPickLists()).lastWhere((p) => p.salesOrderNum == order['DocNum']);
      expect(pl.lines.single.itemCode, item.code);
      await picking.savePick(pl.absEntry, [PickInput(lineNum: pl.lines.single.lineNum, pickedQty: 1, binCode: b.binCode!)],
          user: 'test');
      final delivery = SlDeliveryRepository(session, activity, inv);
      expect((await delivery.deliverable()).map((p) => p.absEntry), contains(pl.absEntry));
      final dn = await delivery.postDelivery(pl.absEntry, user: 'test');
      expect(dn.docNum, greaterThan(0));
      expect((await delivery.deliverable()).map((p) => p.absEntry), isNot(contains(pl.absEntry)));
      posted += 2;
    }

    expect((await activity.recent()).length, posted);
  }, skip: skip ?? (write ? null : 'Set MWM_SL_WRITE=1 to post documents'));
}
