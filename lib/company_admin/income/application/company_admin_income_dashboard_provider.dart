import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final companyAdminIncomeDashboardProvider =
    FutureProvider.autoDispose<CompanyAdminIncomeDashboardData>((ref) async {
      final repository = CompanyAdminIncomeDashboardRepository(
        Supabase.instance.client,
      );
      return repository.load();
    });

class CompanyAdminIncomeDashboardRepository {
  final SupabaseClient _supabase;

  CompanyAdminIncomeDashboardRepository(this._supabase);

  Future<String> _resolveCompanyId() async {
    final user = _supabase.auth.currentUser;
    if (user == null) {
      throw Exception('کاربر وارد سیستم نشده است.');
    }

    final membership =
        await _supabase
            .from('company_users')
            .select('company_id')
            .eq('user_id', user.id)
            .eq('role', 'company_admin')
            .eq('is_active', true)
            .limit(1)
            .maybeSingle();

    if (membership == null || membership['company_id'] == null) {
      throw Exception('شرکت فعال برای مدیرعامل پیدا نشد.');
    }

    return membership['company_id'].toString();
  }

  Future<CompanyAdminIncomeDashboardData> load() async {
    final companyId = await _resolveCompanyId();

    final responses = await Future.wait([
      _supabase
          .from('income_fiscal_years')
          .select('id, year, title, status')
          .eq('company_id', companyId)
          .order('year', ascending: false),

      _supabase
          .from('income_categories')
          .select('id, name, category_type, is_active')
          .eq('company_id', companyId),

      _supabase
          .from('income_records')
          .select('id, category_id, title, amount, income_date, status')
          .eq('company_id', companyId)
          .neq('status', 'cancelled')
          .order('income_date'),

      _supabase
          .from('income_fiscal_periods')
          .select('id, fiscal_year_id, year, month, title, status')
          .eq('company_id', companyId)
          .order('year')
          .order('month'),

      _supabase
          .from('income_recognitions')
          .select('id, fiscal_period_id, category_id, amount, description')
          .eq('company_id', companyId),

      _supabase
          .from('income_receivables')
          .select(
            'id, fiscal_period_id, title, amount, received_documents_amount, status',
          )
          .eq('company_id', companyId),
      _supabase
          .from('income_receivable_fiscal_periods')
          .select('id, year, month')
          .eq('company_id', companyId),
    ]);

    final years = _maps(responses[0]);
    final categories = _maps(responses[1]);
    final records = _maps(responses[2]);
    final periods = _maps(responses[3]);
    final recognitions = _maps(responses[4]);
    final receivables = _maps(responses[5]);

    return CompanyAdminIncomeDashboardData.build(
      companyId: companyId,
      years: years,
      categories: categories,
      records: records,
      periods: periods,
      recognitions: recognitions,
      receivables: receivables,
      receivablePeriods: _maps(responses[6]),
    );
  }

  static List<Map<String, dynamic>> _maps(dynamic response) {
    return (response as List)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }
}

class CompanyAdminIncomeDashboardData {
  final String companyId;
  final List<IncomeFiscalYearOption> fiscalYears;
  final int? selectedYear;
  final double totalIncome;
  final double previousPeriodIncome;
  final double growthPercent;
  final double operationalIncome;
  final double nonOperationalIncome;
  final double totalReceivables;
  final double receivedDocuments;
  final double outstandingReceivables;
  final int recognizedMonthCount;
  final List<IncomeMonthlyPoint> monthlyTrend;
  final List<IncomeCategoryPoint> categoryBreakdown;
  final List<IncomeMonthlyPoint> receivablesTrend;

  const CompanyAdminIncomeDashboardData({
    required this.companyId,
    required this.fiscalYears,
    required this.selectedYear,
    required this.totalIncome,
    required this.previousPeriodIncome,
    required this.growthPercent,
    required this.operationalIncome,
    required this.nonOperationalIncome,
    required this.totalReceivables,
    required this.receivedDocuments,
    required this.outstandingReceivables,
    required this.recognizedMonthCount,
    required this.monthlyTrend,
    required this.categoryBreakdown,
    required this.receivablesTrend,
  });

