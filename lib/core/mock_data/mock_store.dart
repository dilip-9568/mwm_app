import 'dart:math';

import '../../shared/models/documents.dart';
import '../../shared/models/item.dart';
import '../../shared/models/location.dart';
import '../../shared/models/stock.dart';
import '../../shared/models/transaction.dart';
import 'seed_data.dart';

/// In-memory demo database shared by every mock repository.
///
/// Seeded deterministically (fixed random seed, dates relative to app
/// start) so the same items, bins and documents appear across all
/// modules and survive screen rebuilds. Postings mutate this store, so a
/// goods receipt immediately shows up in stock information, etc.
///
/// This class is only used by `shared/repositories/mock/*`. Real API
/// repositories will not use it.
class MockStore {
  MockStore({DateTime? now}) : now = now ?? DateTime.now() {
    _seed();
  }

  final DateTime now;
  DateTime get today => DateTime(now.year, now.month, now.day);

  final Map<String, Item> items = {};
  final Map<String, String> _gtinIndex = {};
  final Map<String, Warehouse> warehouses = {};
  final Map<String, BinLocation> bins = {};
  final List<StockRecord> stock = [];
  final Map<String, Pallet> pallets = {};
  final Map<int, PurchaseOrder> purchaseOrders = {};
  final Map<int, PickList> pickLists = {};
  final Map<int, TransferRequest> transferRequests = {};
  final Map<int, InventoryCounting> countings = {};

  /// See [seedNoContainerPrefixes].
  final List<String> noContainerPrefixes = seedNoContainerPrefixes;

  /// Newest first.
  final List<ActivityEntry> activities = [];

  final Map<SapObject, int> _docNums = {
    SapObject.goodsReceiptPo: 52310,
    SapObject.goodsReceipt: 61204,
    SapObject.goodsIssue: 63118,
    SapObject.delivery: 88412,
    SapObject.stockTransfer: 74530,
    SapObject.transferRequest: 1203,
    SapObject.inventoryCounting: 3102,
    SapObject.pickList: 8814,
  };
  int _activitySeq = 0;
  int _docEntrySeq = 900;

  // ---------------------------------------------------------------------------
  // Queries
  // ---------------------------------------------------------------------------

  Item? itemByGtin(String gtin14) {
    final code = _gtinIndex[gtin14.padLeft(14, '0')];
    return code == null ? null : items[code];
  }

  /// Adds an item that a real label names (AI 240 + 91) but the demo master
  /// data lacks – the stand-in for the legacy app fetching an unknown item
  /// from the server (`ScannerBase.GetItem`). Real scans then land in the
  /// list instead of being rejected.
  Item registerLabelItem({
    required String code,
    required String ident,
    String? container,
    required bool hasBatch,
    required bool hasSerial,
    required bool byWeight,
  }) {
    final existing = items[code];
    if (existing != null) return existing;
    final item = Item(
      code: code,
      description: container == null || code == ident ? ident : '$ident ($container)',
      group: 'Inks',
      uom: byWeight ? 'kg' : 'pcs',
      gtin: demoGtin(items.length + 1),
      management: hasSerial
          ? ItemManagement.serial
          : hasBatch
              ? ItemManagement.batch
              : ItemManagement.none,
      decimalQty: byWeight,
    );
    items[code] = item;
    _gtinIndex[item.gtin.padLeft(14, '0')] = code;
    return item;
  }

  StockRecord? recordForSerial(String serial) {
    for (final r in stock) {
      if (r.serial != null && r.serial!.toUpperCase() == serial.toUpperCase() && r.quantity > 0) return r;
    }
    return null;
  }

  Iterable<StockRecord> stockFor(String itemCode) =>
      stock.where((r) => r.itemCode == itemCode && r.quantity > 0);

  Iterable<StockRecord> stockIn(String whs, [String? bin]) => stock.where(
      (r) => r.warehouseCode == whs && (bin == null || r.binCode == bin) && r.quantity > 0);

