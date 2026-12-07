import 'package:supabase_flutter/supabase_flutter.dart';

typedef CompanyCashSnapshot =
    ({
      List<Map<String, dynamic>> bank,
      List<Map<String, dynamic>> cash,
      List<Map<String, dynamic>> petty,
    });

Future<CompanyCashSnapshot> loadCompanyCashSnapshot(
  SupabaseClient client,
  String companyId,
) async {
  final periods = await client
      .from('cash_fiscal_periods')
      .select(
        'bank_account_periods(closing_balance), '
        'cash_box_periods(closing_balance), petty_cash_periods(closing_balance)',
      )
      .eq('company_id', companyId)
      .order('year', ascending: false)
      .order('month', ascending: false);
  for (final row in periods) {
    final bank = _balances(row['bank_account_periods']);
    final cash = _balances(row['cash_box_periods']);
    final petty = _balances(row['petty_cash_periods']);
    if (bank.isNotEmpty || cash.isNotEmpty || petty.isNotEmpty) {
      return (bank: bank, cash: cash, petty: petty);
    }
  }
  const empty = <Map<String, dynamic>>[];
  return (bank: empty, cash: empty, petty: empty);
}

List<Map<String, dynamic>> _balances(dynamic value) =>
    value is List ? List<Map<String, dynamic>>.from(value) : const [];
