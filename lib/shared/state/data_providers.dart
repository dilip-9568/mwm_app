import 'package:flutter/foundation.dart';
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

/// One item of the item master, read from SAP when first needed. Null
/// when SAP has no valid inventory item with that code.
final itemProvider = FutureProvider.autoDispose.family<Item?, String>(
  (ref, code) => ref.watch(inventoryRepositoryProvider).item(code),
);

/// Item master of the items a document or list shows, keyed by item code.
final itemsProvider = FutureProvider.autoDispose.family<Map<String, Item>, ItemCodes>(
  (ref, codes) => ref.watch(inventoryRepositoryProvider).items(codes.codes),
);

/// Item search in SAP (code, name, barcode or group).
final itemSearchProvider = FutureProvider.autoDispose.family<List<Item>, String>(
  (ref, query) => ref.watch(inventoryRepositoryProvider).findItems(query),
);

/// A set of item codes as a provider key (equal when the codes are).
@immutable
class ItemCodes {
  ItemCodes(Iterable<String> codes) : codes = ({...codes}.toList()..sort());
  final List<String> codes;

  @override
  bool operator ==(Object other) => other is ItemCodes && listEquals(other.codes, codes);

  @override
  int get hashCode => Object.hashAll(codes);
}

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
