import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/data/company_cash_history.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';

final accountantBankingDashboardProvider = FutureProvider.autoDispose
    .family<AccountantBankingDashboardData, String>((ref, companyId) async {
      final client = Supabase.instance.client;
      if (client.auth.currentUser == null) {
        throw Exception('کاربر وارد سیستم نشده است.');
      }

      final (history, banks, cashBoxes, pettyCash, received, paid, loans) =
          await (
            loadCompanyCashHistory(client, companyId),
            client
                .from('bank_accounts')
                .select('id,bank_name')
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
                .select('amount')
                .eq('company_id', companyId),
            client
                .from('paid_checks')
                .select('amount')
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

Map<String?, List<Map<String, dynamic>>> _groupByAccount(
  Iterable<Map<String, dynamic>> rows,
  String idColumn,
) {
  final groups = <String?, List<Map<String, dynamic>>>{};
  for (final row in rows) {
    groups.putIfAbsent(row[idColumn]?.toString(), () => []).add(row);
  }
  return groups;
}

Map<String?, String> _accountNames(
  Iterable<Map<String, dynamic>> accounts,
  String nameColumn,
  String fallback,
) => {
  for (final account in accounts)
    account['id']?.toString(): account[nameColumn]?.toString() ?? fallback,
};

List<CashBalanceItem> _cashBalances(
  List<Map<String, dynamic>> rows,
  String idColumn,
  Map<String?, String> names,
  String fallback,
) => [
  for (final group in _groupByAccount(rows, idColumn).entries)
    CashBalanceItem(
      name: names[group.key] ?? fallback,
      balance: CompanyCashHistory.closingTotal(group.value),
    ),
];

double _toDouble(Object? value) {
  final amount = double.tryParse('$value');
  return amount != null && amount.isFinite ? amount : 0;
}

double _sumAmounts(Iterable<Map<String, dynamic>> rows, String column) =>
    rows.fold(
      0,
      (int sum, row) => sum + accountingCents(_toDouble(row[column])),
    ) /
    100;

class AccountantBankingDashboardData {
  final List<BankBalanceItem> banks;
  final List<CashBalanceItem> cashBoxes;
  final List<CashBalanceItem> pettyCash;
  final List<BankingDiscrepancy> discrepancies;
  final double receivedChecksTotal;
  final double paidChecksTotal;
  final List<BankDebtItem> bankDebts;
  final double totalBankBalance;
  final double totalCashBalance;
  final double totalPettyCashBalance;
  final double totalBankDebt;

  const AccountantBankingDashboardData._({
    required this.banks,
    required this.cashBoxes,
    required this.pettyCash,
    required this.discrepancies,
    required this.receivedChecksTotal,
    required this.paidChecksTotal,
    required this.bankDebts,
    required this.totalBankBalance,
    required this.totalCashBalance,
    required this.totalPettyCashBalance,
    required this.totalBankDebt,
  });

  factory AccountantBankingDashboardData.fromHistory({
    required CompanyCashHistory history,
    required List<Map<String, dynamic>> bankAccounts,
    required List<Map<String, dynamic>> cashBoxes,
    required List<Map<String, dynamic>> pettyCashAccounts,
    required List<Map<String, dynamic>> receivedChecks,
    required List<Map<String, dynamic>> paidChecks,
    required List<Map<String, dynamic>> loans,
  }) {
    final bankNames = _accountNames(bankAccounts, 'bank_name', 'بانک');
    final bankGroups = _groupByAccount(history.bank, 'bank_account_id');
    // ماندهٔ پایان هر حساب را در همهٔ دوره‌های ثبت‌شده جمع می‌کنیم.
    final banks = [
      for (final group in bankGroups.entries)
        BankBalanceItem(
          bankName: bankNames[group.key] ?? 'بانک',
          balance: CompanyCashHistory.closingTotal(group.value),
        ),
    ]..sort((a, b) => b.balance.compareTo(a.balance));

    final bankDebts = [
      for (final loan in loans)
        BankDebtItem(
          bankName: loan['bank_name']?.toString() ?? 'بانک',
          loanType: loan['loan_type']?.toString(),
          remainingAmount: _toDouble(loan['remaining_amount']),
        ),
    ]..sort((a, b) => b.remainingAmount.compareTo(a.remainingAmount));

    return AccountantBankingDashboardData._(
      banks: banks,
      cashBoxes: _cashBalances(
        history.cash,
        'cash_box_id',
        _accountNames(cashBoxes, 'box_name', 'صندوق'),
        'صندوق',
      ),
      pettyCash: _cashBalances(
        history.petty,
        'petty_cash_id',
        _accountNames(pettyCashAccounts, 'name', 'تنخواه'),
        'تنخواه',
      ),
      discrepancies: [
        for (final group in bankGroups.entries)
          BankingDiscrepancy(
            name: bankNames[group.key] ?? 'بانک',
            amount: _sumAmounts(group.value, 'discrepancy'),
          ),
      ],
      receivedChecksTotal: _sumAmounts(receivedChecks, 'amount'),
      paidChecksTotal: _sumAmounts(paidChecks, 'amount'),
      bankDebts: bankDebts,
      totalBankBalance: CompanyCashHistory.closingTotal(history.bank),
      totalCashBalance: CompanyCashHistory.closingTotal(history.cash),
      totalPettyCashBalance: CompanyCashHistory.closingTotal(history.petty),
      totalBankDebt: _sumAmounts(loans, 'remaining_amount'),
    );
  }

  double get totalChecks => receivedChecksTotal + paidChecksTotal;
}

class BankBalanceItem {
  final String bankName;
  final double balance;

  const BankBalanceItem({required this.bankName, required this.balance});
}

class CashBalanceItem {
  final String name;
  final double balance;

  const CashBalanceItem({required this.name, required this.balance});
}

class BankingDiscrepancy {
  final String name;
  final double amount;

  const BankingDiscrepancy({required this.name, required this.amount});
}

class BankDebtItem {
  final String bankName;
  final String? loanType;
  final double remainingAmount;

  const BankDebtItem({
    required this.bankName,
    required this.loanType,
    required this.remainingAmount,
  });
}
