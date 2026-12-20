import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/data/company_cash_history.dart';
import 'package:tarazyar/shared/data/company_financial_movements.dart';
import 'package:tarazyar/shared/domain/fiscal_chart_label.dart';

final companyAdminDashboardProvider = FutureProvider.autoDispose<
  CompanyAdminDashboardData
>((ref) async {
  final client = Supabase.instance.client;
  final authUser = client.auth.currentUser;
  if (authUser == null) throw StateError('کاربر وارد نشده است.');

  final (user, membership) =
      await (
        client
            .from('users')
            .select('id, full_name, email, role, is_active, avatar_url')
            .eq('id', authUser.id)
            .maybeSingle(),
        client
            .from('company_users')
            .select('company_id')
            .eq('user_id', authUser.id)
            .eq('role', 'company_admin')
            .eq('is_active', true)
            .maybeSingle(),
      ).wait;

  if (user == null ||
      user['role'] != 'company_admin' ||
      user['is_active'] != true) {
    throw StateError('حساب فعال مدیرعامل پیدا نشد.');
  }
  final companyId = membership?['company_id']?.toString();
  if (companyId == null)
    throw StateError('هیچ شرکتی برای مدیرعامل تخصیص داده نشده است.');

  final company =
      await client
          .from('companies')
          .select(
            'id, name, legal_name, national_id, phone, email, website, address, '
            'city, province, postal_code, logo_url, is_active',
          )
          .eq('id', companyId)
          .maybeSingle();

  if (company == null || company['is_active'] != true) {
    throw StateError('اطلاعات شرکت فعال پیدا نشد.');
  }

  final today = Jalali.now();
  final (
    incomeRows,
    expenseRows,
    cashHistory,
    incomePeriod,
    expensePeriod,
    cashPeriod,
    payables,
    receivables,
  ) = await (
        loadCompanyFinancialRows(client, companyId, CompanyMovement.income),
        loadCompanyFinancialRows(client, companyId, CompanyMovement.expense),
        loadCompanyCashHistory(client, companyId),
        _loadCurrentPeriod(client, companyId, 'income_fiscal_periods', today),
        _loadCurrentPeriod(client, companyId, 'expense_fiscal_periods', today),
        _loadCurrentPeriod(client, companyId, 'cash_fiscal_periods', today),
        client
            .from('payables')
            .select('id, carried_from_id, amount, status')
            .eq('company_id', companyId),
        client
            .from('income_receivables')
            .select('id, carried_from_id, amount, received_documents_amount')
            .eq('company_id', companyId),
      ).wait;

  final financials = CompanyAdminFinancialOverview.fromRows(
    incomeRows: incomeRows,
    expenseRows: expenseRows,
    cashHistory: cashHistory,
    today: today,
  );
  final payablesByStatus = <String, double>{};
  for (final row in _currentBalanceEntries(payables)) {
    final status = row['status']?.toString();
    if (status == null) continue;
    final amount = _toDouble(row['amount']);
    payablesByStatus.update(
      status,
      (sum) => sum + amount,
      ifAbsent: () => amount,
    );
  }
  final receivableBalance = _currentBalanceEntries(receivables).fold<double>(
    0,
    (sum, row) =>
        sum +
        _toDouble(row['amount']) -
        _toDouble(row['received_documents_amount']),
  );

  return CompanyAdminDashboardData(
    userId: user['id']?.toString() ?? authUser.id,
    userName: user['full_name']?.toString() ?? authUser.email ?? 'مدیرعامل',
    userEmail: user['email']?.toString() ?? authUser.email ?? '',
    avatarUrl: user['avatar_url']?.toString(),
    companyId: companyId,
    companyName: company['name']?.toString() ?? '',
    companyLegalName: company['legal_name']?.toString(),
    companyNationalId: company['national_id']?.toString(),
    companyPhone: company['phone']?.toString(),
    companyEmail: company['email']?.toString(),
    companyWebsite: company['website']?.toString(),
    companyAddress: company['address']?.toString(),
    companyCity: company['city']?.toString(),
    companyProvince: company['province']?.toString(),
    companyPostalCode: company['postal_code']?.toString(),
    companyLogoUrl: company['logo_url']?.toString(),
    currentYear: today.year,
    currentMonth: today.month,
    currentMonthTitle: fiscalMonthName(today.month),
    financials: financials,
    pendingPayables: payablesByStatus['pending'] ?? 0,
    paidPayables: payablesByStatus['paid'] ?? 0,
    cancelledPayables: payablesByStatus['cancelled'] ?? 0,
    receivables: receivableBalance,
    incomePeriodStatus: incomePeriod?['status']?.toString(),
    expensePeriodStatus: expensePeriod?['status']?.toString(),
    cashPeriodStatus: cashPeriod?['status']?.toString(),
    hasIncomePeriod: incomePeriod != null,
    hasExpensePeriod: expensePeriod != null,
    hasCashPeriod: cashPeriod != null,
  );
});

