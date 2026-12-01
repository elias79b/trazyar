import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/dashboard_repository.dart';
import '../domain/models/chart_point.dart';

final dashboardRepositoryProvider = Provider<DashboardRepository>(
  (ref) => DashboardRepository(),
);

final ownerDashboardSummaryProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
      return ref.read(dashboardRepositoryProvider).summary();
    });

final recentActivityProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  return ref.read(dashboardRepositoryProvider).recentActivities();
});

final latestUsersProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  return ref.read(dashboardRepositoryProvider).latestUsers();
});

final companiesGrowthProvider = FutureProvider<List<DashboardChartPoint>>((
  ref,
) async {
  return ref.read(dashboardRepositoryProvider).companiesGrowthByMonth();
});

final usersGrowthProvider = FutureProvider<List<DashboardChartPoint>>((
  ref,
) async {
  return ref.read(dashboardRepositoryProvider).usersGrowthByMonth();
});

final subscriptionsStatusProvider = FutureProvider<List<DashboardChartPoint>>((
  ref,
) async {
  return ref.read(dashboardRepositoryProvider).subscriptionsByStatus();
});
