import '../../../core/scanner/barcode_parser.dart';
import '../../models/item.dart';
import '../../models/location.dart';
import '../../models/scan_resolution.dart';
import '../../models/stock.dart';
import '../inventory_repository.dart';
import 'service_layer_client.dart';
import 'sl_queries.dart';
import 'sl_session.dart';

/// Master data and stock from SAP Business One Service Layer.
///
/// Bin, batch and serial stock come from the saved queries in [SlQueries].
/// In warehouses without bins, stock rows use the warehouse code as bin
/// code, and bin codes passed in are ignored.
class SlInventoryRepository implements InventoryRepository {
  SlInventoryRepository(this._session);

  final SlSession _session;
  ServiceLayerClient get _sl => _session.client;

  SlMasterData get _md => _session.master;

  @override
  Future<List<Warehouse>> warehouses() async => _md.warehouses.values.toList()..sort((a, b) => a.code.compareTo(b.code));

  /// A warehouse without bins has one pseudo bin named like the warehouse,
  /// so bin-based screens work unchanged. Postings ignore it.
  @override
  Future<List<BinLocation>> bins(String warehouseCode) async {
    if (!_md.binManaged(warehouseCode)) return [_wholeWarehouse(warehouseCode)];
    return [...await _md.binsIn(warehouseCode)]..sort((a, b) => a.code.compareTo(b.code));
  }

  static BinLocation _wholeWarehouse(String code) => BinLocation(code: code, warehouseCode: code, zone: '');

  @override
  Future<Map<String, int>> binItemCounts(String warehouseCode) async {
    final rows = await _sl.sql(SlQueries.binItems, {'whs': warehouseCode});
    return {for (final r in rows) '${r['BinCode']}': (r['Items'] as num).toInt()};
  }

  @override
  Future<Item?> item(String code) => _md.item(code);

  @override
  Future<Map<String, Item>> items(Iterable<String> codes) async {
    await _md.loadItems(codes);
    return _md.items;
  }

  @override
  Future<List<Item>> findItems(String query) => _md.search(text: query, top: searchLimit);

  /// OADM.ContInvnt, read once per session.
  bool? _perpetual;

  /// False once SAP refused the cost query: the user lacks the
  /// "Service Layer SQL Query" authorization.
  bool _costByQuery = true;

