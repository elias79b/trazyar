import 'package:shamsi_date/shamsi_date.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
    client
        .from('${prefix}_recognitions')
        .select(
          'id, amount, description, $categoryTable($categoryFields), '
          '$periodTable!inner(year,month)',
        )
        .eq('company_id', companyId),
    client
        .from(income ? 'income_records' : 'expenses')
        .select('*, $categoryTable($categoryFields)')
        .eq('company_id', companyId),
  ]);
  final recognized = <Map<String, dynamic>>[];
  final recognizedPeriods = <(int, int)>{};
  for (final entry in results.first) {
    final period = entry[periodTable];
    if (period is! Map) continue;
    final year = period['year'];
    final month = period['month'];
    if (year is! int || month is! int || month < 1 || month > 12) continue;
    recognizedPeriods.add((year, month));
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
        if (!recognizedPeriods.contains(_fiscalMonth(row[dateColumn]))) row,
    ],
    historicalRows: historical,
  );
}

(int, int)? _fiscalMonth(dynamic value) {
  final date = DateTime.tryParse(value?.toString() ?? '');
  if (date == null) return null;
  final jalali = Jalali.fromDateTime(date);
  return (jalali.year, jalali.month);
}
