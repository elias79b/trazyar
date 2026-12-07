import 'package:shamsi_date/shamsi_date.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/domain/fiscal_chart_label.dart';

import '../domain/models/chart_point.dart';
import '../domain/models/report_summary_model.dart';

class ReportsRepository {
  final _client = Supabase.instance.client;

  Future<ReportSummaryModel> getSummary() async {
    final users = await _client.from('users').select();
    final companies = await _client.from('companies').select();
    final subscriptions = await _client.from('subscriptions').select();
    final logs = await _client.from('activity_logs').select();

    return ReportSummaryModel(
      totalUsers: users.length,
      activeUsers:
      users.where((e) => e['is_active'] == true).length,
      totalCompanies: companies.length,
      activeCompanies:
      companies.where((e) => e['is_active'] == true).length,
      activeSubscriptions: subscriptions
          .where((e) => e['status'] == 'active')
          .length,
      monthlyRevenue: 0,
      yearlyRevenue: 0,
      todayLogins: logs
          .where((e) => e['action'] == 'login')
          .length,
      onlineUsers:
      users.where((e) => e['is_online'] == true).length,
      todayActivities: logs.length,
    );
  }

  Future<List<ChartPoint>> getUsersChart() => _countsByMonth('users');
  Future<List<ChartPoint>> getCompaniesChart() => _countsByMonth('companies');
  Future<List<ChartPoint>> getSubscriptionsChart() => _countsByMonth('subscriptions');

  Future<List<ChartPoint>> _countsByMonth(String table) async {
    final data = await _client
        .from(table)
        .select('created_at')
        .order('created_at');

    final counts = <(int, int), double>{};
    for (final row in data) {
      final date = DateTime.tryParse(row['created_at']?.toString() ?? '');
      if (date == null) continue;
      final period = Jalali.fromDateTime(date.toLocal());
      final key = (period.year, period.month);
      counts.update(key, (total) => total + 1, ifAbsent: () => 1);
    }
    return [
      for (final entry in counts.entries)
        ChartPoint(x: fiscalChartLabel(entry.key.$1, entry.key.$2), y: entry.value),
    ];
  }

  Future<List<ChartPoint>> getRevenueChart() async {
    return [];
  }

  Future<List<Map<String, dynamic>>> getLatestUsers() async {
    return await _client
        .from('users')
        .select()
        .order('created_at', ascending: false)
        .limit(10);
  }

  Future<List<Map<String, dynamic>>> getLatestCompanies() async {
    return await _client
        .from('companies')
        .select()
        .order('created_at', ascending: false)
        .limit(10);
  }

  Future<List<Map<String, dynamic>>> getRecentActivities() async {
    return await _client
        .from('activity_logs')
        .select()
        .order('created_at', ascending: false)
        .limit(20);
  }

  Future<List<Map<String, dynamic>>> getUsersReport() async {
    return await _client
        .from('users')
        .select()
        .order('created_at', ascending: false);
  }

  Future<List<Map<String, dynamic>>> getCompaniesReport() async {
    return await _client
        .from('companies')
        .select()
        .order('created_at', ascending: false);
  }

  Future<List<Map<String, dynamic>>> getSubscriptionsReport() async {
    return await _client
        .from('subscriptions')
        .select('*,plans(name),companies(name)')
        .order('created_at', ascending: false);
  }
}
