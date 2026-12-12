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

class _PayrollOverview extends StatefulWidget {
  const _PayrollOverview({super.key, required this.data});

  final AccountantPayrollDashboardData data;

  @override
  State<_PayrollOverview> createState() => _PayrollOverviewState();
}

class _PayrollOverviewState extends State<_PayrollOverview> {
  String? _monthLabel;

  @override
  Widget build(BuildContext context) {
    final months = widget.data.months;
    final selected =
        months.where((item) => _label(item) == _monthLabel).firstOrNull ??
        months.lastOrNull;
    final metrics = [
      ('ناخالص پرداختی', _money(selected?.gross)),
      ('خالص پرداختی', _money(selected?.net)),
      ('بیمه سهم کارفرما و بیکاری', _money(selected?.sharedInsurance)),
      ('مبلغ قابل انتقال به هزینه', _money(selected?.expenseAmount)),
      ('نفرات دوره', selected?.employeeCount.toString() ?? '—'),
      ('کارکنان فعال', widget.data.activeEmployees.toString()),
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
        if (selected == null)
          const Text('هنوز دورهٔ تأییدشدهٔ دارای ثبت حقوق وجود ندارد.')
        else
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SizedBox(
              width: 240,
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'دورهٔ تأییدشده'),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _label(selected),
                    isExpanded: true,
                    onChanged: (label) => setState(() => _monthLabel = label),
                    items: [
                      for (final item in months.reversed)
                        DropdownMenuItem(
                          value: _label(item),
                          child: Text(_label(item)),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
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
        if (selected != null) ...[
          const SizedBox(height: 14),
          AccountantFinanceGrid(
            minWidth: 430,
            maxColumns: 2,
            children: [
              AccountantFinancePanel(
                title: 'روند حقوق دوره‌های تأییدشده',
                child: FinancePeriodChart(
                  labels: [for (final item in months) _label(item)],
                  series: [
                    FinanceSeries('ناخالص', Brand.chart[1], [
                      for (final item in months) item.gross,
                    ], line: true),
                    if (months.any((item) => item.net != null))
                      FinanceSeries('خالص', Brand.chart[2], [
                        for (final item in months) item.net,
                      ], line: true),
                    FinanceSeries('ناخالص و بیمهٔ کارفرما', Brand.chart[4], [
                      for (final item in months) item.expenseAmount,
                    ], line: true),
                  ],
                ),
              ),
              _unitChart(selected),
              AccountantFinancePanel(
                title: 'ترکیب ناخالص پرداختی',
                child: FinancePeriodChart(
                  labels: const ['حقوق پایه', 'اضافه‌کاری', 'سایر مزایا'],
                  xTitle: 'اجزای ناخالص',
                  series: [
                    FinanceSeries('ناخالص پرداختی', Brand.chart[1], [
                      selected.base,
                      selected.overtime,
                      selected.benefits,
                    ]),
                  ],
                ),
              ),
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

  Widget _unitChart(AccountantPayrollMonth month) {
    final byUnit = <String, (int, int)>{};
    for (final entry in month.entries) {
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