  double available(String itemCode, String whs, {String? bin, String? batch, String? serial}) {
    var sum = 0.0;
    for (final r in stock) {
      if (r.itemCode != itemCode || r.warehouseCode != whs) continue;
      if (bin != null && r.binCode != bin) continue;
      if (batch != null && r.batch != batch) continue;
      if (serial != null && r.serial != serial) continue;
      sum += r.quantity;
    }
    return sum;
  }

  double onHand(String itemCode) => stockFor(itemCode).fold(0, (s, r) => s + r.quantity);

  /// Quantity reserved by open (not yet delivered) pick lists.
  double committed(String itemCode) {
    var sum = 0.0;
    for (final p in pickLists.values) {
      if (p.delivered) continue;
      for (final l in p.lines) {
        if (l.itemCode == itemCode) sum += l.requiredQty;
      }
    }
    return sum;
  }

  // ---------------------------------------------------------------------------
  // Stock mutations
  // ---------------------------------------------------------------------------

  void addStock(String itemCode, String whs, String bin, double qty,
      {String? batch, String? serial, DateTime? expiry, DateTime? receivedOn}) {
    if (qty <= 0) return;
    final i = stock.indexWhere((r) => r.sameKey(itemCode, bin, batch, serial));
    if (i >= 0) {
      stock[i] = stock[i].copyWith(quantity: stock[i].quantity + qty);
    } else {
      stock.add(StockRecord(
        itemCode: itemCode,
        warehouseCode: whs,
        binCode: bin,
        quantity: qty,
        batch: batch,
        serial: serial,
        expiry: expiry,
        receivedOn: receivedOn ?? now,
      ));
    }
  }

  /// Removes [qty] from a bin and returns the portions taken (with their
  /// batch/serial/expiry) so a transfer can re-create them elsewhere.
  /// Without an explicit batch, batches are consumed first-expiry-first-out.
  List<StockRecord> takeStock(String itemCode, String whs, String? bin, double qty,
      {String? batch, String? serial}) {
    final candidates = stock
        .where((r) =>
            r.itemCode == itemCode &&
            r.warehouseCode == whs &&
            (bin == null || r.binCode == bin) &&
            (batch == null || r.batch == batch) &&
            (serial == null || r.serial == serial) &&
            r.quantity > 0)
        .toList()
      ..sort((a, b) => (a.expiry ?? DateTime(2100)).compareTo(b.expiry ?? DateTime(2100)));
    final taken = <StockRecord>[];
    var remaining = qty;
    for (final r in candidates) {
      if (remaining <= 0) break;
      final take = min(remaining, r.quantity);
      final idx = stock.indexOf(r);
      stock[idx] = r.copyWith(quantity: r.quantity - take);
      taken.add(r.copyWith(quantity: take));
      remaining -= take;
    }
    stock.removeWhere((r) => r.quantity <= 0);
    return taken;
  }

  void putStock(List<StockRecord> portions, String whs, String bin) {
    for (final p in portions) {
      addStock(p.itemCode, whs, bin, p.quantity,
          batch: p.batch, serial: p.serial, expiry: p.expiry, receivedOn: p.receivedOn);
    }
  }

  void setStock(String itemCode, String whs, String bin, double qty, {String? batch}) {
    final current = available(itemCode, whs, bin: bin, batch: batch);
    if (qty > current) {
      addStock(itemCode, whs, bin, qty - current, batch: batch);
    } else if (qty < current) {
      takeStock(itemCode, whs, bin, current - qty, batch: batch);
    }
  }

  // ---------------------------------------------------------------------------
  // Documents
  // ---------------------------------------------------------------------------

  int nextDocNum(SapObject object) => _docNums[object] = (_docNums[object] ?? 1000) + 1;
  int nextDocEntry() => ++_docEntrySeq;

  PostingResult log(SapObject object, int docNum, List<double> quantities, String summary, String user) {
    final total = quantities.fold<double>(0, (s, q) => s + q);
    final entry = ActivityEntry(
      id: 'act-${++_activitySeq}',
      object: object,
      docNum: docNum,
      timestamp: DateTime.now(),
      lineCount: quantities.length,
      quantity: total,
      summary: summary,
      user: user,
    );
    activities.insert(0, entry);
    return PostingResult(
      object: object,
      docNum: docNum,
      postedAt: entry.timestamp,
      lineCount: quantities.length,
      quantity: total,
      summary: summary,
    );
  }

