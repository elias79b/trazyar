import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tarazyar/accountant/dashboard/presentation/widgets/accountant_finance_summary.dart';
import 'package:tarazyar/accountant/dashboard/presentation/widgets/accountant_scaffold.dart';
import 'package:tarazyar/core/constants/brand.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';
import 'package:tarazyar/shared/domain/fiscal_chart_label.dart';
import 'package:tarazyar/shared/presentation/widgets/finance_period_chart.dart';

import '../../application/accountant_banking_dashboard_provider.dart';

class AccountantBankingDashboardPage extends ConsumerWidget {
  const AccountantBankingDashboardPage({super.key, required this.companyId});

  final String companyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = accountantBankingDashboardProvider(companyId);
    return AccountantScaffold(
      currentRoute: '/accountant/banking',
      title: 'داشبورد نقد و بانک',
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
                    _BankingOverview(key: ValueKey(companyId), data: data),
          ),
    );
  }
}

class _BankingOverview extends StatelessWidget {
  const _BankingOverview({super.key, required this.data});

  final AccountantBankingDashboardData data;

  @override
  Widget build(BuildContext context) {
    final period = data.defaultPeriod;
    final cashPeriod =
        data.periods.where((item) => item.cashBoxes.isNotEmpty).lastOrNull;
    final pettyPeriod =
        data.periods.where((item) => item.pettyCash.isNotEmpty).lastOrNull;

    final bankRows = period?.banks ?? const <BankBalanceItem>[];
    final statements = [
      for (final bank in bankRows)
        if (bank.statement != null) bank,
    ];
    final bankPeriods =
        data.periods.where((item) => item.bankBalance != null).toList();
    final checks = [
      if (data.receivedChecks case final value?)
        (name: 'دریافتی', amount: value),
      if (data.paidChecks case final value?) (name: 'پرداختی', amount: value),
    ];
    final metrics = [
      ('ماندهٔ دفاتر بانک', period?.bankBalance),
      ('ماندهٔ صندوق', cashPeriod?.cashBalance),
      ('ماندهٔ تنخواه', pettyPeriod?.pettyCashBalance),
      ('ماندهٔ جاری بدهی بانکی', data.totalBankDebt),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'نمای کلی نقد و بانک',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        const Text(
          'ماندهٔ دفاتر از ماندهٔ اول دوره به‌علاوهٔ گردش بدهکار، منهای گردش بستانکار محاسبه می‌شود.',
        ),
        const SizedBox(height: 14),
        if (data.periods.lastOrNull case final latest?)
          Text(
            'تا دورهٔ تأییدشدهٔ ${fiscalMonthName(latest.month)} ${latest.year}',
          ),

        const SizedBox(height: 14),
        AccountantFinanceGrid(
          minWidth: 140,
          maxColumns: 4,
          children: [
            for (final (label, amount) in metrics)
              AccountantFinancePanel(
                title: label,
                child: Text(
                  amount == null
                      ? '—'
                      : '${formatAccountingAmount(amount)} ریال',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        AccountantFinancePanel(
          title: 'ماندهٔ حساب‌ها در آخرین دورهٔ بانکی تأییدشده',
          child: FinancePeriodChart(
            key: ValueKey(period?.id),
            labels: [for (final bank in bankRows) bank.label],
            xTitle: 'بانک و شماره حساب',
            categoryLabelWidth: 130,
            minimumCategoryWidth: 130,
            series: [
              FinanceSeries('ماندهٔ دفاتر', Brand.chart[1], [
                for (final bank in bankRows) bank.ledger,
              ]),
              if (statements.isNotEmpty)
                FinanceSeries('ماندهٔ صورتحساب', Brand.chart[2], [
                  for (final bank in bankRows) bank.statement,
                ]),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AccountantFinanceGrid(
          minWidth: 438,
          maxColumns: 2,
          children: [
            AccountantFinancePanel(
              title: 'روند ماندهٔ دفاتر بانک در دوره‌های تأییدشده',
              child: FinancePeriodChart(
                labels: [
                  for (final item in bankPeriods)
                    fiscalChartLabel(item.year, item.month),
                ],
                series: [
                  FinanceSeries('ماندهٔ پایان دوره', Brand.chart[1], [
                    for (final item in bankPeriods) item.bankBalance,
                  ], line: true),
                ],
              ),
            ),
            _amountChart(
              title: 'مغایرت بانک و دفاتر',
              axis: 'بانک و شماره حساب',
              items: [
                for (final bank in statements)
                  (
                    name: bank.label,
                    amount: bankDiscrepancy(bank.statement!, bank.ledger),
                  ),
              ],
              accountLabels: true,
            ),
            _amountChart(
              title: 'آخرین ماندهٔ تأییدشدهٔ صندوق و تنخواه',
              axis: 'صندوق و تنخواه',
              items: [...?cashPeriod?.cashBoxes, ...?pettyPeriod?.pettyCash],
            ),
            _amountChart(
              title: 'چک‌های سررسیدشده در ماه‌های تأییدشده',
              axis: 'نوع چک',
              items: checks,
            ),
            AccountantFinancePanel(
              title: 'ماندهٔ تسهیلات در پایان دوره',
              child: FinancePeriodChart(
                labels: [
                  for (final item in data.periods)
                    fiscalChartLabel(item.year, item.month),
                ],
                series: [
                  FinanceSeries('ماندهٔ پایان دوره', Brand.chart[1], [
                    for (final item in data.periods) item.loanBalance,
                  ], line: true),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _amountChart({
    required String title,
    required String axis,
    required List<AccountingBalance> items,
    bool accountLabels = false,
  }) => AccountantFinancePanel(
    title: title,
    child: FinancePeriodChart(
      labels: [for (final item in items) item.name],
      xTitle: axis,
      categoryLabelWidth: accountLabels ? 130 : null,
      minimumCategoryWidth: accountLabels ? 130 : 65,
      series: [
        FinanceSeries(title, Brand.chart[1], [
          for (final item in items) item.amount,
        ]),
      ],
    ),
  );
}
