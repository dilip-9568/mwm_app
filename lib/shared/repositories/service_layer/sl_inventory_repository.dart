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

  @override
  Future<List<Warehouse>> warehouses() async =>
      (await _session.master).warehouses.values.toList()..sort((a, b) => a.code.compareTo(b.code));

  /// A warehouse without bins has one pseudo bin named like the warehouse,
  /// so bin-based screens work unchanged. Postings ignore it.
  @override
  Future<List<BinLocation>> bins(String warehouseCode) async {
    final md = await _session.master;
    if (!md.binManaged(warehouseCode)) return [_wholeWarehouse(warehouseCode)];
    return md.bins.values.where((b) => b.warehouseCode == warehouseCode).toList()
      ..sort((a, b) => a.code.compareTo(b.code));
  }

  static BinLocation _wholeWarehouse(String code) => BinLocation(code: code, warehouseCode: code, zone: '');

  @override
  Future<Map<String, int>> binItemCounts(String warehouseCode) async {
    final rows = await _sl.sql(SlQueries.binItems, {'whs': warehouseCode});
    return {for (final r in rows) '${r['BinCode']}': (r['Items'] as num).toInt()};
  }

  @override
  Future<Map<String, Item>> itemCatalog() async => Map.unmodifiable((await _session.master).items);

  /// OADM.ContInvnt, read once per session.
  bool? _perpetual;

  @override
  Future<double?> warehouseCost(String itemCode, String warehouseCode) async {
    if (!(_perpetual ??= await _readPerpetual())) return null;
    // Not cached: the average cost moves with every receipt.
    final rows = await _sl.sql(SlQueries.itemCost, {'item': itemCode, 'whs': warehouseCode});
    return (rows.firstOrNull?['AvgPrice'] as num?)?.toDouble() ?? 0;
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
    final md = await _session.master;
    final parsed = parser.parse(raw);
    switch (parsed.format) {
      case BarcodeFormat.gtin:
        final item = md.itemByGtin(parsed.normalized);
        return ScanResolution(parsed: parsed, target: item == null ? ScanTarget.unknown : ScanTarget.item, item: item);
      case BarcodeFormat.sscc:
        // Pallets (NVE table) are not connected yet.
        return ScanResolution(parsed: parsed, target: ScanTarget.unknown);
      case BarcodeFormat.gs1:
        final gtin = parsed.gtin;
        final ident = parsed.itemCode;
        final item = (gtin == null ? null : md.itemByGtin(gtin)) ??
            (ident == null ? null : md.items[ident] ?? md.items[ident.toUpperCase()]);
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
                    : md.bins[whs.defaultBin],
          );
        }
        final bin = md.bins[code] ?? md.bins[code.toUpperCase()];
        if (bin != null) {
          return ScanResolution(parsed: parsed, target: ScanTarget.bin, bin: bin, warehouse: md.warehouses[bin.warehouseCode]);
        }
        final item = md.items[code] ?? md.items[code.toUpperCase()] ?? md.itemByGtin(code);
        if (item != null) return ScanResolution(parsed: parsed, target: ScanTarget.item, item: item);
        final live = await _binFromSap(md, code);
        if (live != null) {
          return live.active
              ? ScanResolution(parsed: parsed, target: ScanTarget.bin, bin: live.bin, warehouse: md.warehouses[live.bin.warehouseCode])
              : ScanResolution(parsed: parsed, target: ScanTarget.unknown, inactiveBin: true);
        }
        final hits = await _sl.sql(SlQueries.serial, {'serial': code});
        if (hits.isNotEmpty) {
          final itemCode = '${hits.first['ItemCode']}';
          return ScanResolution(
            parsed: parsed,
            target: ScanTarget.serial,
            item: md.items[itemCode],
            serialRecord: await _serialRecord(code, itemCode),
          );
        }
        return ScanResolution(parsed: parsed, target: ScanTarget.unknown);
    }
  }

  /// Looks [code] up in SAP when the bins loaded at sign-in lack it: it
  /// may have been added since (then it is kept for the session), or be
  /// inactive.
  Future<({BinLocation bin, bool active})?> _binFromSap(SlMasterData md, String code) async {
    final rows = await _sl.getAll('BinLocations', query: {
      r'$select': '${SlMasterData.binSelect},Inactive',
      r'$filter': "BinCode eq '${code.replaceAll("'", "''")}'",
    });
    final row = rows.firstOrNull;
    if (row == null) return null;
    final bin = SlMasterData.binFromRow(row);
    final active = row['Inactive'] != 'tYES';
    if (active) md.addBin((row['AbsEntry'] as num).toInt(), bin);
    return (bin: bin, active: active);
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
    final md = await _session.master;
    final rows = await stockRows(whs: warehouseCode, withDates: true);
    final bin = md.binManaged(warehouseCode) ? binCode : null;
    return rows.where((r) => bin == null || r.binCode == bin).toList()
      ..sort((a, b) => '${a.binCode}${a.itemCode}'.compareTo('${b.binCode}${b.itemCode}'));
  }

  @override
  Future<double> available(String itemCode, LocationRef location, {String? batch, String? serial}) async {
    final md = await _session.master;
    final bin = md.binManaged(location.warehouseCode) ? location.binCode : null;
    var sum = 0.0;
    for (final r in await stockRows(item: itemCode, whs: location.warehouseCode)) {
      if (bin != null && r.binCode != bin) continue;
      if (batch != null && r.batch != batch) continue;
      if (serial != null && r.serial != serial) continue;
      sum += r.quantity;
    }
    return sum;
  }

  @override
  Future<List<ItemStockRow>> searchItems({
    String query = '',
    StockFilter filter = StockFilter.all,
    StockSort sort = StockSort.code,
    String? warehouseCode,
  }) async {
    final md = await _session.master;
    final onHand = <String, double>{};
    final whsByItem = <String, Set<String>>{};
    for (final r in await _sl.sql(SlQueries.onHand, {'whs': warehouseCode ?? '%'})) {
      final item = '${r['ItemCode']}';
      onHand[item] = (onHand[item] ?? 0) + (r['OnHand'] as num).toDouble();
      whsByItem.putIfAbsent(item, () => {}).add('${r['WhsCode']}');
    }
    final q = query.trim().toLowerCase();
    final rows = <ItemStockRow>[];
    for (final item in md.items.values) {
      if (warehouseCode != null && !onHand.containsKey(item.code)) continue;
      if (q.isNotEmpty &&
          !item.code.toLowerCase().contains(q) &&
          !item.description.toLowerCase().contains(q) &&
          !item.group.toLowerCase().contains(q) &&
          !item.gtin.contains(q)) {
        continue;
      }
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
    return rows;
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

  @override
  Future<InventoryOverview> overview() async {
    final md = await _session.master;
    final results = await Future.wait([
      _sl.sql(SlQueries.onHand, {'whs': '%'}),
      _sl.sql(SlQueries.binItems, {'whs': '%'}),
    ]);
    final onHand = <String, double>{};
    for (final r in results[0]) {
      final item = '${r['ItemCode']}';
      onHand[item] = (onHand[item] ?? 0) + (r['OnHand'] as num).toDouble();
    }
    final low = md.items.values.where((i) => i.reorderLevel > 0 && (onHand[i.code] ?? 0) < i.reorderLevel).length;
    return InventoryOverview(
      itemCount: md.items.length,
      lowStockCount: low,
      binCount: md.bins.length,
      occupiedBins: results[1].length,
      unitsOnHand: onHand.values.fold(0, (s, v) => s + v),
    );
  }

  /// Stock rows for an item and/or warehouse, at bin level where the
  /// warehouse uses bins. [withDates] adds batch/serial expiry and receipt.
  Future<List<StockRecord>> stockRows({String? item, String? whs, bool withDates = false}) async {
    final md = await _session.master;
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
