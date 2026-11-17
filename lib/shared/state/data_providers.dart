import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/item.dart';
import '../models/location.dart';
import '../models/stock.dart';
import '../repositories/providers.dart';

/// Incremented after every successful posting. Read models watch it so
/// lists and dashboards refresh automatically.
class DataRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final dataRevisionProvider = NotifierProvider<DataRevision, int>(DataRevision.new);

/// Item master cache (OITM subset) keyed by item code.
final itemCatalogProvider = FutureProvider<Map<String, Item>>(
  (ref) => ref.watch(inventoryRepositoryProvider).itemCatalog(),
);

final warehousesProvider = FutureProvider<List<Warehouse>>(
  (ref) => ref.watch(inventoryRepositoryProvider).warehouses(),
);

final warehouseMapProvider = Provider<Map<String, Warehouse>>((ref) {
  final list = ref.watch(warehousesProvider).value ?? const [];
  return {for (final w in list) w.code: w};
});

final binsProvider = FutureProvider.family<List<BinLocation>, String>(
  (ref, whs) => ref.watch(inventoryRepositoryProvider).bins(whs),
);

final binItemCountsProvider = FutureProvider.autoDispose.family<Map<String, int>, String>((ref, whs) {
  ref.watch(dataRevisionProvider);
  return ref.watch(inventoryRepositoryProvider).binItemCounts(whs);
});

/// All stock records (bins, batches, serials) of one item.
final itemStockProvider = FutureProvider.autoDispose.family<List<StockRecord>, String>((ref, code) {
  ref.watch(dataRevisionProvider);
  return ref.watch(inventoryRepositoryProvider).stockForItem(code);
});

final itemSummaryProvider = FutureProvider.autoDispose.family<ItemStockSummary, String>((ref, code) {
  ref.watch(dataRevisionProvider);
  return ref.watch(inventoryRepositoryProvider).summary(code);
});

/// Batch master entries of one item, earliest expiry first.
final itemBatchesProvider = FutureProvider.autoDispose.family<List<BatchInfo>, String>((ref, code) {
  ref.watch(dataRevisionProvider);
  return ref.watch(inventoryRepositoryProvider).batches(code);
});

/// Stock content of a warehouse or bin.
final locationStockProvider = FutureProvider.autoDispose.family<List<StockRecord>, LocationRef>((ref, loc) {
  ref.watch(dataRevisionProvider);
  return ref.watch(inventoryRepositoryProvider).stockInLocation(loc.warehouseCode, loc.binCode);
});
