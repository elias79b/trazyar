import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/data/company_financial_movements.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';

final expenseDashboardProvider = FutureProvider.autoDispose
    .family<ExpenseDashboardData, String>((ref, companyId) async {
      final financialRows = await loadCompanyFinancialRows(
        Supabase.instance.client,
        companyId,
        CompanyMovement.expense,
      );
      final today = Jalali.now();
      return ExpenseDashboardData.fromRows(
        financialRows,
        year: today.year,
        month: today.month,
      );
    });

typedef ExpenseCategoryChange =
    ({String name, bool isOperational, double percent});

class ExpenseDashboardData {
  const ExpenseDashboardData._({
    required this.currentYear,
    required this.currentMonth,
    required this.currentMonthExpense,
    required this.monthlyGrowth,
    required this.operationalExpense,
    required this.nonOperationalExpense,
    required this.expenseCount,
    required this.categorySummaries,
    required this.monthlySummaries,
    required this.categoryChanges,
    required this.continuousGrowth,
  });

  final int currentYear;
  final int currentMonth;
  final double? currentMonthExpense;
  final double? monthlyGrowth;
  final double operationalExpense;
  final double nonOperationalExpense;
  final int expenseCount;
  final List<ExpenseCategorySummary> categorySummaries;
  final List<ExpenseMonthlySummary> monthlySummaries;
  final List<ExpenseCategoryChange> categoryChanges;
  final List<ExpenseCategoryChange> continuousGrowth;

  ExpenseMonthlySummary? get latest => monthlySummaries.lastOrNull;
  double get totalExpense => latest?.total ?? 0;
  double get approvedTotal => monthlySummaries.fold<int>(
    0,
    (total, period) => total + accountingCents(period.total),
  ) / 100;
  double get operationalShare => _share(operationalExpense, totalExpense);
  double get nonOperationalShare => _share(nonOperationalExpense, totalExpense);

  factory ExpenseDashboardData.fromRows(
    Iterable<Map<String, dynamic>> rows, {
    required int year,
    required int month,
  }) {
    const movement = CompanyMovement.expense;
    final current = _monthIndex(year, month);
    final byMonth = <int, Map<String, int>>{};
    final identities = <String, (String, bool)>{};
    var count = 0;
    for (final row in rows) {
      final date = companyFinancialMonth(row, movement);
      if (date == null) continue;
      final index = _monthIndex(date.$1, date.$2);
      if (index > current) continue;
      final category = row['expense_categories'];
      final details = category is Map ? category : const {};
      final name = (details['name'] ?? row['title'] ?? 'بدون سرفصل').toString();
      final id = (row['category_id'] ?? details['id'] ?? name).toString();
      final isOperational =
          (details['expense_type'] ?? row['expense_type']) != 'non_operational';
      identities[id] = (name, isOperational);
      final categories = byMonth.putIfAbsent(index, () => {});
      final amount = companyFinancialCents(row, movement);
      categories.update(id, (total) => total + amount, ifAbsent: () => amount);
      count++;
    }

    final totals = {
      for (final item in byMonth.entries)
        item.key: item.value.values.fold<int>(
          0,
          (total, amount) => total + amount,
        ),
    };
    final indices = totals.keys.toList()..sort();
    final reportingIndex = indices.lastOrNull ?? current;
    final latestCategories = byMonth[reportingIndex] ?? const <String, int>{};
    final latestTotal = totals[reportingIndex] ?? 0;
    final monthlySeries = [
      for (final index in indices)
        ExpenseMonthlySummary(
          year: index ~/ 12,
          month: index % 12 + 1,
          total: totals[index]! / 100,
          growth: _growth(totals[index], totals[index - 1]),
        ),
    ];
    final summaries = [
      for (final row in latestCategories.entries)
        ExpenseCategorySummary(
          name: identities[row.key]!.$1,
          isOperational: identities[row.key]!.$2,
          amount: row.value / 100,
          percentage: _share(row.value, latestTotal),
        ),
    ]..sort((a, b) => b.amount.compareTo(a.amount));

    final previous = byMonth[reportingIndex - 1];
    final firstOfThree = byMonth[reportingIndex - 2];
    final categoryChanges = <ExpenseCategoryChange>[];
    final continuousGrowth = <ExpenseCategoryChange>[];
    if (previous != null) {
      for (final entry in previous.entries) {
        final last = latestCategories[entry.key] ?? 0;
        final change = _growth(last, entry.value);
        final (name, isOperational) = identities[entry.key]!;
        if (change != null) {
          categoryChanges.add((
            name: name,
            isOperational: isOperational,
            percent: change,
          ));
        }

        // در سه ماه متوالی، مبلغ باید در هر مقایسه بیشتر از ماه قبل باشد.
        final first = firstOfThree?[entry.key] ?? 0;
        if (first > 0 && entry.value > first && last > entry.value) {
          continuousGrowth.add((
            name: name,
            isOperational: isOperational,
            percent: _growth(last, first)!,
          ));
        }
      }
    }
    categoryChanges.sort((a, b) => b.percent.abs().compareTo(a.percent.abs()));
    continuousGrowth.sort((a, b) => b.percent.compareTo(a.percent));
    final operational = latestCategories.entries
        .where((entry) => identities[entry.key]!.$2)
        .fold<int>(0, (total, entry) => total + entry.value);

    return ExpenseDashboardData._(
      currentYear: year,
      currentMonth: month,
      currentMonthExpense:
          totals[current] == null ? null : totals[current]! / 100,
      monthlyGrowth: _growth(totals[current], totals[current - 1]),
      operationalExpense: operational / 100,
      nonOperationalExpense: (latestTotal - operational) / 100,
      expenseCount: count,
      categorySummaries: summaries,
      monthlySummaries: monthlySeries,
      categoryChanges: categoryChanges,
      continuousGrowth: continuousGrowth,
    );
  }
}

class ExpenseCategorySummary {
  const ExpenseCategorySummary({
    required this.name,
    required this.isOperational,
    required this.amount,
    required this.percentage,
  });

  final String name;
  final bool isOperational;
  final double amount;
  final double percentage;
  String get categoryName => name;
}

class ExpenseMonthlySummary {
  const ExpenseMonthlySummary({
    required this.year,
    required this.month,
    required this.total,
    required this.growth,
  });

  final int year;
  final int month;
  final double total;
  final double? growth;
}

int _monthIndex(int year, int month) => year * 12 + month - 1;

double? _growth(int? amount, int? previous) =>
    amount == null || previous == null || previous <= 0
        ? null
        : (amount - previous) / previous * 100;

double _share(num amount, num total) => total > 0 ? amount / total * 100 : 0;
