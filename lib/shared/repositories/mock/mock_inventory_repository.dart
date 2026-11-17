import '../../../core/mock_data/mock_store.dart';
import '../../../core/scanner/barcode_parser.dart';
import '../../../core/utilities/simulated_latency.dart';
import '../../models/item.dart';
import '../../models/location.dart';
import '../../models/scan_resolution.dart';
import '../../models/stock.dart';
import '../inventory_repository.dart';

class MockInventoryRepository implements InventoryRepository {
  MockInventoryRepository(this._store);

  final MockStore _store;

  @override
  Future<List<Warehouse>> warehouses() => simulate(() => _store.warehouses.values.toList(), ms: 120);

  @override
  Future<List<BinLocation>> bins(String warehouseCode) => simulate(
        () => _store.bins.values.where((b) => b.warehouseCode == warehouseCode).toList()
          ..sort((a, b) => a.code.compareTo(b.code)),
        ms: 160,
      );

  @override
  Future<Map<String, int>> binItemCounts(String warehouseCode) => simulate(() {
        final out = <String, Set<String>>{};
        for (final r in _store.stockIn(warehouseCode)) {
          out.putIfAbsent(r.binCode, () => {}).add(r.itemCode);
        }
        return out.map((k, v) => MapEntry(k, v.length));
      }, ms: 120);

  @override
  Future<Map<String, Item>> itemCatalog() => simulate(() => Map.unmodifiable(_store.items), ms: 150);

  @override
  Future<ScanResolution> resolve(String raw, BarcodeParser parser) => simulate(() {
        final parsed = parser.parse(raw);
        switch (parsed.format) {
          case BarcodeFormat.gtin:
            final item = _store.itemByGtin(parsed.normalized);
            return ScanResolution(parsed: parsed, target: item == null ? ScanTarget.unknown : ScanTarget.item, item: item);
          case BarcodeFormat.sscc:
            final pallet = _store.pallets[parsed.sscc];
            return ScanResolution(
                parsed: parsed, target: pallet == null ? ScanTarget.unknown : ScanTarget.pallet, pallet: pallet);
          case BarcodeFormat.gs1:
            final sscc = parsed.sscc;
            if (sscc != null && _store.pallets.containsKey(sscc)) {
              return ScanResolution(parsed: parsed, target: ScanTarget.pallet, pallet: _store.pallets[sscc]);
            }
            final gtin = parsed.gtin;
            // GTIN first, then the legacy AI 240 (+ AI 91 container) item code.
            final ident = parsed.itemCode;
            final item = (gtin == null ? null : _store.itemByGtin(gtin)) ??
                (ident == null
                    ? null
                    : _store.items[ident] ??
                        _store.items[ident.toUpperCase()] ??
                        // Real label, item not in the demo data: add it like
                        // the server lookup would, so the scan is booked.
                        _store.registerLabelItem(
                          code: ident,
                          ident: parsed.itemIdent!,
                          container: parsed.container,
                          hasBatch: parsed.batch != null,
                          hasSerial: parsed.serial != null,
                          byWeight: parsed.elements.any((e) => e.ai.startsWith('310')),
                        ));
            final serialRecord = parsed.serial == null ? null : _store.recordForSerial(parsed.serial!);
            return ScanResolution(
              parsed: parsed,
              target: item == null ? ScanTarget.unknown : ScanTarget.item,
              item: item,
              serialRecord: serialRecord,
            );
          case BarcodeFormat.plain:
            final code = parsed.normalized.toUpperCase();
            final whs = _store.warehouses[code];
            if (whs != null) {
              return ScanResolution(
                parsed: parsed,
                target: ScanTarget.warehouse,
                warehouse: whs,
                defaultBin: _store.bins[whs.defaultBin],
              );
            }
            final bin = _store.bins[code];
            if (bin != null) {
              return ScanResolution(
                parsed: parsed,
                target: ScanTarget.bin,
                bin: bin,
                warehouse: _store.warehouses[bin.warehouseCode],
              );
            }
            final item = _store.items[code];
            if (item != null) return ScanResolution(parsed: parsed, target: ScanTarget.item, item: item);
            final serialRecord = _store.recordForSerial(code);
            if (serialRecord != null) {
              return ScanResolution(
                parsed: parsed,
                target: ScanTarget.serial,
                item: _store.items[serialRecord.itemCode],
                serialRecord: serialRecord,
              );
            }
            return ScanResolution(parsed: parsed, target: ScanTarget.unknown);
        }
      }, ms: 180);

