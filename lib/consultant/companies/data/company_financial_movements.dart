import 'package:shamsi_date/shamsi_date.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';

enum CompanyMovement { income, expense }

typedef CompanyFinancialRows =
    ({
      List<Map<String, dynamic>> rows,
      List<Map<String, dynamic>> historicalRows,
    });

Future<CompanyFinancialRows> loadCompanyFinancialRows(
  SupabaseClient client,
  String companyId,
  CompanyMovement movement,
) async {
  final income = movement == CompanyMovement.income;
  final prefix = movement.name;
  final dateColumn = '${prefix}_date';
  final categoryTable = '${prefix}_categories';
  final periodTable = '${prefix}_fiscal_periods';
  final categoryFields = income ? 'id,name' : 'id,name,expense_type';
  final results = await Future.wait([
    _loadRows(
      client,
      companyId,
      '${prefix}_recognitions',
      'id,category_id,amount,description,$categoryTable($categoryFields),'
          '$periodTable!inner(year,month)',
    ),
    _loadRows(
      client,
      companyId,
      income ? 'income_records' : 'expenses',
      '*, $categoryTable($categoryFields)',
    ),
  ]);
  final recognized = <Map<String, dynamic>>[];
  final recognizedPeriods = <(int, int)>{};
  for (final entry in results.first) {
    final period = entry[periodTable];
    if (period is! Map) continue;
    final fiscalMonth = companyFinancialMonth(entry, movement);
    if (fiscalMonth == null) continue;
    final (year, month) = fiscalMonth;
    recognizedPeriods.add(fiscalMonth);
    final category = entry[categoryTable];
    recognized.add({
      ...entry,
      'title': category is Map ? category['name'] : null,
      if (!income && category is Map) 'expense_type': category['expense_type'],
      dateColumn: Jalali(year, month, 1).toDateTime().toIso8601String(),
    });
  }
  final historical = results.last;
  return (
    rows: [
      ...recognized,
      // در ماه دارای سند شناسایی، ثبت‌های قدیمی دوباره در جمع نمی‌آیند.
      for (final row in historical)
        if (!recognizedPeriods.contains(companyFinancialMonth(row, movement)))
          row,
    ],
    historicalRows: historical,
  );
}

Future<List<Map<String, dynamic>>> _loadRows(
  SupabaseClient client,
  String companyId,
  String table,
  String columns,
) async {
  const pageSize = 100;
  final rows = <Map<String, dynamic>>[];
  for (var offset = 0; ; offset += pageSize) {
    final batch = await client
        .from(table)
        .select(columns)
        .eq('company_id', companyId)
        .order('id')
        .range(offset, offset + pageSize - 1);
    rows.addAll(batch);
    if (batch.length < pageSize) return rows;
  }
}

(int, int)? companyFinancialMonth(
  Map<String, dynamic> row,
  CompanyMovement movement,
) {
  final period = row['${movement.name}_fiscal_periods'];
  if (period is Map) {
    final year = int.tryParse('${period['year']}');
    final month = int.tryParse('${period['month']}');
    if (year != null &&
        year > 0 &&
        month != null &&
        month >= 1 &&
        month <= 12) {
      return (year, month);
    }
  }
  for (final field in ['${movement.name}_date', 'date', 'created_at']) {
    final date = DateTime.tryParse('${row[field]}');
    if (date == null) continue;
    final jalali = Jalali.fromDateTime(date);
    return (jalali.year, jalali.month);
  }
  return null;
}

int companyFinancialCents(Map<String, dynamic> row, CompanyMovement movement) {
  for (final key in ['amount', 'total_amount', '${movement.name}_amount']) {
    final value = num.tryParse('${row[key]}');
    if (value != null && value.isFinite) return accountingCents(value);
  }
  return 0;
}

Map<(int, int), int> companyMonthlyFinancialCents(
  Iterable<Map<String, dynamic>> rows,
  CompanyMovement movement,
) {
  final totals = <(int, int), int>{};
  for (final row in rows) {
    final month = companyFinancialMonth(row, movement);
    if (month == null) continue;
    final amount = companyFinancialCents(row, movement);
    totals.update(month, (total) => total + amount, ifAbsent: () => amount);
  }
  return totals;
}
