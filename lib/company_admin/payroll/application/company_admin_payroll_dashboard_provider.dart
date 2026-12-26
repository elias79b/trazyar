import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tarazyar/company_admin/dashboard/application/company_admin_company_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/domain/finalized_financial_period.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';
import 'package:tarazyar/shared/domain/payroll_amounts.dart';
import 'package:shamsi_date/shamsi_date.dart';

final companyAdminPayrollDashboardProvider =
    FutureProvider.autoDispose<CompanyAdminPayrollDashboardData>((ref) async {
      final companyId = await ref.watch(companyAdminCompanyIdProvider.future);
      return CompanyAdminPayrollDashboardRepository(
        Supabase.instance.client,
      ).load(companyId);
    });

final companyPayrollReportProvider = FutureProvider.autoDispose
    .family<CompanyAdminPayrollDashboardData, String>(
      (ref, companyId) => CompanyAdminPayrollDashboardRepository(
        Supabase.instance.client,
      ).load(companyId),
    );

class CompanyAdminPayrollDashboardRepository {
  final SupabaseClient client;

  CompanyAdminPayrollDashboardRepository(this.client);

  Future<CompanyAdminPayrollDashboardData> load(String companyId) async {
    // صفحه‌بندی باعث می‌شود سوابق دوره‌های قدیمی هم در جمع و گزارش حاضر باشند.
    final periods = <PayrollDashboardPeriod>[];
    const pageSize = 100;
    for (var start = 0; ; start += pageSize) {
      final rows = await client
          .from('payroll_periods')
          .select('id, period_year, period_month, status')
          .eq('company_id', companyId)
          .inFilter('status', finalizedPayrollPeriodStatuses)
          .order('period_year')
          .order('period_month')
          .order('id')
          .range(start, start + pageSize - 1);
      periods.addAll(
        rows
            .map(PayrollDashboardPeriod.fromMap)
            .where(
              (period) =>
                  finalizedPayrollPeriodStatuses.contains(period.status),
            ),
      );
      if (rows.length < pageSize) break;
    }

    if (periods.isEmpty) {
      return CompanyAdminPayrollDashboardData.empty(companyId: companyId);
    }

    final periodIds = periods.map((period) => period.id).toList();
    final (employeeRows, centerRows) =
        await (
          _loadFinalizedRows(
            companyId,
            periodIds,
            'payroll_records',
            'id,payroll_period_id,employee_id,base_salary,overtime_hours,overtime_amount,'
                'bonus_amount,allowance_amount,gross_salary,employee_insurance,'
                'employer_insurance,tax_amount,absence_amount,other_deductions,advance_amount,net_salary',
          ),
          _loadFinalizedRows(
            companyId,
            periodIds,
            'payroll_cost_center_records',
            'id,payroll_period_id,cost_center_id,employee_count,base_salary,seniority_salary,'
                'meal_allowance,housing_allowance,marital_allowance,overtime_amount,mission_allowance,'
                'performance_bonus,production_increase_bonus,monthly_seniority_benefit,'
                'monthly_end_service_bonus,mission_travel_cost,employer_insurance,'
                'unemployment_insurance,net_paid_amount',
          ),
        ).wait;

    final payrollRecords = employeeRows.map(PayrollDashboardRecord.fromMap);
    final costCenterRecords =
        centerRows.map(PayrollCostCenterDashboardRecord.fromMap).toList();

    final costCenterIds =
        costCenterRecords
            .map((e) => e.costCenterId)
            .where((e) => e.isNotEmpty)
            .toSet()
            .toList();

    Map<String, String> costCenterNames = {};

    if (costCenterIds.isNotEmpty) {
      final centersResponse = await client
          .from('cost_centers')
          .select('id, name')
          .eq('company_id', companyId)
          .inFilter('id', costCenterIds);

      costCenterNames = {
        for (final row in (centersResponse as List))
          row['id'].toString(): row['name']?.toString() ?? 'بدون نام',
      };
    }

    final employeesByPeriod = <String, List<PayrollDashboardRecord>>{};
    final centersByPeriod = <String, List<PayrollCostCenterDashboardRecord>>{};
    for (final record in payrollRecords) {
      (employeesByPeriod[record.payrollPeriodId] ??= []).add(record);
    }
    for (final record in costCenterRecords) {
      (centersByPeriod[record.payrollPeriodId] ??= []).add(record);
    }

    final monthly = [
      for (final period in periods)
        if (employeesByPeriod.containsKey(period.id) ||
            centersByPeriod.containsKey(period.id))
          PayrollDashboardMonthlyData.fromPeriod(
            period: period,
            records: employeesByPeriod[period.id] ?? const [],
            units: centersByPeriod[period.id] ?? const [],
            costCenterNames: costCenterNames,
          ),
    ];

    return CompanyAdminPayrollDashboardData(
      companyId: companyId,
      periods: periods,
      monthly: monthly,
      availableYears: periods.map((e) => e.periodYear).toSet().toList()..sort(),
      currentJalaliYear: Jalali.now().year,
    );
  }

