import 'package:flutter_test/flutter_test.dart';
import 'package:tarazyar/shared/data/company_financial_movements.dart';
import 'package:tarazyar/consultant/companies/expenses/application/expense_dashboard_provider.dart';
import 'package:tarazyar/consultant/companies/expenses/application/expense_monthly_report_provider.dart';

Map<String, dynamic> expense(int year, int month, String name, num amount) => {
  'category_id': name,
  'expense_categories': {'name': name},
  'expense_fiscal_periods': {'year': year, 'month': month},
  'amount': amount,
};

void main() {
  test('گزارش هزینه، درصد ماهانه و رشد سه ماه متوالی را نشان می‌دهد', () {
    final rows = [
      expense(1404, 12, 'مواد', 100),
      expense(1404, 12, 'اجاره', 100),
      expense(1405, 1, 'مواد', 120),
      expense(1405, 1, 'اجاره', 110),
      expense(1405, 2, 'مواد', 150),
      expense(1405, 2, 'اجاره', 88),
      expense(1405, 2, 'سرفصل جدید', 60.25),
      expense(1405, 12, 'دورهٔ آینده', 1000),
    ];
    final report = ExpenseDashboardData.fromRows(rows, year: 1405, month: 2);

    expect(report.currentMonthExpense, 298.25);
    expect(report.monthlySummaries.map((period) => period.month), [12, 1, 2]);
    expect(report.monthlySummaries[1].growth, closeTo(15, .001));
    expect(report.monthlyGrowth, closeTo((298.25 - 230) / 230 * 100, .001));
    expect(report.categoryChanges.map((item) => item.name), ['مواد', 'اجاره']);
    expect(report.categoryChanges.map((item) => item.percent), [25, -20]);
    expect(report.continuousGrowth.single.name, 'مواد');
    expect(report.continuousGrowth.single.percent, 50);

    final emptyMonth = ExpenseDashboardData.fromRows(
      rows,
      year: 1405,
      month: 3,
    );
    expect(emptyMonth.currentMonthExpense, isNull);
    expect(emptyMonth.monthlyGrowth, isNull);
    expect(emptyMonth.latest!.month, 2);
    expect(emptyMonth.latest!.total, 298.25);
    expect(emptyMonth.approvedTotal, 728.25);
  });

  test('گزارش هزینه جمع بازه را به تفکیک سرفصل محاسبه می‌کند', () {
    final visible = ExpenseMonthlyReportData([
      {...expense(1405, 1, 'مواد', 100.25), 'title': 'مواد'},
      {...expense(1405, 2, 'مواد', 120.5), 'title': 'مواد'},
      {
        ...expense(1405, 2, 'سایر', 50),
        'title': 'سایر',
        'expense_type': 'non_operational',
      },
    ]);
    expect(visible.total, 270.75);
    expect(visible.operational, 220.75);
    expect(visible.nonOperational, 50);
    expect(visible.categoryCount, 2);
  });

  test('صفر ثبت‌شده و فاصلهٔ میان ماه‌ها درصد ساختگی ایجاد نمی‌کنند', () {
    final report = ExpenseDashboardData.fromRows(
      [
        expense(1405, 1, 'هزینه', 0),
        expense(1405, 3, 'هزینه', 12),
        expense(1405, 4, 'هزینه', 0),
      ],
      year: 1405,
      month: 4,
    );

    expect(report.currentMonthExpense, 0);
    expect(report.monthlySummaries[1].growth, isNull);
    expect(report.monthlyGrowth, -100);
    expect(report.continuousGrowth, isEmpty);
  });

  test('تجمیع مالی شرکت ماه سند را از دورهٔ مالی می‌خواند', () {
    final totals = companyMonthlyFinancialCents([
      {
        'income_fiscal_periods': {'year': '1405', 'month': 1},
        'created_at': '2026-12-10',
        'amount': '30.25',
      },
      {
        'income_fiscal_periods': {'year': 1405, 'month': 1},
        'amount': '20.20',
      },
      {'income_date': '2026-12-07', 'amount': 100},
    ], CompanyMovement.income);
    expect(totals, {(1405, 1): 5045, (1405, 9): 10000});
  });
}
