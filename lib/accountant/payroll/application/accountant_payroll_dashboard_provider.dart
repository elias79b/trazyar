import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/consultant/companies/payroll/data/payroll_cost_center_record_model.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';
import 'package:tarazyar/shared/domain/finalized_financial_period.dart';

final accountantPayrollDashboardProvider = FutureProvider.autoDispose.family<
  AccountantPayrollDashboardData,
  String
>((ref, companyId) async {
  final client = Supabase.instance.client;
  final (periods, units, individuals, centers, employees) =
      await (
        _loadRows(
          client,
          companyId,
          'payroll_periods',
          'id,period_year,period_month,status',
        ),
        _loadRows(
          client,
          companyId,
          'payroll_cost_center_records',
          'id,payroll_period_id,cost_center_id,employee_count,base_salary,'
              'seniority_salary,meal_allowance,housing_allowance,marital_allowance,'
              'overtime_amount,mission_allowance,performance_bonus,production_increase_bonus,'
              'employer_insurance,unemployment_insurance,net_paid_amount',
        ),
        _loadRows(
          client,
          companyId,
          'payroll_records',
          'id,payroll_period_id,employee_id,base_salary,overtime_amount,'
              'gross_salary,net_salary,employer_insurance',
        ),
        _loadRows(client, companyId, 'cost_centers', 'id,name'),
        _loadRows(client, companyId, 'employees', 'id,department,status'),
      ).wait;
  return AccountantPayrollDashboardData.fromRows(
    periods: periods,
    units: units,
    individuals: individuals,
    centers: centers,
    employees: employees,
  );
});

Future<List<Map<String, dynamic>>> _loadRows(
  SupabaseClient client,
  String companyId,
  String table,
  String columns,
) async {
  const pageSize = 100;
  final rows = <Map<String, dynamic>>[];
  for (var start = 0; ; start += pageSize) {
    final page = await client
        .from(table)
        .select(columns)
        .eq('company_id', companyId)
        .order('id')
        .range(start, start + pageSize - 1);
    rows.addAll(page);
    if (page.length < pageSize) return rows;
  }
}

class AccountantPayrollEntry {
  const AccountantPayrollEntry({
    required this.unit,
    required this.employeeCount,
    required this.base,
    required this.overtime,
    required this.gross,
    required this.employerInsurance,
    required this.unemploymentInsurance,
    required this.net,
  });

  final String unit;
  final int employeeCount;
  final double base;
  final double overtime;
  final double gross;
  final double employerInsurance;
  final double? unemploymentInsurance;
  final double? net;
}

class AccountantPayrollMonth {
  const AccountantPayrollMonth({
    required this.year,
    required this.month,
    required this.entries,
  });

  final int year;
  final int month;
  final List<AccountantPayrollEntry> entries;

  int get employeeCount =>
      entries.fold(0, (total, row) => total + row.employeeCount);
  double get base => _total(entries.map((row) => row.base));
  double get overtime => _total(entries.map((row) => row.overtime));
  double get gross => _total(entries.map((row) => row.gross));
  double get benefits => _total([gross, -base, -overtime]);
  double get employerInsurance =>
      _total(entries.map((row) => row.employerInsurance));
  double? get unemploymentInsurance =>
      entries.any((row) => row.unemploymentInsurance != null)
          ? _total(entries.map((row) => row.unemploymentInsurance ?? 0))
          : null;
  double get sharedInsurance =>
      _total([employerInsurance, unemploymentInsurance ?? 0]);
  double get expenseAmount => _total([gross, sharedInsurance]);
  double? get net =>
      entries.any((row) => row.net == null)
          ? null
          : _total(entries.map((row) => row.net!));
}

class AccountantPayrollDashboardData {
  const AccountantPayrollDashboardData._(this.months, this.activeEmployees);

  final List<AccountantPayrollMonth> months;
  final int activeEmployees;

  factory AccountantPayrollDashboardData.fromRows({
    required List<Map<String, dynamic>> periods,
    required List<Map<String, dynamic>> units,
    required List<Map<String, dynamic>> individuals,
    required List<Map<String, dynamic>> centers,
    required List<Map<String, dynamic>> employees,
  }) {
    final centerNames = {
      for (final center in centers) center['id']: center['name']?.toString(),
    };
    final departments = {
      for (final employee in employees)
        employee['id']: employee['department']?.toString(),
    };
    final unitsByPeriod = _byPeriod(units);
    final peopleByPeriod = _byPeriod(individuals);
    final monthlyEntries = <(int, int), List<AccountantPayrollEntry>>{};
    for (final period in periods) {
      if (!finalizedPayrollPeriodStatuses.contains(period['status'])) {
        continue;
      }
      final year = int.tryParse('${period['period_year']}');
      final month = int.tryParse('${period['period_month']}');
      if (year == null || month == null || month < 1 || month > 12) continue;

      final unitRows = unitsByPeriod[period['id']] ?? const [];
      final personRows = peopleByPeriod[period['id']] ?? const [];
      if (unitRows.isEmpty && personRows.isEmpty) continue;
      final entries = monthlyEntries.putIfAbsent((year, month), () => []);
      // ثبت واحدی مبنای همان دوره است تا سوابق فردی دوباره جمع نشود.
      if (unitRows.isNotEmpty) {
        for (final row in unitRows) {
          final unit = PayrollCostCenterRecordModel.fromMap(row);
          entries.add(
            AccountantPayrollEntry(
              unit: _label(centerNames[row['cost_center_id']]),
              employeeCount: unit.employeeCount,
              base: unit.baseSalary,
              overtime: unit.overtimeAmount,
              gross: unit.grossPay,
              employerInsurance: unit.employerInsurance,
              unemploymentInsurance: unit.unemploymentInsurance,
              net: unit.netPaidAmount,
            ),
          );
        }
      } else {
        for (final row in personRows) {
          entries.add(
            AccountantPayrollEntry(
              unit: _label(departments[row['employee_id']]),
              employeeCount: 1,
              base: _amount(row['base_salary']) ?? 0,
              overtime: _amount(row['overtime_amount']) ?? 0,
              gross: _amount(row['gross_salary']) ?? 0,
              employerInsurance: _amount(row['employer_insurance']) ?? 0,
              unemploymentInsurance: null,
              net: _amount(row['net_salary']),
            ),
          );
        }
      }
    }

    final months = [
      for (final entry in monthlyEntries.entries)
        AccountantPayrollMonth(
          year: entry.key.$1,
          month: entry.key.$2,
          entries: entry.value,
        ),
    ]..sort((a, b) => (a.year * 12 + a.month).compareTo(b.year * 12 + b.month));
    return AccountantPayrollDashboardData._(
      months,
      employees.where((employee) => employee['status'] == 'active').length,
    );
  }
}

Map<Object?, List<Map<String, dynamic>>> _byPeriod(
  List<Map<String, dynamic>> rows,
) {
  final grouped = <Object?, List<Map<String, dynamic>>>{};
  for (final row in rows) {
    grouped.putIfAbsent(row['payroll_period_id'], () => []).add(row);
  }
  return grouped;
}

String _label(String? unit) =>
    unit == null || unit.trim().isEmpty ? 'بدون واحد ثبت‌شده' : unit;

double? _amount(Object? value) {
  final number = double.tryParse('$value');
  return number != null && number.isFinite ? number : null;
}

double _total(Iterable<double> amounts) =>
    amounts.fold<int>(0, (sum, amount) => sum + accountingCents(amount)) / 100;
