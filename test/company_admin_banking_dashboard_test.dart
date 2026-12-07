import 'package:flutter_test/flutter_test.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:tarazyar/company_admin/banking/application/company_admin_banking_provider.dart';
import 'package:tarazyar/shared/data/company_cash_history.dart';

void main() {
  test('دوره‌های قدیمی و در حال بررسی در نمودار مدیرعامل می‌آیند', () {
    final data = CompanyAdminBankingData.fromHistory(
      history: CompanyCashHistory([
        {
          'year': 1405,
          'month': 1,
          'status': 'approved',
          'bank_account_periods': [
            {
              'bank_account_id': 'bank-a',
              'opening_balance': 10000000.15,
              'debit_turnover': 5000000.15,
              'credit_turnover': 3000000.10,
              'closing_balance': '12000000.20',
            },
          ],
          'cash_box_periods': [
            {'closing_balance': 1000000},
          ],
        },
        {
          'year': 1405,
          'month': 2,
          'status': 'submitted_to_company_admin',
          'bank_account_periods': [
            {'bank_account_id': 'bank-a', 'closing_balance': 14000000},
          ],
          'loan_closing_balance': '2200000',
        },
        {
          'year': 1405,
          'month': 3,
          'status': 'open',
          'petty_cash_periods': [
            {'closing_balance': 300000},
          ],
        },
        {'year': 1405, 'month': 8, 'status': 'closed'},
        {'year': 1405, 'month': 12, 'status': 'open'},
      ]),
      bankAccounts: [
        {'id': 'bank-a', 'bank_name': 'مسکن', 'account_number': '00001234'},
      ],
      receivedChecks: const [],
      paidChecks: [
        {'due_date': '2026-08-29', 'amount': 900000, 'status': 'pending'},
        {'due_date': '2026-09-25', 'amount': 123, 'status': 'cancelled'},
      ],
      loans: [
        {'remaining_amount': 2400000},
      ],
      today: Jalali(1405, 9, 15),
    );

    expect(data.months, [
      (year: 1405, month: 1),
      (year: 1405, month: 2),
      (year: 1405, month: 3),
      (year: 1405, month: 6),
    ]);
    expect(data.bankBalanceSeries.single.bankName, 'مسکن ****1234');
    expect(data.bankBalanceSeries.single.values, [
      12000000.20,
      14000000,
      null,
      null,
    ]);
    expect(data.bankDebitTotals.first, 15000000.30);
    expect(data.bankLedgerBalances.first, 12000000.20);
    expect(data.bankCredits.last, isNull);
    expect(data.cashBoxBalances, [1000000, null, null, null]);
    expect(data.pettyCashBalances, [null, null, 300000, null]);
    expect(data.paidCheckValues, [null, null, null, 900000]);
    expect(data.receivedCheckValues, everyElement(isNull));
    expect(data.loanBalances, [null, 2200000, null, null]);
    expect(data.currentLoanBalance, 2400000);
    expect(data.balanceMonth, (year: 1405, month: 1));
    expect(data.totalLiquidity, 13000000.20);
  });

  test('ماندهٔ جاری وام از دورهٔ تاریخی و ماه خالی مستقل است', () {
    final data = CompanyAdminBankingData.fromHistory(
      history: CompanyCashHistory([
        {'year': 1405, 'month': 1, 'status': 'open'},
      ]),
      bankAccounts: const [],
      receivedChecks: const [],
      paidChecks: const [],
      loans: [
        {'remaining_amount': 550000},
      ],
      today: Jalali(1405, 9, 15),
    );

    expect(data.months, isEmpty);
    expect(data.loanBalances, isEmpty);
    expect(data.currentLoanBalance, 550000);
    expect(data.balanceMonth, isNull);
  });
}
