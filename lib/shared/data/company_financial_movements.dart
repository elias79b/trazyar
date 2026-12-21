import 'package:shamsi_date/shamsi_date.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';
import 'package:tarazyar/shared/domain/finalized_financial_period.dart';

enum CompanyMovement { income, expense }

// نمودارها و گزارش‌های نهایی از فیلتر تأیید مشاور استفاده می‌کنند.
Future<List<Map<String, dynamic>>> loadCompanyFinancialRows(
  SupabaseClient client,
  String companyId,
  CompanyMovement movement, {
  bool finalizedOnly = true,
}) async {
  final income = movement == CompanyMovement.income;
  final prefix = movement.name;
  final dateColumn = '${prefix}_date';
  final categoryTable = '${prefix}_categories';
  final periodTable = '${prefix}_fiscal_periods';
  final categoryFields =
      income ? 'id,name,category_type' : 'id,name,expense_type';
  final recognized = <Map<String, dynamic>>[];
  const pageSize = 100;
  for (var offset = 0; ; offset += pageSize) {
    final companyRows = client
        .from('${prefix}_recognitions')
        .select(
          'id,company_id,fiscal_period_id,category_id,amount,description,$categoryTable($categoryFields),'
          '$periodTable!inner(year,month,status)',
        )
        .eq('company_id', companyId);
    final visibleRows =
        finalizedOnly
            ? companyRows.inFilter(
              '$periodTable.status',
              finalizedFiscalPeriodStatuses,
            )
            : companyRows;
    final batch = await visibleRows
        .order('id')
        .range(offset, offset + pageSize - 1);
    for (final entry in batch) {
      final period = entry[periodTable];
      if (period is! Map ||
          (finalizedOnly &&
              !finalizedFiscalPeriodStatuses.contains(period['status']))) {
        continue;
      }
      final fiscalMonth = companyFinancialMonth(entry, movement);
      if (fiscalMonth == null) continue;
      final (year, month) = fiscalMonth;
      final category = entry[categoryTable];
      recognized.add({
        ...entry,
        'title': category is Map ? category['name'] : null,
        if (!income && category is Map)
          'expense_type': category['expense_type'],
        dateColumn: Jalali(year, month, 1).toDateTime().toIso8601String(),
      });
    }
    if (batch.length < pageSize) return recognized;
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
