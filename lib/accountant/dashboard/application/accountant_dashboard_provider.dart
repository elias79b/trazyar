import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/data/company_cash_history.dart';
import 'package:tarazyar/shared/data/company_financial_movements.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';
import 'package:tarazyar/shared/domain/fiscal_chart_label.dart';

final accountantDashboardProvider =
FutureProvider.autoDispose<AccountantDashboardData>((ref) async {
  final client = Supabase.instance.client;

  final user = client.auth.currentUser;

  if (user == null) {
    throw Exception('کاربر وارد سیستم نشده است.');
  }

  // ============================================================
  // USER
  // ============================================================

  final userData = await client
      .from('users')
      .select('id, full_name, email, role, is_active')
      .eq('id', user.id)
      .maybeSingle();

  if (userData == null) {
    throw Exception('اطلاعات حسابدار پیدا نشد.');
  }

  final role = userData['role']?.toString();

  if (role != 'accountant') {
    throw Exception('این حساب کاربری حسابدار نیست.');
  }

  if (userData['is_active'] != true) {
    throw Exception('حساب کاربری شما غیرفعال است.');
  }

  // ============================================================
  // COMPANY ASSIGNMENT
  // ============================================================

  final assignment = await client
      .from('company_users')
      .select('''
        id,
        company_id,
        user_id,
        role,
        is_active,
        companies (
          id,
          name,
          legal_name,
          national_id,
          phone,
          email,
          city,
          province,
          logo_url,
          is_active
        )
      ''')
      .eq('user_id', user.id)
      .eq('role', 'accountant')
      .eq('is_active', true)
      .limit(1)
      .maybeSingle();

  if (assignment == null) {
    throw Exception(
      'هیچ شرکتی برای حسابدار تخصیص داده نشده است.',
    );
  }

  final companyData = assignment['companies'];

  if (companyData == null) {
    throw Exception(
      'اطلاعات شرکت حسابدار پیدا نشد.',
    );
  }

  final company = Map<String, dynamic>.from(
    companyData as Map,
  );

  if (company['is_active'] != true) {
    throw Exception(
      'شرکت تخصیص‌یافته غیرفعال است.',
    );
  }

  final companyId =
      assignment['company_id']?.toString() ?? '';

  if (companyId.isEmpty) {
    throw Exception(
      'شناسه شرکت حسابدار معتبر نیست.',
    );
  }

  // ============================================================
  // CURRENT JALALI MONTH
  // ============================================================

  final now = Jalali.now();

  final currentYear = now.year;
  final currentMonth = now.month;

  // ============================================================
  // CURRENT / LATEST PERIODS
  // ============================================================

  final (incomeRows, expenseRows, cashHistory) = await (
    loadCompanyFinancialRows(client, companyId, CompanyMovement.income, finalizedOnly: false),
    loadCompanyFinancialRows(client, companyId, CompanyMovement.expense, finalizedOnly: false),
    loadCompanyCashHistory(client, companyId),
  ).wait;
  final incomeCents = incomeRows.fold<int>(
    0, (total, row) => total + companyFinancialCents(row, CompanyMovement.income),
  );
  final expenseCents = expenseRows.fold<int>(
    0, (total, row) => total + companyFinancialCents(row, CompanyMovement.expense),
  );
  final cashPeriod = cashHistory.recordedPeriods.where((period) =>
    CompanyCashHistory.rowsFor(period, 'bank_account_periods').isNotEmpty,
  ).lastOrNull ?? cashHistory.recordedPeriods.lastOrNull;

  // ============================================================
  // CASH + BANK
  // ============================================================

  final bankBalance = CompanyCashHistory.rowsFor(cashPeriod, 'bank_account_periods')
      .fold<int>(0, (total, row) => total + accountingCents(CompanyCashHistory.bankLedger(row))) / 100;
  final cashBoxBalance = CompanyCashHistory.closingTotal(
    CompanyCashHistory.rowsFor(cashPeriod, 'cash_box_periods'),
  );
  final pettyCashBalance = CompanyCashHistory.closingTotal(
    CompanyCashHistory.rowsFor(cashPeriod, 'petty_cash_periods'),
  );

  final totalCashAndBank =
      bankBalance +
          cashBoxBalance +
          pettyCashBalance;

  // ============================================================
  // PAYABLES
  // ============================================================

  double pendingPayables = 0;

  final payableRows = await client
      .from('payables')
      .select('amount, status')
      .eq(
    'company_id',
    companyId,
  )
      .eq(
    'status',
    'pending',
  );

  pendingPayables = _sumAmount(
    payableRows,
    'amount',
  );

  // ============================================================
  // PROFIT / LOSS
  // ============================================================

  final profitLoss = (incomeCents - expenseCents) / 100;

  // ============================================================
  // RETURN
  // ============================================================

  return AccountantDashboardData(
    userId: user.id,
    fullName:
    userData['full_name']?.toString() ?? '',
    email:
    userData['email']?.toString() ??
        user.email ??
        '',
    companyId: companyId,
    companyName:
    company['name']?.toString() ?? '',
    companyLegalName:
    company['legal_name']?.toString(),
    companyNationalId:
    company['national_id']?.toString(),
    companyPhone:
    company['phone']?.toString(),
    companyEmail:
    company['email']?.toString(),
    companyCity:
    company['city']?.toString(),
    companyProvince:
    company['province']?.toString(),
    companyLogoUrl:
    company['logo_url']?.toString(),
    currentYear: currentYear,
    currentMonth: currentMonth,
    currentMonthTitle:
    _monthTitle(currentMonth),
    recordedIncome: incomeCents / 100,
    recordedExpense: expenseCents / 100,
    profitLoss: profitLoss,
    bankBalance: bankBalance,
    cashBoxBalance: cashBoxBalance,
    pettyCashBalance: pettyCashBalance,
    totalCashAndBank: totalCashAndBank,
    pendingPayables: pendingPayables,
    hasRecordedIncome: incomeRows.isNotEmpty,
    hasRecordedExpense: expenseRows.isNotEmpty,
    cashPeriodLabel: cashPeriod == null
        ? null
        : fiscalChartLabel(cashPeriod['year'] as int, cashPeriod['month'] as int),
  );
});