// وضعیت ماه جاری برای گردش کار است. مبالغ از آخرین دورهٔ دارای سند می‌آیند.
Future<Map<String, dynamic>?> _loadCurrentPeriod(
  SupabaseClient client,
  String companyId,
  String table,
  Jalali today,
) async {
  return client
      .from(table)
      .select('id, status')
      .eq('company_id', companyId)
      .eq('year', today.year)
      .eq('month', today.month)
      .maybeSingle();
}

// بعد از انتقال مانده، نسخهٔ فعلی هر سند تنها یک بار در جمع شرکت وارد می‌شود.
Iterable<Map<String, dynamic>> _currentBalanceEntries(
  List<Map<String, dynamic>> rows,
) {
  final carriedIds =
      rows.map((row) => row['carried_from_id']).whereType<String>().toSet();
  return rows.where((row) => !carriedIds.contains(row['id']));
}

double _toDouble(Object? value) =>
    double.tryParse('$value'.replaceAll(',', '')) ?? 0;

typedef FiscalPeriodAmount = ({int year, int month, double amount});

class CompanyAdminFinancialOverview {
  const CompanyAdminFinancialOverview({
    required this.income,
    required this.expense,
    required this.profit,
    required this.liquidity,
  });

  final FiscalPeriodAmount? income;
  final FiscalPeriodAmount? expense;
  final FiscalPeriodAmount? profit;
  final CashPeriodBalance? liquidity;

  factory CompanyAdminFinancialOverview.fromRows({
    required List<Map<String, dynamic>> incomeRows,
    required List<Map<String, dynamic>> expenseRows,
    required CompanyCashHistory cashHistory,
    required Jalali today,
  }) {
    final incomes = companyMonthlyFinancialCents(
      incomeRows,
      CompanyMovement.income,
    );
    final expenses = companyMonthlyFinancialCents(
      expenseRows,
      CompanyMovement.expense,
    );
    final currentIndex = today.year * 12 + today.month;

    FiscalPeriodAmount? latestAmount(Map<(int, int), int> values) {
      FiscalPeriodAmount? latest;
      var latestIndex = 0;
      for (final entry in values.entries) {
        final (year, month) = entry.key;
        final index = year * 12 + month;
        if (index > currentIndex || index <= latestIndex) continue;
        latestIndex = index;
        latest = (year: year, month: month, amount: entry.value / 100);
      }
      return latest;
    }

    // سود یا زیان فقط از درآمد و هزینهٔ تأییدشدهٔ یک دوره محاسبه می‌شود.
    final profits = {
      for (final entry in incomes.entries)
        if (expenses.containsKey(entry.key))
          entry.key: entry.value - expenses[entry.key]!,
    };
    return CompanyAdminFinancialOverview(
      income: latestAmount(incomes),
      expense: latestAmount(expenses),
      profit: latestAmount(profits),
      liquidity:
          cashHistory.closingBalances
              .where((period) => period.order <= currentIndex)
              .lastOrNull,
    );
  }
}

class CompanyAdminDashboardData {
  final String userId;
  final String userName;
  final String userEmail;
  final String? avatarUrl;

  final String companyId;
  final String companyName;
  final String? companyLegalName;
  final String? companyNationalId;
  final String? companyPhone;
  final String? companyEmail;
  final String? companyWebsite;
  final String? companyAddress;
  final String? companyCity;
  final String? companyProvince;
  final String? companyPostalCode;
  final String? companyLogoUrl;

  final int currentYear;
  final int currentMonth;
  final String currentMonthTitle;

  final CompanyAdminFinancialOverview financials;

  final double pendingPayables;
  final double paidPayables;
  final double cancelledPayables;

  final double receivables;

  final String? incomePeriodStatus;
  final String? expensePeriodStatus;
  final String? cashPeriodStatus;

  final bool hasIncomePeriod;
  final bool hasExpensePeriod;
  final bool hasCashPeriod;

  const CompanyAdminDashboardData({
    required this.userId,
    required this.userName,
    required this.userEmail,
    required this.avatarUrl,

    required this.companyId,
    required this.companyName,
    required this.companyLegalName,
    required this.companyNationalId,
    required this.companyPhone,
    required this.companyEmail,
    required this.companyWebsite,
    required this.companyAddress,
    required this.companyCity,
    required this.companyProvince,
    required this.companyPostalCode,
    required this.companyLogoUrl,

    required this.currentYear,
    required this.currentMonth,
    required this.currentMonthTitle,

    required this.financials,

    required this.pendingPayables,
    required this.paidPayables,
    required this.cancelledPayables,

    required this.receivables,

    required this.incomePeriodStatus,
    required this.expensePeriodStatus,
    required this.cashPeriodStatus,

    required this.hasIncomePeriod,
    required this.hasExpensePeriod,
    required this.hasCashPeriod,
  });
}
