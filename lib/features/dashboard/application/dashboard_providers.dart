import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/models/documents.dart';
import '../../../shared/repositories/inventory_repository.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/state/data_providers.dart';

@immutable
class DashboardStats {
  const DashboardStats({
    required this.openOrders,
    required this.ordersDueToday,
    required this.openPickLists,
    required this.highPriorityPicks,
    required this.deliverable,
    required this.openRequests,
    required this.openCounts,
    required this.overview,
  });

  final int openOrders;
  final int ordersDueToday;
  final int openPickLists;
  final int highPriorityPicks;
  final int deliverable;
  final int openRequests;
  final int openCounts;
  final InventoryOverview overview;
}

final dashboardStatsProvider = FutureProvider.autoDispose<DashboardStats>((ref) async {
  ref.watch(dataRevisionProvider);
  final results = await Future.wait([
    ref.read(purchaseOrderRepositoryProvider).openOrders(),
    ref.read(pickListRepositoryProvider).openPickLists(),
    ref.read(deliveryRepositoryProvider).deliverable(),
    ref.read(transferRequestRepositoryProvider).requests(),
    ref.read(countingRepositoryProvider).countings(),
    ref.read(inventoryRepositoryProvider).overview(),
  ]);
  final orders = results[0] as List<PurchaseOrder>;
  final picks = results[1] as List<PickList>;
  final today = DateTime.now();
  bool isToday(DateTime d) => d.year == today.year && d.month == today.month && d.day == today.day;
  return DashboardStats(
    openOrders: orders.length,
    ordersDueToday: orders.where((o) => isToday(o.dueDate) || o.dueDate.isBefore(today)).length,
    openPickLists: picks.length,
    highPriorityPicks: picks.where((p) => p.priority == Priority.high).length,
    deliverable: (results[2] as List<PickList>).length,
    openRequests: (results[3] as List<TransferRequest>).where((r) => r.status != RequestStatus.closed).length,
    openCounts: (results[4] as List<InventoryCounting>).where((c) => !c.completed).length,
    overview: results[5] as InventoryOverview,
  );
});

final recentActivityProvider = FutureProvider.autoDispose<List<ActivityEntry>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.read(activityRepositoryProvider).recent(limit: 100);
});
