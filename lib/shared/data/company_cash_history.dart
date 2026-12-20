import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';
import 'package:tarazyar/shared/domain/finalized_financial_period.dart';

class CompanyCashHistory {
  CompanyCashHistory(this.periods);

  final List<Map<String, dynamic>> periods;
  CompanyCashHistory get approved => CompanyCashHistory([
    for (final period in periods)
      if (period['status'] == finalizedCashPeriodStatus) period,
  ]);
  late final fiscalMonths = {
    for (final period in periods)
      (int.tryParse('${period['year']}'), int.tryParse('${period['month']}')),
  };
  late final bank = _allRows('bank_account_periods');
  late final cash = _allRows('cash_box_periods');
  late final petty = _allRows('petty_cash_periods');

  Iterable<Map<String, dynamic>> get recordedPeriods => periods.where(
    (period) => const [
      'bank_account_periods',
      'cash_box_periods',
      'petty_cash_periods',
    ].any((key) => rowsFor(period, key).isNotEmpty),
  );

  static double closingTotal(Iterable<Map<String, dynamic>> rows) =>
      rows.fold<int>(
        0,
        (total, row) =>
            total + accountingCents(_amount(row['closing_balance'])),
      ) /
      100;

  static double bankLedger(Map<String, dynamic> row) => bankLedgerBalance(
    _amount(row['opening_balance']),
    _amount(row['debit_turnover']),
    _amount(row['credit_turnover']),
  );

  double get latestLiquidity {
    final period = recordedPeriods.lastOrNull;
    if (period == null) return 0;
    return closingTotal([
      ...rowsFor(period, 'bank_account_periods'),
      ...rowsFor(period, 'cash_box_periods'),
      ...rowsFor(period, 'petty_cash_periods'),
    ]);
  }

  List<CashPeriodBalance> get closingBalances {
    final balances = <CashPeriodBalance>[];
    for (final period in recordedPeriods) {
      if (period['status'] != finalizedCashPeriodStatus) continue;
      final year = int.tryParse('${period['year']}');
      final month = int.tryParse('${period['month']}');
      if (year == null || month == null || month < 1 || month > 12) continue;
      balances.add(
        CashPeriodBalance(
          year: year,
          month: month,
          bank: closingTotal(rowsFor(period, 'bank_account_periods')),
          cash: closingTotal(rowsFor(period, 'cash_box_periods')),
          petty: closingTotal(rowsFor(period, 'petty_cash_periods')),
        ),
      );
    }
    return balances..sort((a, b) => a.order.compareTo(b.order));
  }

  List<BankAccountShare> bankAccountShares(
    List<Map<String, dynamic>> accounts,
  ) {
    final metadata = {
      for (final account in accounts) account['id']?.toString(): account,
    };
    final amounts = <String, int>{};
    for (final row in bank) {
      final id = row['bank_account_id'].toString();
      final amount = accountingCents(_amount(row['closing_balance']));
      amounts.update(id, (total) => total + amount, ifAbsent: () => amount);
    }

    final total = amounts.values.fold<int>(0, (sum, amount) => sum + amount);
    final ranked =
        amounts.entries.toList()..sort((a, b) {
          final byAmount = b.value.compareTo(a.value);
          return byAmount == 0 ? a.key.compareTo(b.key) : byAmount;
        });
    return [
      for (final entry in ranked)
        BankAccountShare(
          bankName: _label(metadata[entry.key]?['bank_name'], 'بانک'),
          accountNumber: _label(
            metadata[entry.key]?['account_number'],
            'شماره حساب ثبت نشده',
          ),
          percent: total == 0 ? 0 : entry.value / total * 100,
        ),
    ];
  }

  static String _label(Object? value, String fallback) {
    final label = value?.toString().trim() ?? '';
    return label.isEmpty ? fallback : label;
  }

  List<Map<String, dynamic>> _allRows(String key) => [
    for (final period in periods) ...rowsFor(period, key),
  ];

  static List<Map<String, dynamic>> rowsFor(
    Map<String, dynamic>? period,
    String key,
  ) {
    final rows = period?[key];
    return rows is List ? rows.cast<Map<String, dynamic>>() : const [];
  }

  static num _amount(dynamic value) {
    final amount = num.tryParse('$value');
    return amount != null && amount.isFinite ? amount : 0;
  }
}

class CashPeriodBalance {
  const CashPeriodBalance({
    required this.year,
    required this.month,
    required this.bank,
    required this.cash,
    required this.petty,
  });

  final int year;
  final int month;
  final double bank;
  final double cash;
  final double petty;

  int get order => year * 12 + month;
  // نقدینگی، جمع سه مانده در پایان همان دورهٔ مالی است.
  double get total =>
      (accountingCents(bank) + accountingCents(cash) + accountingCents(petty)) /
      100;
}

// چک دورهٔ مستقل ندارد و در نمودار به ماه مالی سررسید نسبت داده می‌شود.
Iterable<Map<String, dynamic>> checksInFinalizedCashMonths(
  Iterable<Map<String, dynamic>> checks,
  CompanyCashHistory approvedHistory,
) sync* {
  for (final check in checks) {
    if (check['status'] == 'cancelled') continue;
    final due = DateTime.tryParse('${check['due_date']}');
    if (due == null) continue;
    final fiscalDate = Jalali.fromDateTime(due);
    if (approvedHistory.fiscalMonths.contains((
      fiscalDate.year,
      fiscalDate.month,
    ))) {
      yield check;
    }
  }
}

class BankAccountShare {
  const BankAccountShare({
    required this.bankName,
    required this.accountNumber,
    required this.percent,
  });

  final String bankName;
  final String accountNumber;
  final double percent;

  String get label => '$bankName\n$accountNumber';
}

Future<CompanyCashHistory> loadCompanyCashHistory(
  SupabaseClient client,
  String companyId,
) async {
  const pageSize = 100;
  final periods = <Map<String, dynamic>>[];
  // صفحه‌بندی روی دوره است تا جمع مانده به سقف پاسخ API محدود نشود.
  for (var start = 0; ; start += pageSize) {
    final page = await client
        .from('cash_fiscal_periods')
        .select(
          'id,year,month,status,loan_closing_balance,'
          'bank_account_periods(period_id,bank_account_id,opening_balance,closing_balance,debit_turnover,credit_turnover,discrepancy),'
          'cash_box_periods(period_id,cash_box_id,closing_balance,discrepancy),'
          'petty_cash_periods(period_id,petty_cash_id,closing_balance,discrepancy)',
        )
        .eq('company_id', companyId)
        .eq('status', finalizedCashPeriodStatus)
        .order('year', ascending: true)
        .order('month', ascending: true)
        .order('id', ascending: true)
        .range(start, start + pageSize - 1);
    periods.addAll(page);
    if (page.length < pageSize) return CompanyCashHistory(periods);
  }
}
