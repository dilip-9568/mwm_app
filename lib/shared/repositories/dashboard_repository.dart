import 'package:flutter/foundation.dart';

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
    required this.lowStockCount,
  });

  final int openOrders;
  final int ordersDueToday;
  final int openPickLists;
  final int highPriorityPicks;
  final int deliverable;
  final int openRequests;
  final int openCounts;
  /// Items below their minimum stock.
  final int lowStockCount;
}

/// All dashboard counters in one call (old API #38 `GET /api/dashboard/summary`).
abstract interface class DashboardRepository {
  Future<DashboardStats> summary();
}