  @override
  Future<double?> warehouseCost(String itemCode, String warehouseCode) async {
    if (!(_perpetual ??= await _readPerpetual())) return null;
    // Not cached: the average cost moves with every receipt.
    if (_costByQuery) {
      try {
        final rows = await _sl.sql(SlQueries.itemCost, {'item': itemCode, 'whs': warehouseCode});
        return (rows.firstOrNull?['AvgPrice'] as num?)?.toDouble() ?? 0;
      } on SapException catch (e) {
        if (!e.notPermitted) rethrow;
        _costByQuery = false;
      }
    }
    // The same OITW.AvgPrice, from the item record the user may read
    // (checked 2026-12-18: equal to the query's AvgPrice), at the price of
    // a larger reply.
    final row = await _sl.get("Items('${itemCode.replaceAll("'", "''")}')",
        query: {r'$select': 'ItemWarehouseInfoCollection'});
    final whs = ((row['ItemWarehouseInfoCollection'] as List?) ?? const []).cast<Json>();
    final w = whs.where((w) => w['WarehouseCode'] == warehouseCode).firstOrNull;
    return (w?['StandardAveragePrice'] as num?)?.toDouble() ?? 0;
  }

  /// A server that refuses the OADM query is taken as perpetual, so the
  /// check still runs (the client's companies are).
  Future<bool> _readPerpetual() async {
    try {
      final rows = await _sl.sql(SlQueries.perpetual, const {});
      return rows.isEmpty || '${rows.first['ContInvnt']}'.toUpperCase() != 'N';
    } on SapException catch (e) {
      if (e.unreachable) rethrow;
      return true;
    }
  }

  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) async {
    final md = _md;
    final parsed = parser.parse(raw);
    switch (parsed.format) {
      case BarcodeFormat.gtin:
        final item = await md.itemByBarcode(parsed.normalized);
        return ScanResolution(parsed: parsed, target: item == null ? ScanTarget.unknown : ScanTarget.item, item: item);
      case BarcodeFormat.sscc:
        return await _palletFromNve(md, parsed, '00${parsed.sscc}') ??
            ScanResolution(parsed: parsed, target: ScanTarget.unknown);
      case BarcodeFormat.gs1:
        final gtin = parsed.gtin;
        final ident = parsed.itemCode;
        final item = (gtin == null ? null : await md.itemByBarcode(gtin)) ?? (ident == null ? null : await md.item(ident));
        final serialRecord = parsed.serial == null || item == null ? null : await _serialRecord(parsed.serial!, item.code);
        return ScanResolution(
          parsed: parsed,
          target: item == null ? ScanTarget.unknown : ScanTarget.item,
          item: item,
          serialRecord: serialRecord,
        );
      case BarcodeFormat.plain:
        final code = parsed.normalized;
        final whs = md.warehouses[code] ?? md.warehouses[code.toUpperCase()];
        if (whs != null) {
          return ScanResolution(
            parsed: parsed,
            target: ScanTarget.warehouse,
            warehouse: whs,
            defaultBin: !whs.binManaged
                ? _wholeWarehouse(whs.code)
                : whs.defaultBin == null
                    ? null
                    : md.knownBin(whs.defaultBin!),
          );
        }
        ScanResolution binScan(BinLocation bin) =>
            ScanResolution(parsed: parsed, target: ScanTarget.bin, bin: bin, warehouse: md.warehouses[bin.warehouseCode]);
        ScanResolution itemScan(Item item) => ScanResolution(parsed: parsed, target: ScanTarget.item, item: item);
        // A bin or item scanned before answers without a request.
        if (md.knownBin(code) case final bin?) return binScan(bin);
        if (md.knownItem(code) case final item?) return itemScan(item);
        final live = await md.bin(code);
        if (live != null) {
          return live.active ? binScan(live.bin) : ScanResolution(parsed: parsed, target: ScanTarget.unknown, inactiveBin: true);
        }
        if ((await md.item(code) ?? await md.itemByBarcode(code)) case final item?) return itemScan(item);
        final hits = await _sl.sql(SlQueries.serial, {'serial': code});
        if (hits.isNotEmpty) {
          final itemCode = '${hits.first['ItemCode']}';
          return ScanResolution(
            parsed: parsed,
            target: ScanTarget.serial,
            item: await md.item(itemCode),
            serialRecord: await _serialRecord(code, itemCode),
          );
        }
        // Hubergroup's own NVE structures may carry letters (`004HU1329…`,
        // NVE table spec v2.1), so they are not read as GS1.
        if (_nveLike.hasMatch(code)) {
          final pallet = await _palletFromNve(md, parsed, code.toUpperCase());
          if (pallet != null) return pallet;
        }
        // Nothing has this code. Service Layer was seen to answer with no rows
        // for a bin it found before and after (client's log, 2026-12-28), so it
        // is asked once more before the scan is refused.
        if (await md.bin(code) case final again?) {
          return again.active ? binScan(again.bin) : ScanResolution(parsed: parsed, target: ScanTarget.unknown, inactiveBin: true);
        }
        return ScanResolution(parsed: parsed, target: ScanTarget.unknown);
    }
  }

  static final _nveLike = RegExp(r'^00[0-9A-Za-z]{18}$');

  /// Pallet (TP) or box (SP) [code] from the NVE user table
  /// `@VPS_CIT_EWM_NVE` (legacy CIT_EWS `GetNves` + `ScannerBase.GetNveCode`):
  /// the rows whose parent is [code], else those whose child is. Null when
  /// the table lists neither, or the company has no such table.
  ///
  /// [code] has its AI `00` (20 characters), as most rows store it; some
  /// rows (about 4 % in SBODEMO, 2026-12-17) hold the bare 18-digit SSCC,
  /// so both forms are looked up.
  Future<ScanResolution?> _palletFromNve(SlMasterData md, ParsedBarcode parsed, String code) async {
    final forms = {code, if (code.length == 20 && code.startsWith('00')) code.substring(2)};
    final List<Json> rows;
    try {
      final filter = [
        for (final f in forms) ...["U_VPS_PARENT eq '${f.replaceAll("'", "''")}'", "U_VPS_CHILD eq '${f.replaceAll("'", "''")}'"],
      ].join(' or ');
      rows = await _sl.getAll(nveTable, query: {r'$filter': filter});
    } on SapException catch (e) {
      if (e.unreachable) rethrow;
      return null;
    }
    String? text(Object? v) => v == null || '$v'.trim().isEmpty ? null : '$v'.trim();
    final asPallet = rows.where((r) => forms.contains(text(r['U_VPS_PARENT']))).toList();
    final hit = asPallet.isNotEmpty ? asPallet : rows.where((r) => forms.contains(text(r['U_VPS_CHILD']))).toList();
    if (hit.isEmpty) return null;
    final contents = <ScanResolution>[];
    final lines = <PalletLine>[];
    await md.loadItems(hit.map((r) => text(r['U_VPS_ITEMCODE']) ?? ''));
    for (final r in hit) {
      final itemCode = text(r['U_VPS_ITEMCODE']) ?? '';
      final item = md.knownItem(itemCode);
      // One column holds the batch or the serial, by the item's management.
      final bos = text(r['U_VPS_BOS']);
      final serial = item?.isSerial ?? false;
      final line = PalletLine(
        itemCode: item?.code ?? itemCode,
        quantity: _nveQty(r['U_VPS_QTY']),
        box: text(r['U_VPS_CHILD']),
        batch: serial ? null : bos,
        serial: serial ? bos : null,
        expiry: _nveExpiry(r),
      );
      lines.add(line);
      contents.add(ScanResolution.palletLine(parsed: parsed, item: item, palletLine: line));
    }
    return ScanResolution(
      parsed: parsed,
      target: ScanTarget.pallet,
      pallet: Pallet(sscc: code, lines: lines, isPallet: asPallet.isNotEmpty),
      contents: contents,
    );
  }

  /// Service Layer entity set of the NVE user table.
  static const nveTable = 'U_VPS_CIT_EWM_NVE';

  static double _nveQty(Object? v) =>
      v is num ? v.toDouble() : double.tryParse('${v ?? ''}'.trim().replaceAll(',', '.')) ?? 0;

  /// The expiry column ("Expiration date" in the spec) is `U_ExpDate` in
  /// SBODEMO; any `U_…EXP…` column is taken.
  static DateTime? _nveExpiry(Json row) {
    for (final e in row.entries) {
      if (e.key.startsWith('U_') && e.key.toUpperCase().contains('EXP') && e.value != null) {
        return DateTime.tryParse('${e.value}');
      }
    }
    return null;
  }

  Future<StockRecord?> _serialRecord(String serial, String itemCode) async =>
      (await stockRows(item: itemCode)).where((r) => r.serial == serial).firstOrNull;

  @override
  Future<List<StockRecord>> stockForItem(String itemCode) async => (await stockRows(item: itemCode, withDates: true))
    ..sort((a, b) => '${a.warehouseCode}${a.binCode}${a.batch ?? ''}${a.serial ?? ''}'
        .compareTo('${b.warehouseCode}${b.binCode}${b.batch ?? ''}${b.serial ?? ''}'));

  @override
  Future<List<BatchInfo>> batches(String itemCode) async {
    final byBatch = <String, BatchInfo>{};
    for (final r in await stockRows(item: itemCode, withDates: true)) {
      final b = r.batch;
      if (b == null) continue;
      final prev = byBatch[b];
      byBatch[b] = BatchInfo(
        itemCode: itemCode,
        batch: b,
        onHand: (prev?.onHand ?? 0) + r.quantity,
        expiry: r.expiry,
        admissionDate: r.receivedOn,
      );
    }
    return byBatch.values.toList()
      ..sort((a, b) {
        final e = (a.expiry ?? DateTime(2100)).compareTo(b.expiry ?? DateTime(2100));
        return e != 0 ? e : a.batch.compareTo(b.batch);
      });
  }

  @override
  Future<List<StockRecord>> stockInLocation(String warehouseCode, [String? binCode]) async {
    final rows = await stockRows(whs: warehouseCode, withDates: true);
    final bin = _md.binManaged(warehouseCode) ? binCode : null;
    return rows.where((r) => bin == null || r.binCode == bin).toList()
      ..sort((a, b) => '${a.binCode}${a.itemCode}'.compareTo('${b.binCode}${b.itemCode}'));
  }

  @override
  Future<List<StockRecord>> itemStockAt(String itemCode, LocationRef location) async {
    final bin = _md.binManaged(location.warehouseCode) ? location.binCode : null;
    return [
      for (final r in await stockRows(item: itemCode, whs: location.warehouseCode))
        if (bin == null || r.binCode == bin) r,
    ];
  }

  @override
  Future<double> available(String itemCode, LocationRef location, {String? batch, String? serial}) async {
    var sum = 0.0;
    for (final r in await itemStockAt(itemCode, location)) {
      if (batch != null && r.batch != batch) continue;
      if (serial != null && r.serial != serial) continue;
      sum += r.quantity;
    }
    return sum;
  }

  /// The item master is searched in SAP (code, name, barcode or group,
  /// with the management and minimum-stock filters), never copied whole.
  /// With a warehouse, the candidates are the items it holds.
  @override
  Future<List<ItemStockRow>> searchItems({
    String query = '',
    StockFilter filter = StockFilter.all,
    StockSort sort = StockSort.code,
    String? warehouseCode,
  }) async {
    final onHand = <String, double>{};
    final whsByItem = <String, Set<String>>{};
    for (final r in await _sl.sql(SlQueries.onHand, {'whs': warehouseCode ?? '%'})) {
      final item = '${r['ItemCode']}';
      onHand[item] = (onHand[item] ?? 0) + (r['OnHand'] as num).toDouble();
      whsByItem.putIfAbsent(item, () => {}).add('${r['WhsCode']}');
    }
    final List<Item> candidates;
    if (warehouseCode != null) {
      final q = query.trim().toLowerCase();
      // With no search text only the first page of items is read.
      final codes = q.isEmpty ? (onHand.keys.toList()..sort()).take(searchLimit) : onHand.keys;
      await _md.loadItems(codes);
      candidates = [
        for (final code in codes)
          if (_md.knownItem(code) case final item?)
            if (q.isEmpty ||
                item.code.toLowerCase().contains(q) ||
                item.description.toLowerCase().contains(q) ||
                item.group.toLowerCase().contains(q) ||
                item.gtin.contains(q))
              item,
      ];
    } else {
      candidates = await _md.search(
        text: query,
        filter: switch (filter) {
          StockFilter.all => null,
          StockFilter.lowStock => 'MinInventory gt 0',
          StockFilter.batch => "ManageBatchNumbers eq 'tYES'",
          StockFilter.serial => "ManageSerialNumbers eq 'tYES'",
        },
        orderBy: sort == StockSort.description ? 'ItemName' : 'ItemCode',
        top: searchLimit,
      );
    }
    final rows = <ItemStockRow>[];
    for (final item in candidates) {
      final row = ItemStockRow(
        item: item,
        onHand: onHand[item.code] ?? 0,
        warehouses: (whsByItem[item.code]?.toList() ?? [])..sort(),
      );
      final keep = switch (filter) {
        StockFilter.all => true,
        StockFilter.lowStock => row.isLow,
        StockFilter.batch => item.isBatch,
        StockFilter.serial => item.isSerial,
      };
      if (keep) rows.add(row);
    }
    rows.sort((a, b) => switch (sort) {
          StockSort.code => a.item.code.compareTo(b.item.code),
          StockSort.description => a.item.description.compareTo(b.item.description),
          StockSort.quantity => b.onHand.compareTo(a.onHand),
        });
    return rows.take(searchLimit).toList();
  }

  @override
  Future<ItemStockSummary> summary(String itemCode) async {
    final j = await _sl.get("Items('${_esc(itemCode)}')", query: {r'$select': 'ItemWarehouseInfoCollection'});
    final byWhs = <String, double>{};
    var onHand = 0.0;
    var committed = 0.0;
    for (final w in ((j['ItemWarehouseInfoCollection'] as List?) ?? const []).cast<Json>()) {
      final qty = (w['InStock'] as num?)?.toDouble() ?? 0;
      onHand += qty;
      committed += (w['Committed'] as num?)?.toDouble() ?? 0;
      if (qty > 0) byWhs['${w['WarehouseCode']}'] = qty;
    }
    return ItemStockSummary(itemCode: itemCode, onHand: onHand, committed: committed, byWarehouse: byWhs);
  }

  /// Only items with a minimum stock are read, with their total stock.
  @override
  Future<int> lowStockCount() async {
    final rows = await _sl.getAll('Items', query: {
      r'$select': 'ItemCode,MinInventory,QuantityOnStock',
      r'$filter': 'MinInventory gt 0 and ${SlMasterData.stockItemFilter}',
    });
    return rows.where((r) => _num(r['QuantityOnStock']) < _num(r['MinInventory'])).length;
  }

  static double _num(Object? v) => (v as num?)?.toDouble() ?? 0;

  /// Stock rows for an item and/or warehouse, at bin level where the
  /// warehouse uses bins. [withDates] adds batch/serial expiry and receipt.
  Future<List<StockRecord>> stockRows({String? item, String? whs, bool withDates = false}) async {
    final md = _md;
    final rows = await _sl.sql(SlQueries.stock, {'item': item ?? '%', 'whs': whs ?? '%'});
    final dates = withDates && item != null ? await lotDates(item) : const <String, ({DateTime? expiry, DateTime? inDate})>{};
    final out = <StockRecord>[];
    for (final r in rows) {
      final warehouse = '${r['WhsCode']}';
      final binLevel = r['Lvl'] == 'B';
      if (binLevel != md.binManaged(warehouse)) continue;
      final batch = _blank(r['Batch']);
      final serial = _blank(r['Serial']);
      final itemCode = '${r['ItemCode']}';
      final d = dates['$itemCode|${batch ?? serial ?? ''}'];
      out.add(StockRecord(
        itemCode: itemCode,
        warehouseCode: warehouse,
        binCode: binLevel ? '${r['BinCode']}' : warehouse,
        quantity: (r['Qty'] as num).toDouble(),
        batch: batch,
        serial: serial,
        expiry: d?.expiry,
        receivedOn: d?.inDate,
      ));
    }
    return out;
  }

  /// System number (OSRN.SysNumber) per serial number of [itemCode].
  Future<Map<String, int>> serialSysNumbers(String itemCode) async => {
        for (final r in await _sl.sql(SlQueries.serialNumbers, {'item': itemCode}))
          '${r['DistNumber']}': (r['SysNumber'] as num).toInt(),
      };

  /// Expiry and admission date per `item|batch-or-serial`.
  Future<Map<String, ({DateTime? expiry, DateTime? inDate})>> lotDates(String itemCode) async => {
        for (final r in await _sl.sql(SlQueries.lots, {'item': itemCode}))
          '${r['ItemCode']}|${r['DistNumber']}': (expiry: parseSapDate(r['ExpDate']), inDate: parseSapDate(r['InDate'])),
      };

  static String? _blank(Object? v) {
    final s = v?.toString().trim() ?? '';
    return s.isEmpty ? null : s;
  }
}

String _esc(String key) => key.replaceAll("'", "''");

/// Parses Service Layer dates: `yyyy-MM-dd` (entities) or `yyyyMMdd` (queries).
DateTime? parseSapDate(Object? v) {
  final s = v?.toString().trim() ?? '';
  if (s.isEmpty) return null;
  if (RegExp(r'^\d{8}$').hasMatch(s)) {
    return DateTime(int.parse(s.substring(0, 4)), int.parse(s.substring(4, 6)), int.parse(s.substring(6, 8)));
  }
  final d = DateTime.tryParse(s);
  return d == null ? null : DateTime(d.year, d.month, d.day);
}
