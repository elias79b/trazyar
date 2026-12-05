import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:tarazyar/company_admin/payroll/application/company_admin_payroll_dashboard_provider.dart';
import 'package:tarazyar/shared/presentation/widgets/finance_period_chart.dart';

void main() {
  test('حقوق واحدی به‌تنهایی مبنای هزینه، تعداد و سرانه است', () {
    final actual = PayrollDashboardMonthlyData.fromPeriod(
      period: const PayrollDashboardPeriod(
        id: 'period',
        periodYear: 1405,
        periodMonth: 9,
        status: 'paid',
      ),
      records: [
        PayrollDashboardRecord.fromMap({
          'employee_id': 'individual',
          'gross_salary': 80000,
          'employer_insurance': 2000,
          'overtime_amount': 4000,
          'net_salary': 79500,
        }),
      ],
      units: [
        PayrollCostCenterDashboardRecord.fromMap({
          'cost_center_id': 'unit',
          'employee_count': 3,
          'base_salary': 2400.25,
          'overtime_amount': 350,
          'employer_insurance': 250,
          'net_paid_amount': 2100.50,
        }),
      ],
      costCenterNames: const {'unit': 'پشتیبانی'},
    );

    expect(actual.employeeCount, 3);
    expect(actual.overtimeAmount, 350);
    expect(actual.totalPayrollCost, 3000.25);
    expect(actual.perCapitaCost, closeTo(1000.08333, .00001));
    expect(actual.netPaidAmount, 2100.50);
    expect(actual.costCenterCosts, {'پشتیبانی': 3000.25});
  });

  testWidgets('مبلغ اعشاری، مقدار منفی و درصد در نمودار واحد درست دارند', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: FinancePeriodChart(
            labels: ['آذر', 'دی'],
            series: [
              FinanceSeries('مانده', Colors.blue, [
                -1234567.25,
                null,
              ], line: true),
              FinanceSeries(
                'رشد',
                Colors.red,
                [12.5, null],
                line: true,
                percent: true,
              ),
            ],
          ),
        ),
      ),
    );
    final chart = tester.widget<SfCartesianChart>(
      find.byType(SfCartesianChart),
    );
    await tester.pumpAndSettle();
    final amount = TooltipArgs(0, null, 0, 0);
    final growth = TooltipArgs(1, null, 0, 0);
    chart.onTooltipRender!(amount);
    chart.onTooltipRender!(growth);
    expect(amount.header, 'آذر');
    expect(amount.text, 'مانده\n-1,234,567.25 ریال');
    expect(growth.text, 'رشد\n12.5٪');
    expect(chart.series[1].yAxisName, 'percent');
  });
}
