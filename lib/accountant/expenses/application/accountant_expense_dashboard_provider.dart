import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/data/company_financial_movements.dart';
import 'package:tarazyar/shared/domain/fiscal_quarters.dart';

final accountantExpenseDashboardProvider = FutureProvider.autoDispose
    .family<AccountantExpenseDashboardData, String>((ref, companyId) async {
      final rows = await loadCompanyFinancialRows(
        Supabase.instance.client,
        companyId,
        CompanyMovement.expense,
      );
      return AccountantExpenseDashboardData.fromFinalizedRows(rows);
    });

class AccountantExpenseDashboardData {
  const AccountantExpenseDashboardData({
    required this.totalExpense,
    required this.operationalTotal,
    required this.nonOperationalTotal,
    required this.categoryBreakdown,
    required this.quarterlyYear,
    required this.quarterlyAmounts,
  });

  final double totalExpense;
  final double operationalTotal;
  final double nonOperationalTotal;
  final List<AccountantExpenseCategoryBreakdown> categoryBreakdown;
  final int? quarterlyYear;
  final List<double?> quarterlyAmounts;

  double get operationalShare =>
      totalExpense == 0 ? 0 : operationalTotal / totalExpense * 100;
  double get nonOperationalShare =>
      totalExpense == 0 ? 0 : nonOperationalTotal / totalExpense * 100;
  bool get hasData => quarterlyYear != null;

  factory AccountantExpenseDashboardData.fromFinalizedRows(
    List<Map<String, dynamic>> rows,
  ) {
    // کارت‌ها و تفکیک سرفصل از مجموع همان ردیف‌های تأییدشده محاسبه می‌شوند.
    final grouped = <(String, String, String), int>{};
    final monthly = companyMonthlyFinancialCents(rows, CompanyMovement.expense);
    final year = monthly.keys.fold<int?>(
      null,
      (latest, period) =>
          latest == null || period.$1 > latest ? period.$1 : latest,
    );

    for (final row in rows) {
      final name = row['title']?.toString() ?? 'سرفصل نامشخص';
      final type = row['expense_type']?.toString() ?? 'operational';
      final key = (row['category_id']?.toString() ?? '', name, type);
      final cents = companyFinancialCents(row, CompanyMovement.expense);
      grouped.update(key, (total) => total + cents, ifAbsent: () => cents);
    }

    var total = 0;
    var nonOperational = 0;
    final breakdown = [
      for (final entry in grouped.entries)
        AccountantExpenseCategoryBreakdown(
          categoryName: entry.key.$2,
          expenseType: entry.key.$3,
          amount: entry.value / 100,
        ),
    ]..sort((a, b) => b.amount.compareTo(a.amount));
    for (final entry in grouped.entries) {
      total += entry.value;
      if (entry.key.$3 == 'non_operational') nonOperational += entry.value;
    }

    return AccountantExpenseDashboardData(
      totalExpense: total / 100,
      operationalTotal: (total - nonOperational) / 100,
      nonOperationalTotal: nonOperational / 100,
      categoryBreakdown: breakdown,
      quarterlyYear: year,
      quarterlyAmounts: fiscalQuarterAmounts(
        monthly.entries
            .where((entry) => entry.key.$1 == year)
            .map((entry) => (month: entry.key.$2, amount: entry.value / 100)),
      ),
    );
  }
}

class AccountantExpenseCategoryBreakdown {
  const AccountantExpenseCategoryBreakdown({
    required this.categoryName,
    required this.expenseType,
    required this.amount,
  });

  final String categoryName;
  final String expenseType;
  final double amount;
}