  Future<List<Map<String, dynamic>>> _loadFinalizedRows(
    String companyId,
    List<String> periodIds,
    String table,
    String columns,
  ) async {
    const pageSize = 100;
    const filterSize = 50;
    final result = <Map<String, dynamic>>[];
    // شناسه‌های تأییدشده در گروه‌های کوچک فرستاده می‌شوند تا URL بلند نشود.
    for (var offset = 0; offset < periodIds.length; offset += filterSize) {
      final ids = periodIds.skip(offset).take(filterSize).toList();
      for (var start = 0; ; start += pageSize) {
        final rows = await client
            .from(table)
            .select(columns)
            .eq('company_id', companyId)
            .inFilter('payroll_period_id', ids)
            .order('id')
            .range(start, start + pageSize - 1);
        result.addAll(rows);
        if (rows.length < pageSize) break;
      }
    }
    return result;
  }
}

class CompanyAdminPayrollDashboardData {
  final String companyId;
  final List<PayrollDashboardPeriod> periods;
  final List<PayrollDashboardMonthlyData> monthly;
  final List<int> availableYears;
  final int currentJalaliYear;

  const CompanyAdminPayrollDashboardData({
    required this.companyId,
    required this.periods,
    required this.monthly,
    required this.availableYears,
    required this.currentJalaliYear,
  });

  factory CompanyAdminPayrollDashboardData.empty({required String companyId}) {
    return CompanyAdminPayrollDashboardData(
      companyId: companyId,
      periods: const [],
      monthly: const [],
      availableYears: const [],
      currentJalaliYear: Jalali.now().year,
    );
  }
}

class PayrollDashboardTotals {
  PayrollDashboardTotals(Iterable<PayrollDashboardMonthlyData> months) {
    var cost = 0;
    var overtime = 0;
    int? net;
    for (final month in months) {
      cost += accountingCents(month.totalPayrollCost);
      overtime += accountingCents(month.overtimeAmount);
      employeeMonths += month.employeeCount;
      final paid = month.netPaidAmount;
      if (paid == null) {
        monthsMissingNet++;
      } else {
        net = (net ?? 0) + accountingCents(paid);
      }
    }
    totalPayrollCost = cost / 100;
    overtimeAmount = overtime / 100;
    netPaidAmount = net == null ? null : net / 100;
  }

  late final double totalPayrollCost;
  late final double overtimeAmount;
  late final double? netPaidAmount;
  int employeeMonths = 0;
  int monthsMissingNet = 0;
}

class PayrollDashboardPeriod {
  final String id;
  final int periodYear;
  final int periodMonth;
  final String status;

  const PayrollDashboardPeriod({
    required this.id,
    required this.periodYear,
    required this.periodMonth,
    required this.status,
  });

  factory PayrollDashboardPeriod.fromMap(Map<String, dynamic> map) {
    return PayrollDashboardPeriod(
      id: map['id'].toString(),
      periodYear: _toInt(map['period_year']),
      periodMonth: _toInt(map['period_month']),
      status: map['status']?.toString() ?? '',
    );
  }

  String get monthName {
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

    if (periodMonth >= 1 && periodMonth <= 12) {
      return months[periodMonth - 1];
    }

    return 'ماه $periodMonth';
  }

  String get label => '$monthName $periodYear';

  String get shortLabel => monthName;
}

class PayrollDashboardRecord {
  final String id;
  final String payrollPeriodId;
  final String employeeId;