  // ---------------------------------------------------------------------------
  // Seeding
  // ---------------------------------------------------------------------------

  void _seed() {
    final rnd = Random(20261027);
    for (final w in seedWarehouses) {
      warehouses[w.code] = w;
    }
    seedBinLayout.forEach((whs, layout) {
      _addBin('$whs-RECV', whs, 'R', BinType.receiving);
      if (whs == '01' || whs == '02') _addBin('$whs-SHIP', whs, 'S', BinType.shipping);
      for (final zone in layout.zones) {
        for (var r = 1; r <= layout.racks; r++) {
          for (var l = 1; l <= layout.levels; l++) {
            _addBin(_binCode(whs, zone, r, l), whs, zone, whs == '03' ? BinType.quality : BinType.storage);
          }
        }
      }
    });

    final all = [...seedItems, ...generatedFasteners(), ...seedContainerItems];
    for (var i = 0; i < all.length; i++) {
      final s = all[i];
      final item = Item(
        code: s.code,
        description: s.description,
        group: s.group,
        uom: s.uom,
        gtin: demoGtin(i + 1),
        management: s.management,
        reorderLevel: s.reorder,
        shelfLifeDays: s.shelfLife,
        unitPrice: s.price,
        decimalQty: s.decimal,
      );
      items[item.code] = item;
      _gtinIndex[item.gtin.padLeft(14, '0')] = item.code;
    }
    for (var i = 0; i < all.length - seedContainerItems.length; i++) {
      _seedStock(all[i], i, rnd);
    }

    _seedAnchors();
    _seedPallets();
    _seedPurchaseOrders();
    _seedPickLists();
    _seedTransferRequests();
    _seedCountings();
    _seedActivities();
    _seedInks();
  }

  /// Legacy-style ink demo (bins `MGS…`, batches `150923-01`). Runs last
  /// so every earlier document, bin and stock record stays as it was.
  void _seedInks() {
    for (final b in seedInkBins) {
      _addBin(b, '01', 'M', BinType.storage);
    }
    for (final (code, bin, qty, batch, age) in seedInkStock) {
      final received = today.subtract(Duration(days: age));
      final shelfLife = items[code]!.shelfLifeDays;
      addStock(code, '01', bin, qty,
          batch: batch,
          receivedOn: received,
          expiry: shelfLife == null ? null : received.add(Duration(days: shelfLife)));
    }
    final due = today.add(const Duration(days: 1));
    purchaseOrders[519] = PurchaseOrder(
      docEntry: 519,
      docNum: 240339,
      vendor: seedVendors[0],
      docDate: due.subtract(const Duration(days: 7)),
      dueDate: due,
      warehouseCode: '01',
      vendorRef: 'HG-55120',
      lines: const [
        PoLine(lineNum: 0, itemCode: '41UGB5000M-0132-L', orderedQty: 50, receivedQty: 0),
        PoLine(lineNum: 1, itemCode: '41UGB5100M-0133-L', orderedQty: 25, receivedQty: 0),
        PoLine(lineNum: 2, itemCode: '41UGB5300M-0135-L', orderedQty: 25, receivedQty: 0),
      ],
    );
    pickLists[8815] = PickList(
      absEntry: 8815,
      salesOrderNum: 10460,
      customer: seedCustomers[1],
      shipTo: 'Gate 2 · Ipari Park, Győr',
      pickDate: today,
      warehouseCode: '01',
      priority: Priority.normal,
      lines: [
        _pickLine(0, '41UGB5000M-0132-L', '01', 10),
        _pickLine(1, '41UGB5100M-0133-L', '01', 5),
        _pickLine(2, '41UGB5300M-0135-L', '01', 7.5),
      ],
    );
    transferRequests[704] = TransferRequest(
      docEntry: 704,
      docNum: 1204,
      fromWarehouse: '01',
      toWarehouse: '02',
      docDate: today.subtract(const Duration(days: 1)),
      dueDate: today.add(const Duration(days: 2)),
      requester: 'Anna Nagy',
      remarks: 'Ink replenishment press hall',
      lines: const [
        TransferRequestLine(lineNum: 0, itemCode: '41UGB5000M-0132-L', quantity: 10, transferredQty: 0),
        TransferRequestLine(lineNum: 1, itemCode: '41UGB5200M-0134-L', quantity: 5, transferredQty: 0),
      ],
    );
  }