  factory CompanyAdminIncomeDashboardData.build({
    required String companyId,
    required List<Map<String, dynamic>> years,
    required List<Map<String, dynamic>> categories,
    required List<Map<String, dynamic>> records,
    required List<Map<String, dynamic>> periods,
    required List<Map<String, dynamic>> recognitions,
    required List<Map<String, dynamic>> receivables,
    List<Map<String, dynamic>> receivablePeriods = const [],
  }) {
    final fiscalYears = years.map(IncomeFiscalYearOption.fromMap).toList();

    final availableYears = [
      ...fiscalYears.map((year) => year.year),
      ...receivablePeriods.map((period) => _intValue(period['year'])),
    ].where((year) => year > 0);
    final selectedYear =
        fiscalYears.isNotEmpty
            ? fiscalYears.first.year
            : (availableYears.isEmpty
                ? null
                : availableYears.reduce((a, b) => a > b ? a : b));

    final categoryById = <String, Map<String, dynamic>>{
      for (final category in categories)
        if (category['id'] != null) category['id'].toString(): category,
    };

    final reportingEntries = _reportingEntries(
      periods: periods,
      records: records,
      recognitions: recognitions,
    );
    final yearEntries = reportingEntries.where(
      (row) => row.year == selectedYear,
    );
    final totalIncome = yearEntries.fold<double>(
      0,
      (sum, row) => sum + row.amount,
    );
    final recognizedMonthCount =
        yearEntries
            .where((row) => row.recognized)
            .map((row) => row.month)
            .toSet()
            .length;

    final monthlyOperational = List<double>.filled(12, 0);
    final monthlyNonOperational = List<double>.filled(12, 0);
    final categoryTotals = <String, double>{};
    final monthsWithIncome = <int>{};

    for (final row in yearEntries) {
      monthsWithIncome.add(row.month);
      final category = categoryById[row.category];
      final target =
          category?['category_type'] == 'non_operational'
              ? monthlyNonOperational
              : monthlyOperational;
      target[row.month - 1] += row.amount;
      categoryTotals.update(
        row.category,
        (amount) => amount + row.amount,
        ifAbsent: () => row.amount,
      );
    }

    final monthlyTrend = List.generate(
      12,
      (index) => IncomeMonthlyPoint(
        month: index + 1,
        label: _monthName(index + 1),
        hasData: monthsWithIncome.contains(index + 1),
        amount: monthlyOperational[index],
        secondaryAmount: monthlyNonOperational[index],
      ),
    );

    final categoryBreakdown =
        categoryTotals.entries.map((entry) {
            final category = categoryById[entry.key];
            return IncomeCategoryPoint(
              categoryId: entry.key,
              name: category?['name']?.toString() ?? 'بدون دسته‌بندی',
              categoryType:
                  category?['category_type']?.toString() ?? 'operational',
              amount: entry.value,
            );
          }).toList()
          ..sort((a, b) => b.amount.compareTo(a.amount));

    var operationalIncome = 0.0;
    var nonOperationalIncome = 0.0;

    for (final point in categoryBreakdown) {
      if (point.categoryType == 'non_operational') {
        nonOperationalIncome += point.amount;
      } else {
        operationalIncome += point.amount;
      }
    }

    // دورهٔ مطالبات شناسهٔ مستقل از دورهٔ شناسایی درآمد دارد.
    final receivablePeriodById = {
      for (final period in receivablePeriods)
        if (_intValue(period['year']) == selectedYear)
          period['id'].toString(): period,
    };
    final yearReceivables = receivables.where(
      (row) =>
          receivablePeriodById.containsKey(
            row['fiscal_period_id']?.toString(),
          ) &&
          row['status'] != 'cancelled',
    );

    var totalReceivables = 0.0;
    var receivedDocuments = 0.0;
    var outstandingReceivables = 0.0;

    final receivablesByMonth = <int, double>{};
    final documentsByMonth = <int, double>{};
    final outstandingByMonth = <int, double>{};
    for (final item in yearReceivables) {
      final amount = _number(item['amount']);
      final documents = _number(item['received_documents_amount']);
      final remaining =
          (amount - documents).clamp(0, double.infinity).toDouble();

      totalReceivables += amount;
      receivedDocuments += documents;
      outstandingReceivables += remaining;

      final period = receivablePeriodById[item['fiscal_period_id']?.toString()];
      final month = _intValue(period?['month']);

      if (month >= 1 && month <= 12) {
        receivablesByMonth[month] = (receivablesByMonth[month] ?? 0) + amount;
        documentsByMonth[month] = (documentsByMonth[month] ?? 0) + documents;
        outstandingByMonth[month] =
            (outstandingByMonth[month] ?? 0) + remaining;
      }
    }

    final previousIncome =
        selectedYear == null
            ? 0.0
            : reportingEntries
                .where((row) => row.year == selectedYear - 1)
                .fold<double>(0, (sum, row) => sum + row.amount);

    final growth =
        previousIncome == 0
            ? 0.0
            : ((totalIncome - previousIncome) / previousIncome) * 100;

    final receivablesTrend = List.generate(12, (index) {
      final month = index + 1;
      return IncomeMonthlyPoint(
        month: month,
        label: _monthName(month),
        amount: receivablesByMonth[month] ?? 0,
        secondaryAmount: documentsByMonth[month] ?? 0,
        remainingAmount: outstandingByMonth[month] ?? 0,
        hasData: receivablesByMonth.containsKey(month),
      );
    });

    return CompanyAdminIncomeDashboardData(
      companyId: companyId,
      fiscalYears: fiscalYears,
      selectedYear: selectedYear,
      totalIncome: totalIncome,
      previousPeriodIncome: previousIncome,
      growthPercent: growth,
      operationalIncome: operationalIncome,
      nonOperationalIncome: nonOperationalIncome,
      totalReceivables: totalReceivables,
      receivedDocuments: receivedDocuments,
      outstandingReceivables: outstandingReceivables,
      recognizedMonthCount: recognizedMonthCount,
      monthlyTrend: monthlyTrend,
      categoryBreakdown: categoryBreakdown,
      receivablesTrend: receivablesTrend,
    );
  }

