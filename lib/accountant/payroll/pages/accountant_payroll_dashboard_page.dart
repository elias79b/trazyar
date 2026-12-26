import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tarazyar/accountant/dashboard/presentation/widgets/accountant_finance_summary.dart';
import 'package:tarazyar/accountant/dashboard/presentation/widgets/accountant_scaffold.dart';
import 'package:tarazyar/accountant/payroll/application/accountant_payroll_dashboard_provider.dart';
import 'package:tarazyar/core/constants/brand.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';
import 'package:tarazyar/shared/domain/fiscal_chart_label.dart';
import 'package:tarazyar/shared/presentation/widgets/finance_period_chart.dart';

class AccountantPayrollDashboardPage extends ConsumerWidget {
  const AccountantPayrollDashboardPage({super.key, required this.companyId});

  final String companyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = accountantPayrollDashboardProvider(companyId);
    return AccountantScaffold(
      currentRoute: '/accountant/payroll',
      title: 'حقوق و دستمزد',
      body: ref
          .watch(provider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error:
                (_, _) => Center(
                  child: TextButton(
                    onPressed: () => ref.invalidate(provider),
                    child: const Text('دریافت اطلاعات انجام نشد. تلاش مجدد'),
                  ),
                ),
            data:
                (data) =>
                    _PayrollOverview(key: ValueKey(companyId), data: data),
          ),
    );
  }
}

class _PayrollOverview extends StatelessWidget {
  const _PayrollOverview({super.key, required this.data});

  final AccountantPayrollDashboardData data;

  @override
  Widget build(BuildContext context) {
    final months = data.months;
    final latest = months.lastOrNull;
    final net = [
      for (final month in months)
        if (month.net case final paid?) paid,
    ];
    final metrics = [
      ('ناخالص پرداختی', _money(_sum(months.map((month) => month.gross)))),
      (
        net.length == months.length ? 'خالص پرداختی' : 'خالص پرداختی ثبت‌شده',
        _money(_sum(net)),
      ),
      (
        'بیمه سهم کارفرما و بیکاری',
        _money(_sum(months.map((month) => month.sharedInsurance))),
      ),
      (
        'مبلغ قابل انتقال به هزینه',
        _money(_sum(months.map((month) => month.expenseAmount))),
      ),
      (
        'مجموع نفر-ماه',
        latest == null
            ? '—'
            : months
                .fold<int>(0, (total, month) => total + month.employeeCount)
                .toString(),
      ),
      ('کارکنان فعال', data.activeEmployees.toString()),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'نمای کلی حقوق و دستمزد',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        const Text(
          'ارقام حقوق بر اساس دوره‌های دارای ثبت و تأییدشدهٔ مشاور است.',
        ),
        const SizedBox(height: 12),
        if (latest == null)
          const Text('هنوز دورهٔ تأییدشدهٔ دارای ثبت حقوق وجود ندارد.')
        else
          Text('تا دورهٔ ${fiscalMonthName(latest.month)} ${latest.year}'),

        const SizedBox(height: 14),
        AccountantFinanceGrid(
          minWidth: 140,
          maxColumns: 3,
          children: [
            for (final (label, amount) in metrics)
              AccountantFinancePanel(
                title: label,
                child: Text(
                  amount,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
          ],
        ),
        if (latest != null) ...[
          const SizedBox(height: 14),
          AccountantFinanceGrid(
            minWidth: 430,
            maxColumns: 2,
            children: [
              _unitChart(months.expand((month) => month.entries)),
              AccountantFinancePanel(
                title: 'بیمهٔ کارفرما و بیمهٔ بیکاری',
                child: FinancePeriodChart(
                  labels: [for (final item in months) _label(item)],
                  series: [
                    FinanceSeries('سهم کارفرما', Brand.chart[1], [
                      for (final item in months) item.employerInsurance,
                    ]),
                    if (months.any(
                      (item) => item.unemploymentInsurance != null,
                    ))
                      FinanceSeries('بیکاری', Brand.chart[4], [
                        for (final item in months) item.unemploymentInsurance,
                      ]),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _unitChart(Iterable<AccountantPayrollEntry> entries) {
    final byUnit = <String, (int, int)>{};
    for (final entry in entries) {
      final (gross, overtime) = byUnit[entry.unit] ?? (0, 0);
      byUnit[entry.unit] = (
        gross + accountingCents(entry.gross),
        overtime + accountingCents(entry.overtime),
      );
    }
    return AccountantFinancePanel(
      title: 'ناخالص و اضافه‌کاری به تفکیک واحد',
      child: FinancePeriodChart(
        labels: byUnit.keys.toList(),
        xTitle: 'واحد',
        transposed: true,
        transposedPageSize: 5,
        categoryLabelWidth: 130,
        series: [
          FinanceSeries('ناخالص', Brand.chart[1], [
            for (final amount in byUnit.values) amount.$1 / 100,
          ]),
          FinanceSeries('اضافه‌کاری', Brand.chart[4], [
            for (final amount in byUnit.values) amount.$2 / 100,
          ]),
        ],
      ),
    );
  }
}

String _label(AccountantPayrollMonth item) =>
    fiscalChartLabel(item.year, item.month);

String _money(double? amount) =>
    amount == null ? '—' : '${formatAccountingAmount(amount)} ریال';

double? _sum(Iterable<double> amounts) =>
    amounts.isEmpty
        ? null
        : amounts.fold<int>(
              0,
              (total, amount) => total + accountingCents(amount),
            ) /
            100;
