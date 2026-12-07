import 'package:shamsi_date/shamsi_date.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/domain/fiscal_chart_label.dart';
import '../domain/models/chart_point.dart';

class DashboardRepository {
  DashboardRepository() : _client = Supabase.instance.client;

  final SupabaseClient _client;

  Future<Map<String, dynamic>> summary() async {
    return _client.rpc<Map<String, dynamic>>('owner_dashboard_summary');
  }

  Future<List<Map<String, dynamic>>> recentActivities() async {
    try {
      final data = await _client
          .from('activity_logs')
          .select()
          .order('created_at', ascending: false)
          .limit(10);

      return (data as List).cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> latestUsers() async {
    try {
      final data = await _client
          .from('users')
          .select()
          .order('created_at', ascending: false)
          .limit(10);

      return (data as List).cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }

  Future<List<DashboardChartPoint>> companiesGrowthByMonth() =>
      _growthByMonth('companies');

  Future<List<DashboardChartPoint>> usersGrowthByMonth() =>
      _growthByMonth('users');

  Future<List<DashboardChartPoint>> subscriptionsByStatus() async {
    final rows = await _client.from('subscriptions').select('status');
    const statuses = {
      'active': 'فعال',
      'trial': 'آزمایشی',
      'expired': 'منقضی',
      'cancelled': 'لغوشده',
    };
    return [
      for (final entry in statuses.entries)
        DashboardChartPoint(
          entry.value,
          rows.where((row) => row['status'] == entry.key).length.toDouble(),
        ),
    ];
  }

  Future<List<DashboardChartPoint>> _growthByMonth(String table) async {
    final year = Jalali.now().year;
    final start = Jalali(year, 1, 1).toDateTime().toUtc().toIso8601String();
    final end = Jalali(year + 1, 1, 1).toDateTime().toUtc().toIso8601String();
    final rows = await _client
        .from(table)
        .select('created_at')
        .gte('created_at', start)
        .lt('created_at', end);
    final counts = List<double>.filled(12, 0);
    // نام و مرز ماه‌ها هر دو از تقویم شمسی گرفته می‌شوند.
    for (final row in rows) {
      final date = DateTime.tryParse(row['created_at']?.toString() ?? '');
      if (date == null) continue;
      final month = Jalali.fromDateTime(date.toLocal());
      if (month.year == year) counts[month.month - 1]++;
    }
    return List.generate(
      12,
      (index) => DashboardChartPoint(
        fiscalChartLabel(year, index + 1),
        counts[index],
      ),
    );
  }
}