  final double baseSalary;
  final double overtimeHours;
  final double overtimeAmount;
  final double bonusAmount;
  final double allowanceAmount;
  final double grossSalary;

  final double employeeInsurance;
  final double employerInsurance;
  final double taxAmount;
  final double absenceAmount;
  final double otherDeductions;
  final double advanceAmount;
  final double netSalary;

  const PayrollDashboardRecord({
    required this.id,
    required this.payrollPeriodId,
    required this.employeeId,
    required this.baseSalary,
    required this.overtimeHours,
    required this.overtimeAmount,
    required this.bonusAmount,
    required this.allowanceAmount,
    required this.grossSalary,
    required this.employeeInsurance,
    required this.employerInsurance,
    required this.taxAmount,
    required this.absenceAmount,
    required this.otherDeductions,
    required this.advanceAmount,
    required this.netSalary,
  });

  factory PayrollDashboardRecord.fromMap(Map<String, dynamic> map) {
    return PayrollDashboardRecord(
      id: map['id'].toString(),
      payrollPeriodId: map['payroll_period_id'].toString(),
      employeeId: map['employee_id'].toString(),
      baseSalary: _toDouble(map['base_salary']),
      overtimeHours: _toDouble(map['overtime_hours']),
      overtimeAmount: _toDouble(map['overtime_amount']),
      bonusAmount: _toDouble(map['bonus_amount']),
      allowanceAmount: _toDouble(map['allowance_amount']),
      grossSalary: _toDouble(map['gross_salary']),
      employeeInsurance: _toDouble(map['employee_insurance']),
      employerInsurance: _toDouble(map['employer_insurance']),
      taxAmount: _toDouble(map['tax_amount']),
      absenceAmount: _toDouble(map['absence_amount']),
      otherDeductions: _toDouble(map['other_deductions']),
      advanceAmount: _toDouble(map['advance_amount']),
      netSalary: _toDouble(map['net_salary']),
    );
  }
}

class PayrollCostCenterDashboardRecord with PayrollAmounts {
  final String id;
  final String payrollPeriodId;
  final String costCenterId;

  final double employeeCount;
  final double baseSalary;
  final double? netPaidAmount;
  final double senioritySalary;
  final double mealAllowance;
  final double housingAllowance;
  final double maritalAllowance;
  final double overtimeAmount;
  final double missionAllowance;
  final double performanceBonus;
  final double productionIncreaseBonus;
  final double monthlySeniorityBenefit;
  final double monthlyEndServiceBonus;
  final double missionTravelCost;
  final double employerInsurance;
  final double unemploymentInsurance;

  const PayrollCostCenterDashboardRecord({
    required this.id,
    required this.payrollPeriodId,
    required this.costCenterId,
    required this.employeeCount,
    required this.baseSalary,
    this.netPaidAmount,
    required this.senioritySalary,
    required this.mealAllowance,
    required this.housingAllowance,
    required this.maritalAllowance,
    required this.overtimeAmount,
    required this.missionAllowance,
    required this.performanceBonus,
    required this.productionIncreaseBonus,
    required this.monthlySeniorityBenefit,
    required this.monthlyEndServiceBonus,
    required this.missionTravelCost,
    required this.employerInsurance,
    required this.unemploymentInsurance,
  });

  factory PayrollCostCenterDashboardRecord.fromMap(Map<String, dynamic> map) {
    return PayrollCostCenterDashboardRecord(
      id: map['id'].toString(),
      payrollPeriodId: map['payroll_period_id'].toString(),
      costCenterId: map['cost_center_id'].toString(),
      employeeCount: _toDouble(map['employee_count']),
      baseSalary: _toDouble(map['base_salary']),
      netPaidAmount:
          map['net_paid_amount'] == null
              ? null
              : _toDouble(map['net_paid_amount']),
      senioritySalary: _toDouble(map['seniority_salary']),
      mealAllowance: _toDouble(map['meal_allowance']),
      housingAllowance: _toDouble(map['housing_allowance']),
      maritalAllowance: _toDouble(map['marital_allowance']),
      overtimeAmount: _toDouble(map['overtime_amount']),
      missionAllowance: _toDouble(map['mission_allowance']),
      performanceBonus: _toDouble(map['performance_bonus']),
      productionIncreaseBonus: _toDouble(map['production_increase_bonus']),
      monthlySeniorityBenefit: _toDouble(map['monthly_seniority_benefit']),
      monthlyEndServiceBonus: _toDouble(map['monthly_end_service_bonus']),
      missionTravelCost: _toDouble(map['mission_travel_cost']),
      employerInsurance: _toDouble(map['employer_insurance']),
      unemploymentInsurance: _toDouble(map['unemployment_insurance']),
    );
  }