  void _addBin(String code, String whs, String zone, BinType type) =>
      bins[code] = BinLocation(code: code, warehouseCode: whs, zone: zone, type: type);

  static String _binCode(String whs, String zone, int rack, int level) =>
      '$whs-$zone-${rack.toString().padLeft(2, '0')}-${level.toString().padLeft(2, '0')}';

  String _zoneFor(String group, String whs) {
    switch (whs) {
      case '02':
        return const {'Fasteners', 'Bearings', 'Hydraulics', 'Pneumatics'}.contains(group) ? 'A' : 'B';
      case '03':
        return 'Q';
      case '04':
        return 'P';
    }
    return switch (group) {
      'Fasteners' || 'Safety' || 'Tools' => 'A',
      'Bearings' || 'Hydraulics' || 'Pneumatics' || 'Drives' || 'Lubricants' => 'B',
      _ => 'C',
    };
  }

  String _placeBin(String whs, String group, int i, int k) {
    final layout = seedBinLayout[whs]!;
    final zone = _zoneFor(group, whs);
    final rack = 1 + (i + k * 2) % layout.racks;
    final level = 1 + (i * 7 + k) % layout.levels;
    return _binCode(whs, zone, rack, level);
  }

  void _seedStock(SeedItem s, int i, Random rnd) {
    final placements = <(String, double)>[('01', 0.6)];
    if (i % 3 != 2) placements.add(('01', 0.25));
    if (i.isEven || s.management == ItemManagement.serial) placements.add(('02', 0.3));
    if (const {'Drives', 'Lubricants', 'Safety'}.contains(s.group) || (s.group == 'Fasteners' && i % 4 == 0)) {
      placements.add(('04', 0.15));
    }
    var serialSeq = 1;
    final codeKey = s.code.replaceAll('-', '');
    for (var k = 0; k < placements.length; k++) {
      final (whs, share) = placements[k];
      final bin = _placeBin(whs, s.group, i, whs == '01' ? k : 0);
      final received = today.subtract(Duration(days: 10 + rnd.nextInt(150)));
      switch (s.management) {
        case ItemManagement.serial:
          final units = 1 + rnd.nextInt(2);
          for (var u = 0; u < units; u++) {
            addStock(s.code, whs, bin, 1,
                serial: 'SN-$codeKey-${(serialSeq++).toString().padLeft(4, '0')}', receivedOn: received);
          }
        case ItemManagement.batch:
          final total = max(2, (s.baseQty * share * (0.7 + rnd.nextDouble() * 0.6)).round());
          final batches = total > 6 && rnd.nextBool() ? 2 : 1;
          for (var b = 0; b < batches; b++) {
            final produced = received.subtract(Duration(days: 30 * b));
            final yymm = '${(produced.year % 100).toString().padLeft(2, '0')}${produced.month.toString().padLeft(2, '0')}';
            final batch = '${s.code[0]}$yymm-${(100 + rnd.nextInt(899))}';
            addStock(s.code, whs, bin, (total / batches).roundToDouble(),
                batch: batch,
                expiry: s.shelfLife == null ? null : produced.add(Duration(days: s.shelfLife!)),
                receivedOn: produced);
          }
        case ItemManagement.none:
          final qty = max(1, (s.baseQty * share * (0.7 + rnd.nextDouble() * 0.6)).round());
          addStock(s.code, whs, bin, qty.toDouble(), receivedOn: received);
      }
    }
  }

  void _put(String item, String bin, double qty, {String? batch, String? serial, DateTime? expiry}) =>
      addStock(item, bins[bin]!.warehouseCode, bin, qty,
          batch: batch, serial: serial, expiry: expiry, receivedOn: today.subtract(const Duration(days: 21)));

