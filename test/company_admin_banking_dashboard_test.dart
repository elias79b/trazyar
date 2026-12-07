import 'package:flutter_test/flutter_test.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:tarazyar/company_admin/banking/application/company_admin_banking_provider.dart';
import 'package:tarazyar/shared/data/company_cash_history.dart';

void main() {
  test('ثبت‌های دوره بعد از تأیید نهایی مشاور در نمودار مدیرعامل می‌آیند', () {
    final history = CompanyCashHistory([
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
        'petty_cash_periods': [
          {'closing_balance': 400000},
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
      {
        'year': 1405,
        'month': 4,
        'status': 'submitted_to_consultant',
        'cash_box_periods': [
          {'closing_balance': 1800000},
        ],
      },
      {
        'year': 1405,
        'month': 8,
        'status': 'closed',
        'bank_account_periods': [
          {'bank_account_id': 'bank-a', 'closing_balance': 7000000},
        ],
      },
      {'year': 1405, 'month': 12, 'status': 'open'},
    ]);
    CompanyAdminBankingData build() => CompanyAdminBankingData.fromHistory(
      history: history,
      bankAccounts: [
        {'id': 'bank-a', 'bank_name': 'مسکن', 'account_number': '00001234'},
      ],
      receivedChecks: [
        {'due_date': '2026-04-28', 'amount': 700000, 'status': 'pending'},
      ],
      paidChecks: [
        {'due_date': '2026-08-29', 'amount': 900000, 'status': 'pending'},
        {'due_date': '2026-09-25', 'amount': 123, 'status': 'cancelled'},
      ],
      loans: [
        {'remaining_amount': 2400000},
      ],
      today: Jalali(1405, 9, 15),
    );

    final before = build();
    expect(before.months, [
      (year: 1405, month: 1),
      (year: 1405, month: 2),
      (year: 1405, month: 6),
    ]);
    expect(before.bankBalanceSeries.single.bankName, 'مسکن ****1234');
    expect(before.bankBalanceSeries.single.values, [12000000.20, null, null]);
    expect(before.bankDebitTotals, [15000000.30, null, null]);
    expect(before.bankLedgerBalances, [12000000.20, null, null]);
    expect(before.bankCredits.last, isNull);
    expect(before.cashBoxBalances, [1000000, null, null]);
    expect(before.pettyCashBalances, everyElement(isNull));
    expect(before.paidCheckValues, [null, null, 900000]);
    expect(before.receivedCheckValues, [null, 700000, null]);
    expect(before.loanBalances, everyElement(isNull));
    expect(before.currentLoanBalance, 2400000);
    expect(before.balanceMonth, (year: 1405, month: 1));
    expect(before.totalLiquidity, 13000000.20);

    history.periods[1]['status'] = 'approved';
    final after = build();
    expect(after.months, before.months);
    expect(after.bankBalanceSeries.single.values, [
      12000000.20,
      14000000,
      null,
    ]);
    expect(after.pettyCashBalances, [null, 400000, null]);
    expect(after.loanBalances, [null, 2200000, null]);
    expect(after.balanceMonth, (year: 1405, month: 2));
    expect(after.totalLiquidity, 14400000);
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
