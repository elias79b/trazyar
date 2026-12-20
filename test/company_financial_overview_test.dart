import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:tarazyar/company_admin/dashboard/application/company_admin_dashboard_provider.dart';
import 'package:tarazyar/consultant/companies/presentation/pages/company_dashboard_page.dart';
import 'package:tarazyar/shared/data/company_cash_history.dart';
import 'package:tarazyar/shared/presentation/widgets/finance_period_chart.dart';

void main() {
  test('نمای مدیرعامل آخرین ماه هر ماژول و نتیجهٔ یک ماه مشترک را می‌گیرد', () {
    final overview = CompanyAdminFinancialOverview.fromRows(
      incomeRows: [
        _movement('income', 1, 200),
        _movement('income', 2, 300.25),
        _movement('income', 12, 900),
      ],
      expenseRows: [_movement('expense', 2, 340.5), _movement('expense', 3, 0)],
      cashHistory: CompanyCashHistory([
        _cashPeriod(3, 'submitted_to_consultant', bank: 900),
        _cashPeriod(2, 'approved', bank: 250, cash: 30, petty: 15.75),
        _cashPeriod(1, 'approved', bank: 100),
        {'year': 1405, 'month': 4, 'status': 'approved'},
      ]),
      today: Jalali(1405, 9, 15),
    );

    expect(overview.income, (year: 1405, month: 2, amount: 300.25));
    expect(overview.expense, (year: 1405, month: 3, amount: 0.0));
    expect(overview.profit, (year: 1405, month: 2, amount: -40.25));
    expect(overview.liquidity?.month, 2);
    expect(overview.liquidity?.total, 295.75);
  });

  test('جمع ماندهٔ نقدینگی برای هر دوره مستقل است', () {
    final history = CompanyCashHistory([
      _cashPeriod(2, 'approved', bank: 250, cash: 30, petty: 15.75),
      _cashPeriod(1, 'approved', bank: 100, petty: 2),
      _cashPeriod(3, 'open', bank: 900),
    ]);

    expect(history.closingBalances.map((period) => period.month), [1, 2]);
    expect(history.closingBalances.map((period) => period.total), [
      102,
      295.75,
    ]);
  });

  testWidgets('هزینه زیر صفر و سود و زیان ناخالص نقطه‌ای نمایش داده می‌شود', (
    tester,
  ) async {
    const profitable = MonthlyFinancialPoint(
      year: 1405,
      month: 1,
      income: 100.25,
      expense: 50,
    );
    const loss = MonthlyFinancialPoint(
      year: 1405,
      month: 2,
      income: 25.25,
      expense: 70.50,
    );
    const periods = [profitable, loss];
    expect(loss.expenseOutflow, -70.50);
    expect(loss.profit, -45.25);
    expect(profitable.profit, 50.25);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FinancePeriodChart(
            labels: const ['فروردین 05', 'اردیبهشت 05'],
            showZeroLine: true,
            series: [
              FinanceSeries(
                'درآمد',
                Colors.green,
                periods.map((p) => p.income).toList(),
              ),
              FinanceSeries(
                'هزینه',
                Colors.red,
                periods.map((p) => p.expenseOutflow).toList(),
              ),
              FinanceSeries(
                'سود و زیان ناخالص',
                Colors.blue,
                periods.map((p) => p.profit).toList(),
                points: true,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final chart = tester.widget<SfCartesianChart>(
      find.byType(SfCartesianChart),
    );
    final axis = chart.primaryYAxis as NumericAxis;
    expect(axis.minimum, lessThan(0));
    expect(axis.maximum, greaterThan(0));
    expect(axis.plotBands.single.start, 0);
    expect(axis.plotBands.single.end, 0);
    expect(chart.series.last, isA<ScatterSeries<dynamic, dynamic>>());
    final tooltip = TooltipArgs(2, null, 1, 1);
    chart.onTooltipRender!(tooltip);
    expect(tooltip.text, contains('-45.25'));
    expect(tester.takeException(), isNull);
  });
}

Map<String, dynamic> _movement(String module, int month, double amount) => {
  '${module}_fiscal_periods': {
    'year': 1405,
    'month': month,
    'status': 'approved',
  },
  'amount': amount,
};

Map<String, dynamic> _cashPeriod(
  int month,
  String status, {
  required double bank,
  double cash = 0,
  double petty = 0,
}) => {
  'year': 1405,
  'month': month,
  'status': status,
  'bank_account_periods': [
    {'closing_balance': bank},
  ],
  'cash_box_periods': [
    {'closing_balance': cash},
  ],
  'petty_cash_periods': [
    {'closing_balance': petty},
  ],
};
