import 'package:flutter_test/flutter_test.dart';
import 'package:tarazyar/consultant/companies/data/company_cash_history.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';

void main() {
  test('سهم دو حساب هم‌نام با شمارهٔ حساب جداگانه محاسبه می‌شود', () {
    final history = CompanyCashHistory([
      {
        'bank_account_periods': [
          {'bank_account_id': 'a', 'closing_balance': '30.25'},
          {'bank_account_id': 'b', 'closing_balance': 50},
        ],
      },
      {
        'bank_account_periods': [
          {'bank_account_id': 'a', 'closing_balance': 19.75},
        ],
      },
    ]);

    final shares = history.bankAccountShares([
      {'id': 'a', 'bank_name': 'بانک مسکن', 'account_number': '001234567890'},
      {'id': 'b', 'bank_name': 'بانک مسکن', 'account_number': '009876543210'},
    ]);
    expect(shares.map((share) => share.label), [
      'بانک مسکن\n001234567890',
      'بانک مسکن\n009876543210',
    ]);
    expect(shares.map((share) => share.percent), [50, 50]);
  });

  test('ماندهٔ اول دوره در جمع بدهکار و ماندهٔ دفاتر لحاظ می‌شود', () {
    const opening = 5290887253;
    const debit = 7214554725;
    const credit = 9241602973;
    expect(bankDebitTotal(opening, debit), 12505441978);
    expect(bankLedgerBalance(opening, debit, credit), 3263839005);
    expect(bankLedgerBalance(70.25, 30.75, 120.5), -19.5);
  });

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
