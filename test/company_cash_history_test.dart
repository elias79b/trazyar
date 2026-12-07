import 'package:flutter_test/flutter_test.dart';
import 'package:tarazyar/consultant/companies/data/company_cash_history.dart';

void main() {
  test('ماندهٔ تجمیعی تمام دوره‌ها و ماندهٔ آخرین دوره مستقل‌اند', () {
    final history = CompanyCashHistory([
      {
        'bank_account_periods': [
          {'closing_balance': '100.25'},
        ],
        'cash_box_periods': [
          {'closing_balance': 30},
        ],
      },
      {
        'bank_account_periods': [
          {'closing_balance': 200.5},
        ],
        'petty_cash_periods': [
          {'closing_balance': 12.25},
        ],
      },
      {'bank_account_periods': []},
    ]);

    expect(history.recordedPeriods.length, 2);
    expect(CompanyCashHistory.closingTotal(history.bank), 300.75);
    expect(CompanyCashHistory.closingTotal(history.cash), 30);
    expect(CompanyCashHistory.closingTotal(history.petty), 12.25);
    expect(history.latestLiquidity, 212.75);
  });
}
