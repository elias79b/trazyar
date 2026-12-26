import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/data/company_financial_movements.dart';

final expenseMonthlyReportProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>(
      (ref, companyId) => loadCompanyFinancialRows(
        Supabase.instance.client,
        companyId,
        CompanyMovement.expense,
      ),
    );

class ExpenseMonthlyReportData {
  ExpenseMonthlyReportData(Iterable<Map<String, dynamic>> rows) {
    final grouped = <(String, String, String), int>{};
    for (final row in rows) {
      final key = (
        row['category_id']?.toString() ?? '',
        row['title']?.toString() ?? 'بدون سرفصل',
        row['expense_type']?.toString() ?? 'operational',
      );
      final cents = companyFinancialCents(row, CompanyMovement.expense);
      grouped.update(key, (total) => total + cents, ifAbsent: () => cents);
    }
    categories = [
      for (final entry in grouped.entries)
        ExpenseMonthlyReportCategory(
          categoryName: entry.key.$2,
          expenseType: entry.key.$3,
          amount: entry.value / 100,
        ),
    ]..sort((a, b) => b.amount.compareTo(a.amount));
    final sums = grouped.entries;
    final totalCents = sums.fold<int>(0, (total, entry) => total + entry.value);
    final nonOperationalCents = sums
        .where((entry) => entry.key.$3 == 'non_operational')
        .fold<int>(0, (total, entry) => total + entry.value);
    total = totalCents / 100;
    operational = (totalCents - nonOperationalCents) / 100;
    nonOperational = nonOperationalCents / 100;
  }

  late final double total;
  late final double operational;
  late final double nonOperational;
  late final List<ExpenseMonthlyReportCategory> categories;

  double get operationalPercent => total <= 0 ? 0 : operational / total * 100;
  double get nonOperationalPercent =>
      total <= 0 ? 0 : nonOperational / total * 100;
  int get categoryCount => categories.length;
}

class ExpenseMonthlyReportCategory {
  const ExpenseMonthlyReportCategory({
    required this.categoryName,
    required this.expenseType,
    required this.amount,
  });

  final String categoryName;
  final String expenseType;
  final double amount;

  bool get isOperational => expenseType != 'non_operational';
  bool get isNonOperational => expenseType == 'non_operational';
}
