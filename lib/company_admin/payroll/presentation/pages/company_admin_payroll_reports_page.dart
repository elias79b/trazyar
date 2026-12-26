import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tarazyar/company_admin/dashboard/presentation/widgets/company_admin_scaffold.dart';
import 'package:tarazyar/company_admin/payroll/application/company_admin_payroll_dashboard_provider.dart';
import 'package:tarazyar/company_admin/payroll/presentation/pages/company_admin_payroll_dashboard_page.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';
import 'package:tarazyar/shared/domain/payroll_amounts.dart';
import 'package:tarazyar/shared/presentation/widgets/payroll_cost_share_chart.dart';
import 'package:tarazyar/shared/domain/fiscal_chart_label.dart';
import 'package:tarazyar/shared/presentation/widgets/finance_period_chart.dart';
import 'package:tarazyar/shared/presentation/widgets/fiscal_report_filters.dart';

class CompanyAdminPayrollReportsPage extends StatelessWidget {
  const CompanyAdminPayrollReportsPage({super.key});

  @override
  Widget build(BuildContext context) => CompanyAdminScaffold(
    child: PayrollReportsView(
      provider: companyAdminPayrollDashboardProvider,
      showCostShare: true,
    ),
  );
}

class PayrollReportsView extends ConsumerStatefulWidget {
  const PayrollReportsView({
    super.key,
    required this.provider,
    this.showCostShare = false,
  });

  final AutoDisposeFutureProvider<CompanyAdminPayrollDashboardData> provider;
  final bool showCostShare;

  @override
  ConsumerState<PayrollReportsView> createState() => _PayrollReportsViewState();
}

class _PayrollReportsViewState extends ConsumerState<PayrollReportsView> {
  int? _year;
  int _month = 0;

  @override
  Widget build(BuildContext context) => ref
      .watch(widget.provider)
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error:
            (error, stack) => Center(
              child: OutlinedButton.icon(
                onPressed: () => ref.invalidate(widget.provider),
                icon: const Icon(Icons.refresh),
                label: const Text('تلاش مجدد برای دریافت گزارش'),
              ),
            ),
        data: _report,
      );

  Widget _report(CompanyAdminPayrollDashboardData data) {
    final years = data.availableYears.reversed.toList();
    final year =
        years.contains(_year)
            ? _year
            : data.monthly.lastOrNull?.period.periodYear ?? years.firstOrNull;
    final yearRows =
        data.monthly.where((row) => row.period.periodYear == year).toList();
    final months =
        yearRows.map((row) => row.period.periodMonth).toSet().toList()..sort();
    final month = months.contains(_month) ? _month : 0;
    final visible =
        yearRows
            .where((row) => month == 0 || row.period.periodMonth == month)
            .toList();

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(widget.provider);
        await ref.read(widget.provider.future);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'گزارش حقوق و دستمزد',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text('خلاصه و ریز ماهانهٔ دوره‌های تأیید نهایی‌شده'),
          if (year != null) ...[
            const SizedBox(height: 18),
            FiscalReportFilters(
              years: years,
              year: year,
              months: months,
              month: month,
              onYearChanged:
                  (value) => setState(() {
                    _year = value;
                    _month = 0;
                  }),
              onMonthChanged: (value) => setState(() => _month = value),
            ),
          ],
          const SizedBox(height: 18),
          if (visible.isEmpty)
            const Text(
              'برای این بازه، اطلاعات حقوق تأیید نهایی‌شده‌ای ثبت نشده است.',
            )
          else ...[
            PayrollSummaryCards(monthly: visible),
            if (widget.showCostShare) ...[
              const SizedBox(height: 16),
              PayrollCostShareChart(
                costs: sumPayrollCosts(
                  visible.expand(
                    (month) => month.costItems.entries.map(
                      (entry) => (entry.key, entry.value),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'روند ماهانهٔ هزینه و خالص پرداختی',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    FinancePeriodChart(
                      labels: [
                        for (final row in visible)
                          fiscalChartLabel(
                            row.period.periodYear,
                            row.period.periodMonth,
                          ),
                      ],
                      series: [
                        FinanceSeries('کل هزینه حقوق', Colors.indigo, [
                          for (final row in visible) row.totalPayrollCost,
                        ]),
                        FinanceSeries('خالص پرداختی', Colors.teal, [
                          for (final row in visible) row.netPaidAmount,
                        ]),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text('ریز دوره‌ها', style: Theme.of(context).textTheme.titleMedium),
            for (final entry in visible.reversed)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.period.label,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 24,
                        runSpacing: 8,
                        children: [
                          Text(
                            'هزینهٔ حقوق · ${_money(entry.totalPayrollCost)}',
                          ),
                          Text('خالص پرداختی · ${_money(entry.netPaidAmount)}'),
                          Text('اضافه‌کاری · ${_money(entry.overtimeAmount)}'),
                          Text('تعداد کارکنان · ${entry.employeeCount}'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

String _money(double? value) =>
    value == null ? 'ثبت نشده' : '${formatAccountingAmount(value)} ریال';