  /// Fixed records that the demo barcodes rely on.
  void _seedAnchors() {
    _put('BRG-2001', '01-B-02-03', 48, batch: 'B2410-017');
    _put('HYD-3010', '01-B-01-02', 1, serial: 'SN-HYD3010-0007');
    _put('LUB-8001', '01-B-04-01', 72, batch: 'L2408-221', expiry: today.add(const Duration(days: 200)));
    _put('FAS-1001', '01-A-01-02', 1200);
    _put('ELE-4005', '01-C-02-01', 1, serial: 'SN-ELE4005-0012');
  }

  void _seedPallets() {
    void pallet(int ref, String bin, String origin, double weight, List<PalletLine> lines) {
      final sscc = demoSscc(ref);
      pallets[sscc] = Pallet(
        sscc: sscc,
        warehouseCode: bins[bin]!.warehouseCode,
        binCode: bin,
        lines: lines,
        packedOn: today.subtract(Duration(days: ref + 1)),
        origin: origin,
        weightKg: weight,
      );
      for (final l in lines) {
        _put(l.itemCode, bin, l.quantity, batch: l.batch);
      }
    }

    pallet(1, '01-RECV', 'Nordwerk Fasteners GmbH', 412.5, const [
      PalletLine(itemCode: 'FAS-1001', quantity: 500),
      PalletLine(itemCode: 'FAS-1002', quantity: 800),
      PalletLine(itemCode: 'FAS-1003', quantity: 1000),
    ]);
    pallet(2, '01-B-01-01', 'Kugellager Schmidt AG', 96.0, const [
      PalletLine(itemCode: 'BRG-2001', quantity: 24, batch: 'B2410-017'),
      PalletLine(itemCode: 'BRG-2002', quantity: 12, batch: 'T2409-004'),
    ]);
    pallet(3, '02-A-01-01', 'Pannon Packaging Kft.', 188.0, const [
      PalletLine(itemCode: 'PKG-6003', quantity: 200),
      PalletLine(itemCode: 'PKG-6002', quantity: 20, batch: 'F2410-112'),
    ]);
  }

  void _seedPurchaseOrders() {
    void po(int entry, int num, int vendor, String whs, int dueOffset, List<(String, double, double)> lines,
        [String? ref]) {
      final due = today.add(Duration(days: dueOffset));
      purchaseOrders[entry] = PurchaseOrder(
        docEntry: entry,
        docNum: num,
        vendor: seedVendors[vendor],
        docDate: due.subtract(const Duration(days: 10)),
        dueDate: due,
        warehouseCode: whs,
        vendorRef: ref,
        lines: [
          for (var i = 0; i < lines.length; i++)
            PoLine(lineNum: i, itemCode: lines[i].$1, orderedQty: lines[i].$2, receivedQty: lines[i].$3),
        ],
      );
    }

    po(512, 240318, 0, '01', 0, [('FAS-1001', 2000, 0), ('FAS-1002', 3000, 0), ('FAS-1003', 5000, 0), ('FAS-1010', 1000, 0)], 'NW-88231');
    po(513, 240322, 1, '01', -1, [('BRG-2001', 120, 40), ('BRG-2002', 48, 0), ('BRG-2010', 24, 0)], 'KS-4410');
    po(514, 240325, 2, '01', 1, [('HYD-3001', 60, 0), ('HYD-3002', 20, 0), ('HYD-3010', 4, 0)], 'HT-20931');
    po(515, 240327, 3, '02', 2, [('PNE-3101', 6, 0), ('PNE-3102', 400, 100)]);
    po(516, 240330, 4, '02', 3, [('ELE-4001', 2000, 0), ('ELE-4002', 100, 0), ('ELE-4005', 2, 0), ('SEN-4101', 10, 0)], 'EC-7781');
    po(517, 240333, 5, '02', -3, [('PKG-6001', 80, 0), ('PKG-6002', 40, 0), ('PKG-6003', 500, 0)]);
    po(518, 240336, 0, '01', 5, [('SAF-7001', 200, 0), ('SAF-7002', 100, 0), ('LUB-8001', 96, 0)]);
  }

