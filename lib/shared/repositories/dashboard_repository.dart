import 'package:flutter/foundation.dart';

import '../models/documents.dart';
import 'document_repositories.dart';
import 'inventory_repository.dart';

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

/// All dashboard counters in one call (old API #38 `GET /api/dashboard/summary`).
abstract interface class DashboardRepository {
  Future<DashboardStats> summary();
}

/// Counts the documents the list repositories return. Used for demo data,
/// where reading the lists is cheap.
class ListDashboardRepository implements DashboardRepository {
  const ListDashboardRepository({
    required this.orders,
    required this.pickLists,
    required this.deliveries,
    required this.requests,
    required this.countings,
    required this.inventory,
  });

  final PurchaseOrderRepository orders;
  final PickListRepository pickLists;
  final DeliveryRepository deliveries;
  final TransferRequestRepository requests;
  final CountingRepository countings;
  final InventoryRepository inventory;

  @override
  Future<DashboardStats> summary() async {
    final results = await Future.wait([
      orders.openOrders(),
      pickLists.openPickLists(),
      deliveries.deliverable(),
      requests.requests(),
      countings.countings(),
      inventory.overview(),
    ]);
    final openOrders = results[0] as List<PurchaseOrder>;
    final picks = results[1] as List<PickList>;
    final today = DateTime.now();
    bool isToday(DateTime d) => d.year == today.year && d.month == today.month && d.day == today.day;
    return DashboardStats(
      openOrders: openOrders.length,
      ordersDueToday: openOrders.where((o) => isToday(o.dueDate) || o.dueDate.isBefore(today)).length,
      openPickLists: picks.length,
      highPriorityPicks: picks.where((p) => p.priority == Priority.high).length,
      deliverable: (results[2] as List<PickList>).length,
      openRequests: (results[3] as List<TransferRequest>).where((r) => r.status != RequestStatus.closed).length,
      openCounts: (results[4] as List<InventoryCounting>).where((c) => !c.completed).length,
      overview: results[5] as InventoryOverview,
    );
  }
}
