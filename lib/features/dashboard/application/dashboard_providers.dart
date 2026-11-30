import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/models/documents.dart';
import '../../../shared/repositories/dashboard_repository.dart';
import '../../../shared/repositories/providers.dart';
import '../../../shared/state/data_providers.dart';

export '../../../shared/repositories/dashboard_repository.dart' show DashboardStats;

final dashboardStatsProvider = FutureProvider.autoDispose<DashboardStats>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.read(dashboardRepositoryProvider).summary();
});

final recentActivityProvider = FutureProvider.autoDispose<List<ActivityEntry>>((ref) {
  ref.watch(dataRevisionProvider);
  return ref.read(activityRepositoryProvider).recent(limit: 100);
});