  PickLine _pickLine(int n, String code, String whs, double qty, {bool picked = false}) {
    final item = items[code]!;
    final candidates = stock
        .where((r) => r.itemCode == code && r.warehouseCode == whs && bins[r.binCode]!.type == BinType.storage)
        .toList();
    if (item.isSerial) {
      final byBin = <String, List<String>>{};
      for (final r in candidates) {
        byBin.putIfAbsent(r.binCode, () => []).add(r.serial!);
      }
      final best = byBin.entries.reduce((a, b) => a.value.length >= b.value.length ? a : b);
      final required = min(qty, best.value.length.toDouble());
      return PickLine(
        lineNum: n,
        itemCode: code,
        binCode: best.key,
        requiredQty: required,
        pickedQty: picked ? required : 0,
        serials: picked ? best.value.take(required.toInt()).toList() : const [],
      );
    }
    final best = candidates.reduce((a, b) => a.quantity >= b.quantity ? a : b);
    final required = min(qty, best.quantity);
    return PickLine(
      lineNum: n,
      itemCode: code,
      binCode: best.binCode,
      requiredQty: required,
      pickedQty: picked ? required : 0,
      batch: best.batch,
    );
  }

  void _seedPickLists() {
    void pl(int entry, int so, int customer, String whs, String shipTo, Priority prio, List<(String, double)> lines,
        {int pickedLines = 0, int? invoice}) {
      pickLists[entry] = PickList(
        absEntry: entry,
        salesOrderNum: so,
        reserveInvoiceNum: invoice,
        customer: seedCustomers[customer],
        shipTo: shipTo,
        pickDate: today,
        warehouseCode: whs,
        priority: prio,
        lines: [
          for (var i = 0; i < lines.length; i++)
            _pickLine(i, lines[i].$1, whs, lines[i].$2, picked: i < pickedLines),
        ],
      );
    }

    pl(8812, 10452, 0, '01', 'Werk 2 · Dachauer Str. 12, München', Priority.high,
        [('FAS-1001', 250), ('BRG-2001', 12), ('HYD-3001', 8), ('SEN-4102', 4), ('LUB-8001', 6)]);
    pl(8813, 10455, 1, '01', 'Gate 4 · Ipari Park, Győr', Priority.normal,
        [('ELE-4001', 300), ('ELE-4002', 10), ('PNE-3102', 50), ('HYD-3010', 1)], pickedLines: 2);
    pl(8814, 10458, 2, '02', 'Hafenstraße 81, Bremen', Priority.low, [('FAS-1003', 400), ('PKG-6003', 40), ('ELE-4001', 200)]);
    pl(8809, 10441, 3, '01', 'Plant 1 · Kálvária sgt. 5, Szeged', Priority.normal,
        [('SAF-7001', 40), ('SAF-7002', 10), ('PKG-6002', 4)], pickedLines: 3);
    pl(8810, 10444, 4, '01', 'Rheinuferstraße 7, Köln', Priority.high, [('ELE-4005', 1), ('DRV-5001', 1), ('DRV-5002', 8)],
        pickedLines: 3, invoice: 30018);
    pl(8811, 10447, 0, '02', 'Werk 1 · Landsberger Str. 300, München', Priority.normal,
        [('BRG-2010', 2), ('FAS-1003', 600)], pickedLines: 2);
  }

  void _seedTransferRequests() {
    void tr(int entry, int num, String from, String to, int dueOffset, String requester, String remarks,
        List<(String, double, double)> lines) {
      transferRequests[entry] = TransferRequest(
        docEntry: entry,
        docNum: num,
        fromWarehouse: from,
        toWarehouse: to,
        docDate: today.subtract(const Duration(days: 1)),
        dueDate: today.add(Duration(days: dueOffset)),
        requester: requester,
        remarks: remarks,
        lines: [
          for (var i = 0; i < lines.length; i++)
            TransferRequestLine(lineNum: i, itemCode: lines[i].$1, quantity: lines[i].$2, transferredQty: lines[i].$3),
        ],
      );
    }

    tr(701, 1201, '01', '02', 1, 'Anna Nagy', 'Replenish DC Budapest',
        [('BRG-2001', 24, 0), ('FAS-1002', 500, 0), ('ELE-4001', 300, 0)]);
    tr(702, 1202, '01', '04', 0, 'Gábor Kiss', 'Production line 3 supply',
        [('DRV-5002', 10, 0), ('LUB-8001', 12, 0), ('SAF-7001', 40, 0)]);
    tr(703, 1203, '02', '01', 3, 'Lukas Weber', 'Return surplus packaging', [('PKG-6003', 100, 40), ('PKG-6001', 20, 0)]);
    tr(698, 1198, '01', '03', -2, 'Lukas Weber', 'Supplier complaint – quality check', [('BRG-2002', 6, 6)]);
  }

