import 'package:flutter/material.dart';
import 'package:tarazyar/accountant/dashboard/presentation/widgets/accountant_finance_summary.dart';
import 'package:tarazyar/shared/presentation/widgets/finance_period_chart.dart';

class AccountantQuarterChart extends StatelessWidget {
  const AccountantQuarterChart({
    super.key,
    required this.title,
    required this.seriesTitle,
    required this.amounts,
  });

  final String title;
  final String seriesTitle;
  final List<double?> amounts;

  @override
  Widget build(BuildContext context) => AccountantFinancePanel(
    title: title,
    child: FinancePeriodChart(
      labels: const ['بهار', 'تابستان', 'پاییز', 'زمستان'],
      xTitle: 'فصل مالی',
      series: [
        FinanceSeries(
          seriesTitle,
          Theme.of(context).colorScheme.primary,
          amounts,
        ),
      ],
    ),
  );
}
