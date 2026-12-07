import 'package:flutter_test/flutter_test.dart';
import 'package:tarazyar/accountant/banking/application/accountant_banking_dashboard_provider.dart';
import 'package:tarazyar/shared/data/company_cash_history.dart';

void main() {
  test('نمای کلی حسابدار ماندهٔ همهٔ دوره‌های ثبت‌شده را جمع می‌کند', () {
    final history = CompanyCashHistory([
      {
        'month': 1,
        'bank_account_periods': [
          {
            'bank_account_id': 'a',
            'closing_balance': '2567444425.25',
            'discrepancy': '50.10',
          },
          {
            'bank_account_id': 'b',
            'closing_balance': 588199229,
            'discrepancy': 0,
          },
        ],
        'cash_box_periods': [
          {'cash_box_id': 'box', 'closing_balance': 120.10},
        ],
        'petty_cash_periods': [
          {'petty_cash_id': 'petty', 'closing_balance': 50},
        ],
      },
      {
        'month': 2,
        'bank_account_periods': [
          {
            'bank_account_id': 'a',
            'closing_balance': 1000000000.50,
            'discrepancy': -10.20,
          },
        ],
        'cash_box_periods': [
          {'cash_box_id': 'box', 'closing_balance': 200.20},
        ],
        'petty_cash_periods': [
          {'petty_cash_id': 'petty', 'closing_balance': 70.40},
        ],
      },
      {'month': 12, 'title': 'اسفند', 'status': 'open'},
    ]);

    final data = AccountantBankingDashboardData.fromHistory(
      history: history,
      bankAccounts: [
        {'id': 'a', 'bank_name': 'مسکن'},
        {'id': 'b', 'bank_name': 'مسکن'},
      ],
      cashBoxes: [
        {'id': 'box', 'box_name': 'صندوق دفتر'},
      ],
      pettyCashAccounts: [
        {'id': 'petty', 'name': 'تنخواه دفتر'},
      ],
      receivedChecks: [
        {'amount': 950},
      ],
      paidChecks: [
        {'amount': 600},
      ],
      loans: [
        {'bank_name': 'مسکن', 'remaining_amount': 5000},
      ],
    );

    expect(data.totalBankBalance, 4155643654.75);
    expect(data.banks.map((account) => account.balance), [
      3567444425.75,
      588199229,
    ]);
    expect(data.discrepancies.first.amount, 39.90);
    expect(data.totalCashBalance, 320.30);
    expect(data.cashBoxes.single.name, 'صندوق دفتر');
    expect(data.cashBoxes.single.balance, 320.30);
    expect(data.totalPettyCashBalance, 120.40);
    expect(data.pettyCash.single.balance, 120.40);
    expect(data.receivedChecksTotal, 950);
    expect(data.paidChecksTotal, 600);
    expect(data.totalBankDebt, 5000);
  });
}
