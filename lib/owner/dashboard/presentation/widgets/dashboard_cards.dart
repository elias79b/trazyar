import 'package:tarazyar/shared/domain/accounting_amount.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tarazyar/core/constants/brand.dart';
import '../../application/dashboard_provider.dart';
import 'dashboard_grid.dart';
import 'dashboard_stat_card.dart';

class DashboardCards extends ConsumerWidget {
  const DashboardCards({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(ownerDashboardSummaryProvider);
    return summary.when(
      loading:
          () => const SizedBox(
            height: 110,
            child: Center(child: CircularProgressIndicator()),
          ),
      error:
          (_, _) => Card(
            child: ListTile(
              leading: const Icon(Icons.error_outline),
              title: const Text('دریافت شاخص‌های مدیریت انجام نشد.'),
              trailing: IconButton(
                tooltip: 'دریافت دوباره',
                onPressed: () => ref.invalidate(ownerDashboardSummaryProvider),
                icon: const Icon(Icons.refresh),
              ),
            ),
          ),
      data:
          (summary) => DashboardGrid(
            children: [
              DashboardStatCard(
                title: 'شرکت‌ها',
                value: _format(summary['total_companies']),
                icon: Icons.apartment_outlined,
                color: Brand.chart[1],
              ),
              DashboardStatCard(
                title: 'کاربران',
                value: _format(summary['total_users']),
                icon: Icons.people_outline,
                color: Brand.chart[2],
              ),
              DashboardStatCard(
                title: 'اشتراک‌های فعال',
                value: _format(summary['active_subscriptions']),
                icon: Icons.workspace_premium_outlined,
                color: Brand.chart[3],
              ),
              DashboardStatCard(
                title: 'اشتراک‌های پرداخت‌شده (ریال)',
                value: formatAccountingAmount(num.tryParse(summary['paid_subscription_total']?.toString() ?? '') ?? 0),
                icon: Icons.receipt_long_outlined,
                color: Brand.chart[4],
              ),
            ],
          ),
    );
  }

  static String _format(dynamic value) {
    final number = value is num ? value : num.tryParse('$value');
    if (number == null) return '—';
    return number
        .toStringAsFixed(0)
        .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '٬');
  }
}
