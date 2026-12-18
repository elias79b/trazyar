import 'package:flutter_test/flutter_test.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:tarazyar/accountant/banking/application/accountant_banking_dashboard_provider.dart';
import 'package:tarazyar/shared/data/company_cash_history.dart';

void main() {
  test('ماندهٔ دفاتر هر دوره از همان دوره محاسبه می‌شود', () {
    final data = AccountantBankingDashboardData.fromHistory(
      history: CompanyCashHistory([
        {
          'id': 'first',
          'year': 1405,
          'month': 1,
          'status': 'approved',
          'bank_account_periods': [
            {
              'bank_account_id': 'a',
              'opening_balance': 2000.25,
              'debit_turnover': 900,
              'credit_turnover': 300,
              'closing_balance': '2600.25',
            },
          ],
        },
        {
          'id': 'second',
          'year': 1405,
          'month': 2,
          'status': 'approved',
          'loan_closing_balance': 2000,
          'bank_account_periods': [
            {
              'bank_account_id': 'a',
              'opening_balance': 2600.25,
              'debit_turnover': 100,
              'credit_turnover': 500,
              'closing_balance': 2100,
            },
            {
              'bank_account_id': 'b',
              'opening_balance': 0,
              'debit_turnover': 400,
              'credit_turnover': 700,
            },
          ],
          'cash_box_periods': [
            {'closing_balance': 80},
          ],
        },
        {
          'id': 'waiting',
          'year': 1405,
          'month': 3,
          'status': 'submitted_to_consultant',
          'loan_closing_balance': 8000,
          'bank_account_periods': [
            {'bank_account_id': 'a', 'opening_balance': 9000},
          ],
        },
        {'id': 'empty', 'year': 1405, 'month': 12},
      ]),
      bankAccounts: [
        {'id': 'a', 'bank_name': 'مسکن', 'account_number': '0012345678'},
        {'id': 'b', 'bank_name': 'مسکن', 'account_number': '0098765432'},
      ],
      cashBoxes: const [],
      pettyCashAccounts: const [],
      receivedChecks: [
        {
          'amount': 950,
          'due_date': Jalali(1405, 2, 8).toDateTime().toIso8601String(),
        },
        {
          'amount': 300,
          'due_date': Jalali(1405, 3, 5).toDateTime().toIso8601String(),
        },
      ],
      paidChecks: const [],
      loans: [
        {'bank_name': 'مسکن', 'remaining_amount': 5000},
      ],
    );

    expect(data.periods.map((period) => period.id), ['first', 'second']);
    expect(data.periods.first.bankBalance, 2600.25);
    final selected = data.defaultPeriod!;
    expect(selected.id, 'second');
    expect(selected.bankBalance, 1900.25);
    expect(selected.banks.map((bank) => bank.label), [
      'مسکن\n0012345678',
      'مسکن\n0098765432',
    ]);
    expect(selected.banks.map((bank) => bank.ledger), [2200.25, -300]);
    expect(selected.banks.map((bank) => bank.statement), [2100, null]);
    expect(selected.cashBalance, 80);
    expect(selected.loanBalance, 2000);
    expect(data.receivedChecks, 950);
    expect(data.paidChecks, isNull);
    expect(data.totalBankDebt, 5000);
  });
}
