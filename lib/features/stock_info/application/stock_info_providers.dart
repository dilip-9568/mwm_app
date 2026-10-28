import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/repositories/inventory_repository.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/state/data_providers.dart';

@immutable
class StockQuery {
  const StockQuery({this.text = '', this.filter = StockFilter.all, this.sort = StockSort.code, this.warehouse});
  final String text;
  final StockFilter filter;
  final StockSort sort;
  final String? warehouse;

  StockQuery copyWith({String? text, StockFilter? filter, StockSort? sort, String? warehouse, bool allWarehouses = false}) =>
      StockQuery(
        text: text ?? this.text,
        filter: filter ?? this.filter,
        sort: sort ?? this.sort,
        warehouse: allWarehouses ? null : (warehouse ?? this.warehouse),
      );

  @override
  bool operator ==(Object other) =>
      other is StockQuery &&
      other.text == text &&
      other.filter == filter &&
      other.sort == sort &&
      other.warehouse == warehouse;

  @override
  int get hashCode => Object.hash(text, filter, sort, warehouse);
}

final stockSearchProvider = FutureProvider.autoDispose.family<List<ItemStockRow>, StockQuery>((ref, q) {
  ref.watch(dataRevisionProvider);
  return ref.watch(inventoryRepositoryProvider).searchItems(
        query: q.text,
        filter: q.filter,
        sort: q.sort,
        warehouseCode: q.warehouse,
      );
});
