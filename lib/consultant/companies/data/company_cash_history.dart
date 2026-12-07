import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';

class CompanyCashHistory {
  CompanyCashHistory(this.periods);

  final List<Map<String, dynamic>> periods;
  late final bank = _allRows('bank_account_periods');
  late final cash = _allRows('cash_box_periods');
  late final petty = _allRows('petty_cash_periods');

  Iterable<Map<String, dynamic>> get recordedPeriods => periods.where(
    (period) => const [
      'bank_account_periods',
      'cash_box_periods',
      'petty_cash_periods',
    ].any((key) => _rows(period[key]).isNotEmpty),
  );

  static double closingTotal(Iterable<Map<String, dynamic>> rows) =>
      rows.fold<int>(
        0,
        (total, row) =>
            total + accountingCents(_amount(row['closing_balance'])),
      ) /
      100;

  double get latestLiquidity {
    final period = recordedPeriods.lastOrNull;
    if (period == null) return 0;
    return closingTotal([
      ..._rows(period['bank_account_periods']),
      ..._rows(period['cash_box_periods']),
      ..._rows(period['petty_cash_periods']),
    ]);
  }

  List<Map<String, dynamic>> _allRows(String key) => [
    for (final period in periods) ..._rows(period[key]),
  ];

  static Iterable<Map<String, dynamic>> _rows(dynamic value) =>
      value is List ? value.cast<Map<String, dynamic>>() : const [];

  static num _amount(dynamic value) {
    final amount = num.tryParse('$value');
    return amount != null && amount.isFinite ? amount : 0;
  }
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
          'cash_box_periods(period_id,closing_balance,discrepancy),'
          'petty_cash_periods(period_id,closing_balance,discrepancy)',
        )
        .eq('company_id', companyId)
        .order('year', ascending: true)
        .order('month', ascending: true)
        .order('id', ascending: true)
        .range(start, start + pageSize - 1);
    periods.addAll(page);
    if (page.length < pageSize) return CompanyCashHistory(periods);
  }
}
