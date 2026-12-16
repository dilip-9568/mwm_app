import 'package:flutter/foundation.dart';

import '../../core/scanner/barcode_parser.dart';
import '../models/item.dart';
import '../models/location.dart';
import '../models/scan_resolution.dart';
import '../models/stock.dart';

enum StockFilter { all, lowStock, batch, serial }

enum StockSort { code, description, quantity }

@immutable
class ItemStockRow {
  const ItemStockRow({required this.item, required this.onHand, required this.warehouses});
  final Item item;
  final double onHand;

  /// Warehouses that hold stock of the item.
  final List<String> warehouses;

  bool get isLow => onHand < item.reorderLevel;
}

@immutable
class InventoryOverview {
  const InventoryOverview({
    required this.itemCount,
    required this.lowStockCount,
    required this.binCount,
    required this.occupiedBins,
    required this.unitsOnHand,
  });

  final int itemCount;
  final int lowStockCount;
  final int binCount;
  final int occupiedBins;
  final double unitsOnHand;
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

  /// Item master cache keyed by item code.
  Future<Map<String, Item>> itemCatalog();

  /// Parses and resolves a raw scan against master data.
  Future<ScanResolution> resolve(String raw, BarcodeParser parser);

  Future<List<StockRecord>> stockForItem(String itemCode);

  /// Batch master entries of a batch-managed item, earliest expiry first.
  /// Future implementation: Service Layer `BatchNumberDetails`.
  Future<List<BatchInfo>> batches(String itemCode);

  Future<List<StockRecord>> stockInLocation(String warehouseCode, [String? binCode]);

  Future<double> available(String itemCode, LocationRef location, {String? batch, String? serial});

  /// Item cost in a warehouse (OITW.AvgPrice; 0 when the item has no row
  /// there), the price the legacy backend put on Goods Receipt lines. Null
  /// when the company keeps no perpetual inventory (OADM.ContInvnt), where
  /// SAP needs no cost.
  Future<double?> warehouseCost(String itemCode, String warehouseCode);

  Future<List<ItemStockRow>> searchItems({
    String query = '',
    StockFilter filter = StockFilter.all,
    StockSort sort = StockSort.code,
    String? warehouseCode,
  });

  Future<ItemStockSummary> summary(String itemCode);

  Future<InventoryOverview> overview();
}
