import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/data/company_cash_history.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';

final accountantBankingDashboardProvider = FutureProvider.autoDispose
    .family<AccountantBankingDashboardData, String>((ref, companyId) async {
      final client = Supabase.instance.client;
      final (history, banks, cashBoxes, pettyCash, received, paid, loans) =
          await (
            loadCompanyCashHistory(client, companyId),
            client
                .from('bank_accounts')
                .select('id,bank_name,account_number')
                .eq('company_id', companyId),
            client
                .from('cash_boxes')
                .select('id,box_name')
                .eq('company_id', companyId),
            client
                .from('petty_cash_accounts')
                .select('id,name')
                .eq('company_id', companyId),
            client
                .from('received_checks')
                .select('amount,due_date,status')
                .eq('company_id', companyId),
            client
                .from('paid_checks')
                .select('amount,due_date,status')
                .eq('company_id', companyId),
            client
                .from('bank_loans')
                .select('bank_name,loan_type,remaining_amount')
                .eq('company_id', companyId),
          ).wait;

      return AccountantBankingDashboardData.fromHistory(
        history: history,
        bankAccounts: banks,
        cashBoxes: cashBoxes,
        pettyCashAccounts: pettyCash,
        receivedChecks: received,
        paidChecks: paid,
        loans: loans,
      );
    });

typedef AccountingBalance = ({String name, double amount});

typedef BankBalanceItem = ({String label, double ledger, double? statement});

class AccountantBankingPeriod {
  const AccountantBankingPeriod({
    required this.id,
    required this.year,
    required this.month,
    required this.banks,
    required this.cashBoxes,
    required this.pettyCash,
    required this.loanBalance,
  });

  final String id;
  final int year;
  final int month;
  final List<BankBalanceItem> banks;
  final List<AccountingBalance> cashBoxes;
  final List<AccountingBalance> pettyCash;
  final double? loanBalance;

  double? get bankBalance =>
      banks.isEmpty ? null : _total(banks.map((bank) => bank.ledger));
  double? get cashBalance =>
      cashBoxes.isEmpty ? null : _total(cashBoxes.map((box) => box.amount));
  double? get pettyCashBalance =>
      pettyCash.isEmpty ? null : _total(pettyCash.map((box) => box.amount));
}

class AccountantBankingDashboardData {
  const AccountantBankingDashboardData._({
    required this.periods,
    required this.receivedChecks,
    required this.paidChecks,
    required this.bankDebts,
  });

  final List<AccountantBankingPeriod> periods;
  final double? receivedChecks;
  final double? paidChecks;
  final List<AccountingBalance> bankDebts;

  AccountantBankingPeriod? get defaultPeriod =>
      periods.where((period) => period.banks.isNotEmpty).lastOrNull ??
      periods.lastOrNull;

  double? get totalBankDebt =>
      bankDebts.isEmpty ? null : _total(bankDebts.map((debt) => debt.amount));

  factory AccountantBankingDashboardData.fromHistory({
    required CompanyCashHistory history,
    required List<Map<String, dynamic>> bankAccounts,
    required List<Map<String, dynamic>> cashBoxes,
    required List<Map<String, dynamic>> pettyCashAccounts,
    required List<Map<String, dynamic>> receivedChecks,
    required List<Map<String, dynamic>> paidChecks,
    required List<Map<String, dynamic>> loans,
  }) {
    final bankLabels = {
      for (final bank in bankAccounts)
        bank['id']:
            '${bank['bank_name'] ?? 'بانک'}\n${bank['account_number'] ?? 'شماره حساب ثبت نشده'}',
    };
    final cashNames = {for (final box in cashBoxes) box['id']: box['box_name']};
    final pettyNames = {
      for (final box in pettyCashAccounts) box['id']: box['name'],
    };
    final approvedHistory = history.approved;
    final periods = [
      for (final period in approvedHistory.periods)
        if (CompanyCashHistory.rowsFor(
              period,
              'bank_account_periods',
            ).isNotEmpty ||
            CompanyCashHistory.rowsFor(period, 'cash_box_periods').isNotEmpty ||
            CompanyCashHistory.rowsFor(
              period,
              'petty_cash_periods',
            ).isNotEmpty ||
            _amount(period['loan_closing_balance']) != null)
          AccountantBankingPeriod(
            id: period['id'].toString(),
            year: int.parse(period['year'].toString()),
            month: int.parse(period['month'].toString()),
            loanBalance: _amount(period['loan_closing_balance']),
            banks: [
              for (final row in CompanyCashHistory.rowsFor(
                period,
                'bank_account_periods',
              ))
                (
                  label: bankLabels[row['bank_account_id']] ?? 'بانک',
                  // ماندهٔ دفاتر هر دوره از همان ورودی‌های بانکی محاسبه می‌شود.
                  ledger: CompanyCashHistory.bankLedger(row),
                  statement: _amount(row['closing_balance']),
                ),
            ],
            cashBoxes: [
              for (final row in CompanyCashHistory.rowsFor(
                period,
                'cash_box_periods',
              ))
                (
                  name: cashNames[row['cash_box_id']]?.toString() ?? 'صندوق',
                  amount: _amount(row['closing_balance']) ?? 0,
                ),
            ],
            pettyCash: [
              for (final row in CompanyCashHistory.rowsFor(
                period,
                'petty_cash_periods',
              ))
                (
                  name:
                      pettyNames[row['petty_cash_id']]?.toString() ?? 'تنخواه',
                  amount: _amount(row['closing_balance']) ?? 0,
                ),
            ],
          ),
    ];

    return AccountantBankingDashboardData._(
      periods: periods,
      receivedChecks: _checkTotal(
        checksInFinalizedCashMonths(receivedChecks, approvedHistory),
      ),
      paidChecks: _checkTotal(
        checksInFinalizedCashMonths(paidChecks, approvedHistory),
      ),
      bankDebts: [
        for (final loan in loans)
          (
            name: [
              loan['bank_name'] ?? 'بانک',
              if (loan['loan_type'] != null) loan['loan_type'],
            ].join(' · '),
            amount: _amount(loan['remaining_amount']) ?? 0,
          ),
      ],
    );
  }
}

double? _amount(Object? value) {
  final amount = double.tryParse('$value');
  return amount != null && amount.isFinite ? amount : null;
}

double _total(Iterable<double> amounts) =>
    amounts.fold<int>(0, (sum, amount) => sum + accountingCents(amount)) / 100;

double? _checkTotal(Iterable<Map<String, dynamic>> rows) =>
    rows.isEmpty
        ? null
        : _total(rows.map((row) => _amount(row['amount']) ?? 0));
