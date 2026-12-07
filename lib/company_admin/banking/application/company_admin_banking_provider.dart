import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/data/company_cash_history.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';

const _consultantApproved = 'approved';

final companyAdminBankingProvider =
    FutureProvider.autoDispose<CompanyAdminBankingData>((ref) async {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) {
        throw Exception('کاربر وارد سیستم نشده است.');
      }

      final membership =
          await client
              .from('company_users')
              .select('company_id')
              .eq('user_id', user.id)
              .eq('role', 'company_admin')
              .eq('is_active', true)
              .maybeSingle();
      final companyId = membership?['company_id']?.toString();
      if (companyId == null) {
        throw Exception('عضویت فعال مدیر شرکت پیدا نشد.');
      }

      final (history, banks, received, paid, loans) =
          await (
            loadCompanyCashHistory(
              client,
              companyId,
              status: _consultantApproved,
            ),
            client
                .from('bank_accounts')
                .select('id,bank_name,account_number')
                .eq('company_id', companyId),
            _loadChecks(client, companyId, 'received_checks'),
            _loadChecks(client, companyId, 'paid_checks'),
            client
                .from('bank_loans')
                .select('remaining_amount')
                .eq('company_id', companyId),
          ).wait;

      return CompanyAdminBankingData.fromHistory(
        history: history,
        bankAccounts: banks,
        receivedChecks: received,
        paidChecks: paid,
        loans: loans,
        today: Jalali.now(),
      );
    });

Future<List<Map<String, dynamic>>> _loadChecks(
  SupabaseClient client,
  String companyId,
  String table,
) async {
  const pageSize = 100;
  final rows = <Map<String, dynamic>>[];
  for (var start = 0; ; start += pageSize) {
    final page = await client
        .from(table)
        .select('amount,due_date,status')
        .eq('company_id', companyId)
        .order('id')
        .range(start, start + pageSize - 1);
    rows.addAll(page);
    if (page.length < pageSize) return rows;
  }
}

typedef BankingMonth = ({int year, int month});

int _compareMonths(BankingMonth a, BankingMonth b) {
  final year = a.year.compareTo(b.year);
  return year == 0 ? a.month.compareTo(b.month) : year;
}

BankingMonth _periodMonth(Map<String, dynamic> period) => (
  year: int.tryParse('${period['year']}') ?? 0,
  month: int.tryParse('${period['month']}') ?? 0,
);

double? _amount(Object? value) {
  final number = double.tryParse('$value');
  return number != null && number.isFinite ? number : null;
}

int _cents(Object? value) => accountingCents(_amount(value) ?? 0);

double? _fromCents(int? value) => value == null ? null : value / 100;

Map<BankingMonth, int> _checksByDueMonth(
  Iterable<Map<String, dynamic>> checks,
) {
  final amounts = <BankingMonth, int>{};
  for (final check in checks) {
    if (check['status'] == 'cancelled') continue;
    final due = DateTime.tryParse('${check['due_date']}');
    final amount = _amount(check['amount']);
    if (due == null || amount == null) continue;

    final date = Jalali.fromDateTime(due);
    final month = (year: date.year, month: date.month);
    final cents = accountingCents(amount);
    amounts.update(month, (sum) => sum + cents, ifAbsent: () => cents);
  }
  return amounts;
}

String _bankLabel(Map<String, dynamic> account) {
  final bank = account['bank_name']?.toString() ?? 'بانک';
  final number = account['account_number']?.toString() ?? '';
  return number.length < 4
      ? bank
      : '$bank ****${number.substring(number.length - 4)}';
}

class CompanyAdminBankingData {
  final BankingMonth currentMonth;
  final BankingMonth? balanceMonth;
  final List<BankingMonth> months;
  final List<BankBalanceSeries> bankBalanceSeries;
  final List<double?> bankDebitTotals;
  final List<double?> bankCredits;
  final List<double?> bankLedgerBalances;
  final List<double?> cashBoxBalances;
  final List<double?> pettyCashBalances;
  final List<double?> receivedCheckValues;
  final List<double?> paidCheckValues;
  final List<double?> loanBalances;
  final double? currentLoanBalance;
  final double bankBalance;
  final int bankAccountCount;
  final double cashBalance;
  final int cashBoxCount;
  final double pettyCashBalance;
  final int pettyCashCount;
  final double totalLiquidity;

  const CompanyAdminBankingData._({
    required this.currentMonth,
    required this.balanceMonth,
    required this.months,
    required this.bankBalanceSeries,
    required this.bankDebitTotals,
    required this.bankCredits,
    required this.bankLedgerBalances,
    required this.cashBoxBalances,
    required this.pettyCashBalances,
    required this.receivedCheckValues,
    required this.paidCheckValues,
    required this.loanBalances,
    required this.currentLoanBalance,
    required this.bankBalance,
    required this.bankAccountCount,
    required this.cashBalance,
    required this.cashBoxCount,
    required this.pettyCashBalance,
    required this.pettyCashCount,
    required this.totalLiquidity,
  });