  void _seedCountings() {
    InventoryCounting counting(int entry, int num, String whs, String zone, String title, int maxBins) {
      final selected = bins.values
          .where((b) => b.warehouseCode == whs && b.zone == zone && stockIn(whs, b.code).isNotEmpty)
          .map((b) => b.code)
          .take(maxBins)
          .toSet();
      final agg = <(String, String, String?), double>{};
      for (final r in stock) {
        if (!selected.contains(r.binCode)) continue;
        final key = (r.itemCode, r.binCode, r.batch);
        agg[key] = (agg[key] ?? 0) + r.quantity;
      }
      final keys = agg.keys.toList()..sort((a, b) => '${a.$2}${a.$1}'.compareTo('${b.$2}${b.$1}'));
      return InventoryCounting(
        docEntry: entry,
        docNum: num,
        warehouseCode: whs,
        title: title,
        countDate: today,
        lines: [
          for (var i = 0; i < keys.length; i++)
            CountLine(lineNum: i, itemCode: keys[i].$1, binCode: keys[i].$2, batch: keys[i].$3, expectedQty: agg[keys[i]]!),
        ],
      );
    }

    countings[801] = counting(801, 3101, '01', 'A', 'Cycle count – zone A', 8);
    countings[802] = counting(802, 3102, '02', 'B', 'Annual count – aisle B', 6);

    var c = counting(799, 3099, '01', 'C', 'Spot check – zone C', 5);
    final firstBins = c.bins.take(2).toSet();
    var varianceApplied = false;
    c = c.copyWith(
      countedBins: firstBins,
      lines: [
        for (final l in c.lines)
          if (firstBins.contains(l.binCode))
            l.copyWith(countedQty: () {
              if (!varianceApplied && l.expectedQty > 4) {
                varianceApplied = true;
                return l.expectedQty - 2;
              }
              return l.expectedQty;
            }())
          else
            l,
      ],
    );
    countings[799] = c;
  }

  void _seedActivities() {
    void act(int minutesAgo, SapObject o, int docNum, int lines, double qty, String summary, String user) {
      activities.add(ActivityEntry(
        id: 'act-${++_activitySeq}',
        object: o,
        docNum: docNum,
        timestamp: now.subtract(Duration(minutes: minutesAgo)),
        lineCount: lines,
        quantity: qty,
        summary: summary,
        user: user,
      ));
    }

    act(18, SapObject.goodsReceiptPo, 52310, 1, 40, 'Kugellager Schmidt AG', 'Lukas Weber');
    act(46, SapObject.stockTransfer, 74530, 1, 500, '01-RECV → 01-A-01-02', 'Lukas Weber');
    act(75, SapObject.pickList, 8811, 2, 602, 'Alpenland Maschinenbau GmbH', 'Anna Nagy');
    act(104, SapObject.goodsIssue, 63118, 3, 26, 'Production order 4471', 'Lukas Weber');
    act(131, SapObject.inventoryCounting, 3099, 2, 2, '01 · Spot check – zone C', 'Lukas Weber');
    act(166, SapObject.delivery, 88412, 4, 118, 'Hansa Fördertechnik GmbH', 'Anna Nagy');
    act(214, SapObject.goodsReceipt, 61204, 1, 12, 'Customer return RMA-2291', 'Lukas Weber');
    act(262, SapObject.transferRequest, 1203, 2, 150, '02 → 01', 'Lukas Weber');
  }
}