  @override
  Future<List<StockRecord>> stockForItem(String itemCode) => simulate(
        () => _store.stockFor(itemCode).toList()
          ..sort((a, b) => '${a.binCode}${a.batch ?? ''}${a.serial ?? ''}'
              .compareTo('${b.binCode}${b.batch ?? ''}${b.serial ?? ''}')),
        ms: 260,
      );

  @override
  Future<List<BatchInfo>> batches(String itemCode) => simulate(() {
        final byBatch = <String, BatchInfo>{};
        for (final r in _store.stockFor(itemCode)) {
          final b = r.batch;
          if (b == null) continue;
          final prev = byBatch[b];
          DateTime? earliest(DateTime? x, DateTime? y) => x == null ? y : (y == null || x.isBefore(y) ? x : y);
          byBatch[b] = BatchInfo(
            itemCode: itemCode,
            batch: b,
            onHand: (prev?.onHand ?? 0) + r.quantity,
            expiry: earliest(prev?.expiry, r.expiry),
            admissionDate: earliest(prev?.admissionDate, r.receivedOn),
          );
        }
        return byBatch.values.toList()
          ..sort((a, b) {
            final e = (a.expiry ?? DateTime(2100)).compareTo(b.expiry ?? DateTime(2100));
            return e != 0 ? e : a.batch.compareTo(b.batch);
          });
      }, ms: 220);

  @override
  Future<List<StockRecord>> stockInLocation(String warehouseCode, [String? binCode]) => simulate(
        () => _store.stockIn(warehouseCode, binCode).toList()
          ..sort((a, b) => '${a.binCode}${a.itemCode}'.compareTo('${b.binCode}${b.itemCode}')),
        ms: 220,
      );

  @override
  Future<double> available(String itemCode, LocationRef location, {String? batch, String? serial}) => simulate(
        () => _store.available(itemCode, location.warehouseCode,
            bin: location.binCode, batch: batch, serial: serial),
        ms: 60,
      );

  @override
  Future<List<ItemStockRow>> searchItems({
    String query = '',
    StockFilter filter = StockFilter.all,
    StockSort sort = StockSort.code,
    String? warehouseCode,
  }) =>
      simulate(() {
        final onHand = <String, double>{};
        final whsByItem = <String, Set<String>>{};
        for (final r in _store.stock) {
          if (r.quantity <= 0) continue;
          if (warehouseCode != null && r.warehouseCode != warehouseCode) continue;
          onHand[r.itemCode] = (onHand[r.itemCode] ?? 0) + r.quantity;
          whsByItem.putIfAbsent(r.itemCode, () => {}).add(r.warehouseCode);
        }
        final q = query.trim().toLowerCase();
        final rows = <ItemStockRow>[];
        for (final item in _store.items.values) {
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
      }, ms: 280);

  @override
  Future<ItemStockSummary> summary(String itemCode) => simulate(() {
        final byWhs = <String, double>{};
        for (final r in _store.stockFor(itemCode)) {
          byWhs[r.warehouseCode] = (byWhs[r.warehouseCode] ?? 0) + r.quantity;
        }
        return ItemStockSummary(
          itemCode: itemCode,
          onHand: _store.onHand(itemCode),
          committed: _store.committed(itemCode),
          byWarehouse: byWhs,
        );
      }, ms: 200);

  @override
  Future<InventoryOverview> overview() => simulate(() {
        final occupied = <String>{};
        var units = 0.0;
        for (final r in _store.stock) {
          if (r.quantity <= 0) continue;
          occupied.add(r.binCode);
          units += r.quantity;
        }
        final low = _store.items.values.where((i) => _store.onHand(i.code) < i.reorderLevel).length;
        return InventoryOverview(
          itemCount: _store.items.length,
          lowStockCount: low,
          binCount: _store.bins.length,
          occupiedBins: occupied.length,
          unitsOnHand: units,
        );
      }, ms: 300);
}
