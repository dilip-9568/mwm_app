import 'package:flutter/foundation.dart';

import '../../core/scanner/barcode_parser.dart';
import '../models/item.dart';
import '../models/location.dart';
import '../models/scan_resolution.dart';
import '../models/stock.dart';

enum StockFilter { all, lowStock, batch, serial }

enum StockSort { code, description, quantity }

/// Most items an item search returns; the screen asks to narrow it down.
const searchLimit = 50;

@immutable
class ItemStockRow {
  const ItemStockRow({required this.item, required this.onHand, required this.warehouses});
  final Item item;
  final double onHand;

  /// Warehouses that hold stock of the item.
  final List<String> warehouses;

  bool get isLow => onHand < item.reorderLevel;
}

/// Master data and stock queries.
///
/// Future implementation maps to `GET /api/products`, `/api/products/search`,
/// `/api/products/{barcode}/stock`, `/api/warehouse/stock`,
/// `/api/warehouses` and `/api/barcodes/{barcode}`.
abstract interface class InventoryRepository {
  Future<List<Warehouse>> warehouses();

  Future<List<BinLocation>> bins(String warehouseCode);

  /// Number of distinct items stored per bin of a warehouse.
  Future<Map<String, int>> binItemCounts(String warehouseCode);

  /// Item [code] from the item master, or null when it is no valid
  /// inventory item.
  Future<Item?> item(String code);

  /// Items of [codes], keyed by item code. The map is a live read-only view
  /// of every item known in the session, so items read later (e.g. by a
  /// scan) appear in it too.
  Future<Map<String, Item>> items(Iterable<String> codes);

  /// Items whose code, name, barcode or group contains [query], by item
  /// code, at most [searchLimit].
  Future<List<Item>> findItems(String query);

  /// Parses and resolves a raw scan against master data.
  Future<ScanResolution> resolve(String raw, BarcodeParser parser);

  Future<List<StockRecord>> stockForItem(String itemCode);

  /// Batch master entries of a batch-managed item, earliest expiry first.
  /// Future implementation: Service Layer `BatchNumberDetails`.
  Future<List<BatchInfo>> batches(String itemCode);

  Future<List<StockRecord>> stockInLocation(String warehouseCode, [String? binCode]);

  Future<double> available(String itemCode, LocationRef location, {String? batch, String? serial});

  /// What [location] holds of [itemCode], per batch or serial.
  Future<List<StockRecord>> itemStockAt(String itemCode, LocationRef location);

  /// Item cost in a warehouse (OITW.AvgPrice; 0 when the item has no row
  /// there), the price the legacy backend put on Goods Receipt lines. Null
  /// when the company keeps no perpetual inventory (OADM.ContInvnt), where
  /// SAP needs no cost.
  Future<double?> warehouseCost(String itemCode, String warehouseCode);

  /// At most [searchLimit] rows.
  Future<List<ItemStockRow>> searchItems({
    String query = '',
    StockFilter filter = StockFilter.all,
    StockSort sort = StockSort.code,
    String? warehouseCode,
  });

  Future<ItemStockSummary> summary(String itemCode);

  /// Items with a minimum stock whose stock is below it.
  Future<int> lowStockCount();
}
