import 'package:flutter_test/flutter_test.dart';
import 'package:tarazyar/accountant/banking/application/accountant_banking_reports_provider.dart';
import 'package:tarazyar/accountant/expenses/application/accountant_expense_dashboard_provider.dart';
import 'package:tarazyar/shared/domain/fiscal_quarters.dart';

void main() {
  test('جمع هزینه و تفکیک سرفصل از همهٔ دوره‌های نهایی محاسبه می‌شوند', () {
    Map<String, dynamic> expense(
      int year,
      int month,
      double amount,
      bool operational,
    ) => {
      'expense_fiscal_periods': {'year': year, 'month': month},
      'category_id': operational ? 'operations' : 'other',
      'title': operational ? 'خدمات' : 'سایر هزینه‌ها',
      'expense_type': operational ? 'operational' : 'non_operational',
      'amount': amount,
    };

    final overview = AccountantExpenseDashboardData.fromFinalizedRows([
      expense(1404, 12, 50.25, true),
      expense(1405, 1, 150.25, false),
      expense(1405, 4, 99.50, true),
    ]);

    expect(overview.totalExpense, 300);
    expect(overview.operationalTotal, 149.75);
    expect(overview.nonOperationalTotal, 150.25);
    expect(overview.categoryBreakdown.map((row) => row.amount), [
      150.25,
      149.75,
    ]);
    expect(overview.quarterlyYear, 1405);
    expect(overview.quarterlyAmounts, [150.25, 99.50, null, null]);
  });

  test('گزارش نقد و بانک ماندهٔ ابتدای اولین دوره را یک بار حساب می‌کند', () {
    final first = _row(1, 5290887253, 7214554725, 9241602973);
    final second = _row(2, 3263839005, 4095578538, 3837306238);
    final totals = AccountantBankingReportTotals.fromRows([second, first]);

    expect(totals.opening, 5290887253);
    expect(totals.debitWithOpening, 16601020516);
    expect(totals.credit, 13078909211);
    expect(totals.closing, 3522111305);
    expect(
      AccountantBankingReportTotals.fromRows([second]).opening,
      3263839005,
    );
  });

  test('گزارش ماندهٔ اولین ماه را از تمام حساب‌های همان ماه می‌خواند', () {
    final totals = AccountantBankingReportTotals.fromRows([
      _row(2, 300.15, 30.50, 50.75),
      _row(1, 100.20, 200, 30),
      _row(1, 70.40, 4.25, 44.70),
    ]);

    expect(totals.opening, 170.60);
    expect(totals.debitWithOpening, 405.35);
    expect(totals.closing, 279.90);
  });

  test('گزارش فصلی ماه‌های ثبت‌شده را بدون صفر ساختگی جمع می‌کند', () {
    expect(
      fiscalQuarterAmounts([
        (month: 1, amount: 25.25),
        (month: 3, amount: 50.75),
        (month: 4, amount: 0.0),
        (month: 8, amount: -20.0),
      ]),
      [76, 0, -20, null],
    );
  });
}

AccountantBankingReportRow _row(
  int month,
  double opening,
  double debit,
  double credit,
) => AccountantBankingReportRow(
  periodId: '$month',
  periodTitle: '$month',
  year: 1405,
  month: month,
  bankAccountId: 'account',
  bankName: '',
  accountNumber: '',
  openingBalance: opening,
  debitTurnover: debit,
  creditTurnover: credit,
  closingBalance: 0,
  ledgerBalance: 0,
  discrepancy: 0,
);
