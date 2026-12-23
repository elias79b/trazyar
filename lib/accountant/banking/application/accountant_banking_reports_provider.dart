import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';
import 'package:tarazyar/shared/domain/finalized_financial_period.dart';

final accountantBankingReportsProvider = FutureProvider.autoDispose
    .family<AccountantBankingReportsData, String>((ref, companyId) async {
      return AccountantBankingReportsRepository.load(companyId: companyId);
    });

class AccountantBankingReportsData {
  final String companyId;
  final List<AccountantBankingReportRow> rows;

  const AccountantBankingReportsData({
    required this.companyId,
    required this.rows,
  });

  AccountantBankingReportTotals get totals =>
      AccountantBankingReportTotals.fromRows(rows);
}

class AccountantBankingReportTotals {
  const AccountantBankingReportTotals._(
    this.opening,
    this.debitTurnover,
    this.credit,
    this.discrepancy,
  );

  final double opening;
  final double debitTurnover;
  final double credit;
  final double discrepancy;

  double get debitWithOpening => bankDebitTotal(opening, debitTurnover);
  double get closing => bankLedgerBalance(opening, debitTurnover, credit);

  factory AccountantBankingReportTotals.fromRows(
    List<AccountantBankingReportRow> rows,
  ) {
    int? firstPeriod;
    var opening = 0;
    var debit = 0;
    var credit = 0;
    var discrepancy = 0;
    for (final row in rows) {
      final period = row.year * 12 + row.month;
      if (firstPeriod == null || period < firstPeriod) {
        firstPeriod = period;
        opening = 0;
      }
      if (period == firstPeriod) opening += accountingCents(row.openingBalance);
      debit += accountingCents(row.debitTurnover);
      credit += accountingCents(row.creditTurnover);
      discrepancy += accountingCents(row.discrepancy);
    }
    return AccountantBankingReportTotals._(
      opening / 100,
      debit / 100,
      credit / 100,
      discrepancy / 100,
    );
  }
}

class AccountantBankingReportRow {
  final String periodId;
  final String periodTitle;
  final int year;
  final int month;

  final String bankAccountId;
  final String bankName;
  final String accountNumber;

  final double openingBalance;
  final double debitTurnover;
  final double creditTurnover;
  final double closingBalance;
  final double ledgerBalance;
  final double discrepancy;

  const AccountantBankingReportRow({
    required this.periodId,
    required this.periodTitle,
    required this.year,
    required this.month,
    required this.bankAccountId,
    required this.bankName,
    required this.accountNumber,
    required this.openingBalance,
    required this.debitTurnover,
    required this.creditTurnover,
    required this.closingBalance,
    required this.ledgerBalance,
    required this.discrepancy,
  });

  bool get hasDiscrepancy => discrepancy.abs() > 0.009;
}

class AccountantBankingReportsRepository {
  AccountantBankingReportsRepository._();

  static final SupabaseClient _supabase = Supabase.instance.client;

  static Future<AccountantBankingReportsData> load({
    required String companyId,
    bool finalizedOnly = false,
  }) async {
    final result = <Map<String, dynamic>>[];
    const pageSize = 100;
    for (var start = 0; ; start += pageSize) {
      final companyRows = _supabase
          .from('bank_account_periods')
          .select('''
          id,
          company_id,
          period_id,
          bank_account_id,
          opening_balance,
          debit_turnover,
          credit_turnover,
          closing_balance,
          ledger_balance,
          discrepancy,
          cash_fiscal_periods!inner(
            id,
            year,
            month,
            title,
            status
          ),
          bank_accounts(
            id,
            bank_name,
            account_number
          )
        ''')
          .eq('company_id', companyId);
      final visibleRows = finalizedOnly
          ? companyRows.eq('cash_fiscal_periods.status', finalizedCashPeriodStatus)
          : companyRows;
      final batch = await visibleRows
          .order('created_at', ascending: false)
          .order('id')
          .range(start, start + pageSize - 1);
      result.addAll(batch);
      if (batch.length < pageSize) break;
    }

    final rows = <AccountantBankingReportRow>[];

    for (final raw in result) {
      final row = Map<String, dynamic>.from(raw);

      final periodRaw = row['cash_fiscal_periods'];
      final accountRaw = row['bank_accounts'];

      final period =
          periodRaw is Map
              ? Map<String, dynamic>.from(periodRaw)
              : <String, dynamic>{};
      if (finalizedOnly && period['status'] != finalizedCashPeriodStatus) {
        continue;
      }

      final account =
          accountRaw is Map
              ? Map<String, dynamic>.from(accountRaw)
              : <String, dynamic>{};

      rows.add(
        AccountantBankingReportRow(
          periodId: row['period_id']?.toString() ?? '',
          periodTitle:
              period['title']?.toString().trim().isNotEmpty == true
                  ? period['title'].toString()
                  : _periodTitle(period['year'], period['month']),
          year: _toInt(period['year']),
          month: _toInt(period['month']),
          bankAccountId: row['bank_account_id']?.toString() ?? '',
          bankName: account['bank_name']?.toString() ?? 'بدون نام بانک',
          accountNumber: account['account_number']?.toString() ?? '',
          openingBalance: _toDouble(row['opening_balance']),
          debitTurnover: _toDouble(row['debit_turnover']),
          creditTurnover: _toDouble(row['credit_turnover']),
          closingBalance: _toDouble(row['closing_balance']),
          ledgerBalance: _toDouble(row['ledger_balance']),
          discrepancy: _toDouble(row['discrepancy']),
        ),
      );
    }

    return AccountantBankingReportsData(companyId: companyId, rows: rows);
  }

  static int _toInt(dynamic value) {
    if (value == null) return 0;

    if (value is int) return value;

    if (value is num) {
      return value.toInt();
    }

    return int.tryParse(value.toString()) ?? 0;
  }

  static double _toDouble(dynamic value) {
    if (value == null) return 0;

    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(value.toString().replaceAll(',', '')) ?? 0;
  }

  static String _periodTitle(dynamic year, dynamic month) {
    final y = _toInt(year);
    final m = _toInt(month);

    const months = <String>[
      '',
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

    final monthName = m >= 1 && m <= 12 ? months[m] : 'ماه $m';

    return '$monthName $y';
  }
}