  factory CompanyAdminBankingData.fromHistory({
    required CompanyCashHistory history,
    required List<Map<String, dynamic>> bankAccounts,
    required List<Map<String, dynamic>> receivedChecks,
    required List<Map<String, dynamic>> paidChecks,
    required List<Map<String, dynamic>> loans,
    required Jalali today,
  }) {
    final currentMonth = (year: today.year, month: today.month);
    // فقط تأیید نهایی مشاور مجوز انتشار ثبت‌های دوره در نمودار مدیرعامل است.
    final approvedHistory = CompanyCashHistory([
      for (final period in history.periods)
        if (period['status'] == _consultantApproved) period,
    ]);
    final periods = {
      for (final period in approvedHistory.periods)
        _periodMonth(period): period,
    };
    final recorded = {
      for (final period in approvedHistory.recordedPeriods)
        _periodMonth(period),
    };
    final received = _checksByDueMonth(receivedChecks);
    final paid = _checksByDueMonth(paidChecks);
    final months =
        {
              ...recorded,
              for (final entry in periods.entries)
                if (_amount(entry.value['loan_closing_balance']) != null)
                  entry.key,
              ...received.keys,
              ...paid.keys,
            }
            .where(
              (month) =>
                  month.year > 0 && month.month >= 1 && month.month <= 12,
            )
            .toList()
          ..sort(_compareMonths);

    final bankNames = {
      for (final bank in bankAccounts) bank['id']?.toString(): _bankLabel(bank),
    };
    final bankBalances = <String?, List<double?>>{};
    final debitTotals = <double?>[];
    final credits = <double?>[];
    final ledgerBalances = <double?>[];
    final cashBoxBalances = <double?>[];
    final pettyCashBalances = <double?>[];
    for (final (index, month) in months.indexed) {
      final period = periods[month];
      final banks = CompanyCashHistory.rowsFor(period, 'bank_account_periods');
      int debitTotal = 0;
      int creditTotal = 0;
      for (final bank in banks) {
        final id = bank['bank_account_id']?.toString();
        final balances = bankBalances.putIfAbsent(
          id,
          () => List<double?>.filled(months.length, null),
        );
        balances[index] = _amount(bank['closing_balance']);
        // ماندهٔ دفاتر از ماندهٔ اول دوره و گردش‌های همان ماه محاسبه می‌شود.
        debitTotal +=
            _cents(bank['opening_balance']) + _cents(bank['debit_turnover']);
        creditTotal += _cents(bank['credit_turnover']);
      }
      debitTotals.add(banks.isEmpty ? null : debitTotal / 100);
      credits.add(banks.isEmpty ? null : creditTotal / 100);
      ledgerBalances.add(
        banks.isEmpty ? null : (debitTotal - creditTotal) / 100,
      );

      final boxes = CompanyCashHistory.rowsFor(period, 'cash_box_periods');
      final petty = CompanyCashHistory.rowsFor(period, 'petty_cash_periods');
      cashBoxBalances.add(
        boxes.isEmpty ? null : CompanyCashHistory.closingTotal(boxes),
      );
      pettyCashBalances.add(
        petty.isEmpty ? null : CompanyCashHistory.closingTotal(petty),
      );
    }

    // کارت‌های موجودی پایان دوره با آخرین ثبت قطعی گزارش می‌شوند.
    final balanceMonth =
        months.reversed
            .where(
              (month) =>
                  recorded.contains(month) &&
                  _compareMonths(month, currentMonth) <= 0,
            )
            .firstOrNull;
    final balancePeriod = periods[balanceMonth];
    final bankRows = CompanyCashHistory.rowsFor(
      balancePeriod,
      'bank_account_periods',
    );
    final cashRows = CompanyCashHistory.rowsFor(
      balancePeriod,
      'cash_box_periods',
    );
    final pettyRows = CompanyCashHistory.rowsFor(
      balancePeriod,
      'petty_cash_periods',
    );

    return CompanyAdminBankingData._(
      currentMonth: currentMonth,
      balanceMonth: balanceMonth,
      months: months,
      bankBalanceSeries: [
        for (final entry in bankBalances.entries)
          BankBalanceSeries(bankNames[entry.key] ?? 'بانک', entry.value),
      ],
      bankDebitTotals: debitTotals,
      bankCredits: credits,
      bankLedgerBalances: ledgerBalances,
      cashBoxBalances: cashBoxBalances,
      pettyCashBalances: pettyCashBalances,
      receivedCheckValues: [
        for (final month in months) _fromCents(received[month]),
      ],
      paidCheckValues: [for (final month in months) _fromCents(paid[month])],
      loanBalances: [
        for (final month in months)
          _amount(periods[month]?['loan_closing_balance']),
      ],
      currentLoanBalance:
          loans.isEmpty
              ? null
              : loans.fold<int>(
                    0,
                    (total, loan) => total + _cents(loan['remaining_amount']),
                  ) /
                  100,
      bankBalance: CompanyCashHistory.closingTotal(bankRows),
      bankAccountCount: bankAccounts.length,
      cashBalance: CompanyCashHistory.closingTotal(cashRows),
      cashBoxCount: cashRows.length,
      pettyCashBalance: CompanyCashHistory.closingTotal(pettyRows),
      pettyCashCount: pettyRows.length,
      totalLiquidity: CompanyCashHistory.closingTotal([
        ...bankRows,
        ...cashRows,
        ...pettyRows,
      ]),
    );
  }
}

class BankBalanceSeries {
  final String bankName;
  final List<double?> values;

  const BankBalanceSeries(this.bankName, this.values);
}