  static List<_ReportingIncome> _reportingEntries({
    required List<Map<String, dynamic>> periods,
    required List<Map<String, dynamic>> records,
    required List<Map<String, dynamic>> recognitions,
  }) {
    final visiblePeriods = <String, (int, int)>{};
    const reportStatuses = {
      'submitted_to_company_admin',
      'submitted_to_consultant',
      'approved',
      'closed',
    };
    for (final period in periods) {
      final year = _intValue(period['year']);
      final month = _intValue(period['month']);
      if (year > 0 &&
          month >= 1 &&
          month <= 12 &&
          reportStatuses.contains(period['status'])) {
        visiblePeriods[period['id'].toString()] = (year, month);
      }
    }

    final recognizedMonths = <(int, int)>{};
    final entries = <_ReportingIncome>[];
    for (final row in recognitions) {
      final period = visiblePeriods[row['fiscal_period_id']?.toString()];
      if (period == null) continue;
      final (year, month) = period;
      recognizedMonths.add(period);
      entries.add((
        year: year,
        month: month,
        category: row['category_id']?.toString() ?? 'uncategorized',
        amount: _number(row['amount']),
        recognized: true,
      ));
    }

    // اگر شناسایی ماه به تأیید مدیر رسیده باشد، ثبت‌های روزانهٔ همان ماه دوباره جمع نمی‌شوند.
    for (final row in records) {
      final date = DateTime.tryParse(row['income_date']?.toString() ?? '');
      if (date == null) continue;
      final jalali = Gregorian.fromDateTime(date).toJalali();
      if (recognizedMonths.contains((jalali.year, jalali.month))) continue;
      entries.add((
        year: jalali.year,
        month: jalali.month,
        category: row['category_id']?.toString() ?? 'uncategorized',
        amount: _number(row['amount']),
        recognized: false,
      ));
    }
    return entries;
  }

  static String _monthName(int month) {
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
    return months[month - 1];
  }

  static double _number(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  static int _intValue(dynamic value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}

typedef _ReportingIncome =
    ({int year, int month, String category, double amount, bool recognized});

class IncomeFiscalYearOption {
  final String id;
  final int year;
  final String title;
  final String status;

  const IncomeFiscalYearOption({
    required this.id,
    required this.year,
    required this.title,
    required this.status,
  });

  factory IncomeFiscalYearOption.fromMap(Map<String, dynamic> map) {
    return IncomeFiscalYearOption(
      id: map['id'].toString(),
      year: int.tryParse(map['year'].toString()) ?? 0,
      title: map['title']?.toString() ?? '',
      status: map['status']?.toString() ?? 'open',
    );
  }
}

class IncomeMonthlyPoint {
  final int month;
  final String label;
  final double amount;
  final double secondaryAmount;
  final double remainingAmount;
  final bool hasData;

  const IncomeMonthlyPoint({
    required this.month,
    required this.label,
    required this.amount,
    this.secondaryAmount = 0,
    this.remainingAmount = 0,
    this.hasData = true,
  });
}

class IncomeCategoryPoint {
  final String categoryId;
  final String name;
  final String categoryType;
  final double amount;

  const IncomeCategoryPoint({
    required this.categoryId,
    required this.name,
    required this.categoryType,
    required this.amount,
  });
}
