import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:tarazyar/company_admin/payroll/application/company_admin_payroll_dashboard_provider.dart';
import 'package:tarazyar/consultant/companies/payroll/data/payroll_cost_center_record_model.dart';
import 'package:tarazyar/shared/domain/fiscal_chart_label.dart';
import 'package:tarazyar/shared/presentation/widgets/finance_period_chart.dart';

void main() {
  testWidgets(
    'نمودار تمرکز از حساب اول شروع می‌شود و شمارهٔ حساب را کامل نمایش می‌دهد',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FinancePeriodChart(
              labels: [
                for (var index = 1; index <= 6; index++)
                  'بانک مسکن\n00000000000$index',
              ],
              series: const [
                FinanceSeries('سهم موجودی', Colors.blue, [
                  40,
                  30,
                  10,
                  10,
                  5,
                  5,
                ]),
              ],
              transposed: true,
              transposedPageSize: 5,
              categoryLabelWidth: 168,
              unit: 'درصد',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final chart = tester.widget<SfCartesianChart>(
        find.byType(SfCartesianChart),
      );
      final first = TooltipArgs(0, null, 0, 0);
      chart.onTooltipRender!(first);
      expect(first.header, 'بانک مسکن\n000000000001');
      expect((chart.primaryYAxis as NumericAxis).maximum, 100);

      await tester.tap(find.byTooltip('موارد بعدی'));
      await tester.pumpAndSettle();
      final next = TooltipArgs(0, null, 0, 0);
      tester
          .widget<SfCartesianChart>(find.byType(SfCartesianChart))
          .onTooltipRender!(next);
      expect(next.header, 'بانک مسکن\n000000000006');
      expect(tester.takeException(), isNull);
    },
  );

  test('ناخالص حقوق از ذخایر، ایاب‌وذهاب و دو سهم بیمه جداست', () {
    final unit = PayrollCostCenterRecordModel.fromMap({
      'base_salary': 1000.25,
      'seniority_salary': 50,
      'overtime_amount': 22,
      'mission_allowance': 20,
      'monthly_seniority_benefit': 30,
      'monthly_end_service_bonus': 15,
      'mission_travel_cost': 12,
      'employer_insurance': 180,
      'unemployment_insurance': 30,
      'net_paid_amount': 950,
    });
    expect(unit.grossPay, 1092.25);
    expect(unit.totalAllowances, 92);
    expect(unit.totalEmployerCosts, 210);
    expect(unit.totalPayrollCost, 1359.25);
  });

  testWidgets('تغییر بازه روی موبایل مبلغ و برچسب همان ماه را نشان می‌دهد', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FinancePeriodChart(
            labels: [
              for (var month = 1; month <= 6; month++)
                fiscalChartLabel(1405, month),
            ],
            series: const [
              FinanceSeries('گردش', Colors.blue, [
                100,
                200,
                300,
                400,
                500,
                600,
              ]),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final recent = TooltipArgs(0, null, 0, 0);
    tester
        .widget<SfCartesianChart>(find.byType(SfCartesianChart))
        .onTooltipRender!(recent);
    expect(recent.header, 'خرداد 05');
    expect(recent.text, 'گردش\n300 ریال');

    await tester.tap(find.byTooltip('دوره‌های قدیمی‌تر'));
    await tester.pumpAndSettle();
    final first = TooltipArgs(0, null, 0, 0);
    tester
        .widget<SfCartesianChart>(find.byType(SfCartesianChart))
        .onTooltipRender!(first);
    expect(first.header, 'فروردین 05');
    expect(first.text, 'گردش\n100 ریال');
    expect(tester.takeException(), isNull);
  });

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
    expect(actual.costItems, {
      'حقوق پایه': 2400.25,
      'اضافه‌کاری': 350,
      'بیمه سهم کارفرما': 250,
    });

    const older = PayrollDashboardMonthlyData(
      period: PayrollDashboardPeriod(
        id: 'older',
        periodYear: 1404,
        periodMonth: 12,
        status: 'consultant_approved',
      ),
      overtimeAmount: 120.5,
      employeeCount: 2,
      totalPayrollCost: 1500.25,
      perCapitaCost: 750.125,
      costCenterCosts: {},
    );
    final totals = PayrollDashboardTotals([older, actual]);
    expect(totals.totalPayrollCost, 4500.50);
    expect(totals.overtimeAmount, 470.50);
    expect(totals.employeeMonths, 5);
    expect(totals.netPaidAmount, 2100.50);
    expect(totals.monthsMissingNet, 1);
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