// ============================================================
// جمع مبالغ ثبت‌شده
double _sumAmount(
    dynamic rows,
    String field,
    ) {
  if (rows is! List) {
    return 0;
  }

  double total = 0;

  for (final row in rows) {
    if (row is! Map) {
      continue;
    }

    final value = row[field];

    if (value is num) {
      total += value.toDouble();
    } else {
      total +=
          double.tryParse(
            value?.toString() ?? '',
          ) ??
              0;
    }
  }

  return total;
}

// ============================================================
// MODEL
// ============================================================

class AccountantDashboardData {
  final String userId;
  final String fullName;
  final String email;

  final String companyId;
  final String companyName;

  final String? companyLegalName;
  final String? companyNationalId;
  final String? companyPhone;
  final String? companyEmail;
  final String? companyCity;
  final String? companyProvince;
  final String? companyLogoUrl;

  final int currentYear;
  final int currentMonth;
  final String currentMonthTitle;

  final double recordedIncome;
  final double recordedExpense;
  final double profitLoss;

  final double bankBalance;
  final double cashBoxBalance;
  final double pettyCashBalance;
  final double totalCashAndBank;

  final double pendingPayables;

  final bool hasRecordedIncome;
  final bool hasRecordedExpense;
  final String? cashPeriodLabel;

  const AccountantDashboardData({
    required this.userId,
    required this.fullName,
    required this.email,
    required this.companyId,
    required this.companyName,
    this.companyLegalName,
    this.companyNationalId,
    this.companyPhone,
    this.companyEmail,
    this.companyCity,
    this.companyProvince,
    this.companyLogoUrl,
    required this.currentYear,
    required this.currentMonth,
    required this.currentMonthTitle,
    required this.recordedIncome,
    required this.recordedExpense,
    required this.profitLoss,
    required this.bankBalance,
    required this.cashBoxBalance,
    required this.pettyCashBalance,
    required this.totalCashAndBank,
    required this.pendingPayables,
    required this.hasRecordedIncome,
    required this.hasRecordedExpense,
    required this.cashPeriodLabel,
  });
}

// ============================================================
// PERSIAN MONTH
// ============================================================

String _monthTitle(int month) {
  const months = [
    'فروردین',
    'اردیبهشت',
    'خرداد',
    'تیر',
    'مرداد',
    'شهریور',
    'مهر',
    'آبان',
    'آذر',
    'دی',
    'بهمن',
    'اسفند',
  ];

  if (month < 1 || month > 12) {
    return 'ماه';
  }

  return months[month - 1];
}