  double get totalCost => totalPayrollCost;
}

class PayrollDashboardMonthlyData {
  final PayrollDashboardPeriod period;

  final double overtimeAmount;
  final int employeeCount;
  final double totalPayrollCost;
  final double? netPaidAmount;
  final double perCapitaCost;

  final Map<String, double> costCenterCosts;
  final Map<String, double> costItems;

  const PayrollDashboardMonthlyData({
    required this.period,
    required this.overtimeAmount,
    required this.employeeCount,
    required this.totalPayrollCost,
    this.netPaidAmount,
    required this.perCapitaCost,
    required this.costCenterCosts,
    this.costItems = const {},
  });

  factory PayrollDashboardMonthlyData.fromPeriod({
    required PayrollDashboardPeriod period,
    required Iterable<PayrollDashboardRecord> records,
    required Iterable<PayrollCostCenterDashboardRecord> units,
    required Map<String, String> costCenterNames,
  }) {
    // ثبت واحدی مبنای همان دوره است. سوابق فردی دوره‌های قدیمی دوباره جمع نمی‌شوند.
    final useUnits = units.isNotEmpty;
    final employees =
        useUnits
            ? units.fold<int>(
              0,
              (total, unit) => total + unit.employeeCount.toInt(),
            )
            : records
                .map((row) => row.employeeId)
                .where((id) => id.isNotEmpty)
                .toSet()
                .length;
    final overtime =
        useUnits
            ? units.fold<double>(
              0,
              (total, unit) => total + unit.overtimeAmount,
            )
            : records.fold<double>(
              0,
              (total, row) => total + row.overtimeAmount,
            );
    final cost =
        useUnits
            ? units.fold<double>(0, (total, unit) => total + unit.totalCost)
            : records.fold<double>(
              0,
              (total, row) => total + row.grossSalary + row.employerInsurance,
            );
    final net =
        useUnits
            ? (units.any((unit) => unit.netPaidAmount == null)
                ? null
                : units.fold<double>(
                  0,
                  (total, unit) => total + unit.netPaidAmount!,
                ))
            : (records.isEmpty
                ? null
                : records.fold<double>(
                  0,
                  (total, row) => total + row.netSalary,
                ));
    final costCenterCosts = <String, double>{};
    for (final unit in units) {
      final name = costCenterNames[unit.costCenterId] ?? 'مرکز هزینه نامشخص';
      costCenterCosts.update(
        name,
        (total) => total + unit.totalCost,
        ifAbsent: () => unit.totalCost,
      );
    }
    return PayrollDashboardMonthlyData(
      period: period,
      overtimeAmount: overtime,
      employeeCount: employees,
      totalPayrollCost: cost,
      netPaidAmount: net,
      perCapitaCost: employees == 0 ? 0 : cost / employees,
      costCenterCosts: costCenterCosts,
      costItems: sumPayrollCosts(
        useUnits
            ? units.expand((unit) => unit.itemizedCosts)
            : records.expand(
              (row) => individualPayrollCostItems(
                gross: row.grossSalary,
                base: row.baseSalary,
                overtime: row.overtimeAmount,
                bonus: row.bonusAmount,
                allowance: row.allowanceAmount,
                insurance: row.employerInsurance,
              ),
            ),
      ),
    );
  }
}

double _toDouble(dynamic value) {
  if (value == null) {
    return 0;
  }

  if (value is num) {
    return value.toDouble();
  }

  return double.tryParse(value.toString().replaceAll(',', '')) ?? 0;
}

int _toInt(dynamic value) {
  if (value == null) {
    return 0;
  }

  if (value is int) {
    return value;
  }

  if (value is num) {
    return value.toInt();
  }

  return int.tryParse(value.toString()) ?? 0;
}
