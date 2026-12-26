import 'package:tarazyar/shared/domain/fiscal_chart_label.dart';
import 'package:tarazyar/shared/domain/finalized_financial_period.dart';
import 'package:tarazyar/consultant/companies/payroll/data/payroll_record_model.dart';
import 'package:tarazyar/consultant/companies/payroll/data/payroll_cost_center_record_model.dart';
import 'package:tarazyar/shared/presentation/widgets/finance_period_chart.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';
import 'package:tarazyar/shared/domain/payroll_amounts.dart';
import 'package:tarazyar/shared/presentation/widgets/payroll_cost_share_chart.dart';
import 'package:flutter/material.dart';
import 'package:tarazyar/core/constants/brand.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:tarazyar/consultant/dashboard/presentation/widgets/company_scaffold.dart';

class PayrollDashboardPage extends StatefulWidget {
  const PayrollDashboardPage({super.key, required this.companyId});

  final String companyId;

  @override
  State<PayrollDashboardPage> createState() => _PayrollDashboardPageState();
}

class _PayrollDashboardPageState extends State<PayrollDashboardPage> {
  final SupabaseClient _supabase = Supabase.instance.client;

  bool _loading = true;
  String? _error;

  List<_PayrollPeriod> _periods = [];
  List<PayrollCostCenterRecordModel> _records = [];
  List<_CostCenterSummary> _costCenters = [];

  int _employeeCount = 0;

  double _grossSalary = 0;
  double _employerInsurance = 0;
  double _unemploymentInsurance = 0;
  double _totalPersonnelCost = 0;

  _PayrollPeriod? get _latestPeriod {
    final filled = _records.map((record) => record.payrollPeriodId).toSet();
    return _periods.where((period) =>
      period.status != 'draft' || filled.contains(period.id),
    ).lastOrNull ?? _periods.firstOrNull;
  }

  Iterable<PayrollCostCenterRecordModel> get _finalizedRecords {
    final approvedIds = {
      for (final period in _periods)
        if (finalizedPayrollPeriodStatuses.contains(period.status)) period.id,
    };
    return _records.where((record) => approvedIds.contains(record.payrollPeriodId));
  }

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await Future.wait([_loadPeriods(), _loadRecords(), _loadEmployeeCount()]);
      await _loadFinalizedIndividualRecords();

      _calculateTotals();

      if (!mounted) return;

      setState(() {
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _loadPeriods() async {
    final response = await _supabase
        .from('payroll_periods')
        .select('''
          id,
          company_id,
          period_year,
          period_month,
          status,
          notes,
          created_at,
          updated_at
        ''')
        .eq('company_id', widget.companyId)
        .order('period_year', ascending: true)
        .order('period_month', ascending: true);

    final rows = List<Map<String, dynamic>>.from(response as List);

    _periods = rows.map(_PayrollPeriod.fromMap).toList();
  }

  Future<void> _loadRecords() async {
    final response = await _supabase
        .from('payroll_cost_center_records')
        .select('''
          id,
          company_id,
          payroll_period_id,
          cost_center_id,
          employee_count,
          base_salary,
          seniority_salary,
          meal_allowance,
          housing_allowance,
          marital_allowance,
          overtime_amount,
          mission_allowance,
          performance_bonus,
          production_increase_bonus,
          monthly_seniority_benefit,
          monthly_end_service_bonus,
          mission_travel_cost,
          employer_insurance,
          unemployment_insurance,
          created_at,
          updated_at,
          cost_centers (
            id,
            name,
            code
          )
        ''')
        .eq('company_id', widget.companyId);

    final rows = List<Map<String, dynamic>>.from(response as List);

    _records = rows.map(PayrollCostCenterRecordModel.fromMap).toList();
  }

  Future<void> _loadEmployeeCount() async {
    try {
      final response = await _supabase
          .from('employees')
          .select('id')
          .eq('company_id', widget.companyId)
          .count(CountOption.exact);

      _employeeCount = response.count ?? 0;
    } catch (_) {
      _employeeCount = 0;
    }
  }

  Future<void> _loadFinalizedIndividualRecords() async {
    final unitPeriodIds = _records.map((record) => record.payrollPeriodId).toSet();
    final legacyPeriodIds = [
      for (final period in _periods)
        if (finalizedPayrollPeriodStatuses.contains(period.status) &&
            !unitPeriodIds.contains(period.id))
          period.id,
    ];
    if (legacyPeriodIds.isEmpty) return;

    // ثبت واحدی اولویت دارد تا سابقهٔ فردی همان دوره دوباره جمع نشود.
    const pageSize = 100;
    for (var start = 0; ; start += pageSize) {
      final page = await _supabase
          .from('payroll_records')
          .select(
            'id,company_id,payroll_period_id,employee_id,base_salary,'
            'overtime_amount,bonus_amount,allowance_amount,gross_salary,'
            'employer_insurance,net_salary,created_at,updated_at',
          )
          .eq('company_id', widget.companyId)
          .inFilter('payroll_period_id', legacyPeriodIds)
          .order('id')
          .range(start, start + pageSize - 1);
      for (final row in page) {
        _records.add(_IndividualPayrollChartRecord(PayrollRecordModel.fromMap(row)));
      }
      if (page.length < pageSize) return;
    }
  }

  void _calculateTotals() {
    double gross = 0;
    double employerInsurance = 0;
    double unemploymentInsurance = 0;

    final Map<String, _CostCenterSummary> centerMap = {};

    for (final record in _finalizedRecords) {
      gross += record.grossPay;
      employerInsurance += record.employerInsurance;
      unemploymentInsurance += record.unemploymentInsurance;

      final existing = centerMap[record.costCenterId];

      if (existing == null) {
        centerMap[record.costCenterId] = _CostCenterSummary(
          id: record.costCenterId,
          name: record.costCenterName ?? 'مرکز هزینه',
          code: record.costCenterCode,
          employeeCount: record.employeeCount,
          grossSalary: record.grossPay,
          employerInsurance: record.employerInsurance,
          totalCost: record.totalPayrollCost,
        );
      } else {
        centerMap[record.costCenterId] = existing.copyWith(
          employeeCount: existing.employeeCount + record.employeeCount,
          grossSalary: existing.grossSalary + record.grossPay,
          employerInsurance:
              existing.employerInsurance + record.employerInsurance,
          totalCost: existing.totalCost + record.totalPayrollCost,
        );
      }
    }

    if (_employeeCount == 0) {
      final latest = _latestPeriod;

      if (latest != null) {
        _employeeCount = _finalizedRecords
            .where((record) => record.payrollPeriodId == latest.id)
            .fold<int>(0, (sum, record) => sum + record.employeeCount);
      }
    }

    _grossSalary = gross;
    _employerInsurance = employerInsurance;
    _unemploymentInsurance = unemploymentInsurance;

    _totalPersonnelCost = _finalizedRecords.fold(0, (total, record) => total + record.totalPayrollCost);

    _costCenters =
        centerMap.values.toList()
          ..sort((a, b) => b.totalCost.compareTo(a.totalCost));
  }

  List<_PeriodChartData> _buildPeriodChartData() {
    final periods = {for (final period in _periods) period.id: period};
    final map = <int, _PeriodChartData>{};
    for (final record in _finalizedRecords) {
      final period = periods[record.payrollPeriodId];
      if (period == null) continue;
      final item = map.putIfAbsent(period.sortKey, () => _PeriodChartData(period: period));

      item.employeeCount += record.employeeCount;
      item.baseSalary += record.baseSalary;
      item.benefits += record.regularBenefits;
      item.overtime += record.overtimeAmount;
      item.bonus += record.performanceBonus + record.productionIncreaseBonus;
      item.mission += record.missionAllowance;

      item.employerInsurance += record.employerInsurance;
      item.unemploymentInsurance += record.unemploymentInsurance;

      item.grossSalary += record.grossPay;
      item.totalCost += record.totalPayrollCost;

      item.benefitsForEmployer += record.totalAllowances;
      item.employerObligations += record.totalEmployerCosts;
    }

    final result =
        map.values.toList()
          ..sort((a, b) => a.period.sortKey.compareTo(b.period.sortKey));

    if (result.length > 12) {
      return result.sublist(result.length - 12);
    }

    return result;
  }

  List<_TrendPoint> _salaryTrend() {
    return _buildPeriodChartData()
        .map(
          (item) => _TrendPoint(
            label: fiscalChartLabel(item.period.year, item.period.month),
            value: item.grossSalary,
            secondaryValue: item.employeeCount.toDouble(),
          ),
        )
        .toList();
  }

  List<_TrendPoint> _benefitTrend() {
    return _buildPeriodChartData()
        .map(
          (item) => _TrendPoint(
            label: fiscalChartLabel(item.period.year, item.period.month),
            value: item.benefitsForEmployer,
            secondaryValue: item.employerObligations,
          ),
        )
        .toList();
  }

  List<_CompositionPoint> _compositionTrend() {
    return _buildPeriodChartData()
        .map(
          (item) => _CompositionPoint(
            label: fiscalChartLabel(item.period.year, item.period.month),
            base: item.baseSalary,
            benefits: item.benefits,
            overtime: item.overtime,
            bonus: item.bonus,
            mission: item.mission,
          ),
        )
        .toList();
  }

  List<_TrendPoint> _overtimeTrend() {
    return _buildPeriodChartData().map((item) {
      final percentage =
          item.totalCost == 0 ? 0.0 : (item.overtime / item.totalCost * 100.0);

      return _TrendPoint(
        label: fiscalChartLabel(item.period.year, item.period.month),
        value: item.overtime,
        secondaryValue: percentage,
      );
    }).toList();
  }

  List<_TrendPoint> _insuranceTrend() {
    return _buildPeriodChartData()
        .map(
          (item) => _TrendPoint(
            label: fiscalChartLabel(item.period.year, item.period.month),
            value: item.employerInsurance,
            secondaryValue: item.unemploymentInsurance,
          ),
        )
        .toList();
  }

  List<_HorizontalPoint> _costAnalysis() {
    return _costCenters
        .take(6)
        .map(
          (item) => _HorizontalPoint(
            label: item.name,
            value: item.totalCost,
          ),
        )
        .toList();
  }

  String _formatMoney(double value) {
    return formatAccountingAmount(value).replaceAll(',', '٬');
  }

  String _formatCompact(double value) {
    if (value >= 1000) {
      return '${(value / 1000.0).toStringAsFixed(1)} میلیارد';
    }

    if (value >= 1) {
      return '${value.toStringAsFixed(0)} میلیون';
    }

    return '۰';
  }

  String _statusTitle(String status) {
    switch (status) {
      case 'draft':
        return 'پیش‌نویس';
      case 'pending_ceo':
        return 'در انتظار تأیید مدیرعامل';
      case 'ceo_approved':
        return 'تأیید مدیرعامل';
      case 'pending_consultant':
        return 'در انتظار تأیید مشاور';
      case 'consultant_approved':
        return 'تأیید نهایی مشاور';
      case 'rejected':
        return 'رد شده';
      case 'paid':
        return 'تأیید نهایی';
      case 'cancelled':
        return 'لغو شده';
      default:
        return status;
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'paid':
      case 'consultant_approved':
      case 'ceo_approved':
        return const Color(0xFF16805C);
      case 'pending_ceo':
      case 'pending_consultant':
        return const Color(0xFFE38B22);
      case 'rejected':
        return const Color(0xFFD94C4C);
      case 'cancelled':
        return const Color(0xFF777777);
      default:
        return const Color(0xFF3978B8);
    }
  }

  void _go(String route) {
    context.go(route);
  }

  @override
  Widget build(BuildContext context) {
    return CompanyScaffold(
      companyId: widget.companyId,
      currentRoute:
          '/consultant/companies/${widget.companyId}/payroll/dashboard',
      title: 'داشبورد حقوق و دستمزد',
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return _buildError();
    }

    return RefreshIndicator(
      onRefresh: _loadDashboard,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 35),
        children: [
          _buildHero(),
          const SizedBox(height: 14),
          _buildKpis(),
          const SizedBox(height: 14),
          _buildOverallSummary(),
          const SizedBox(height: 14),
          PayrollCostShareChart(costs: sumPayrollCosts(_finalizedRecords.expand((row) => row.itemizedCosts))),
          const SizedBox(height: 14),
          _buildCharts(),
          const SizedBox(height: 14),
          _buildQuickAccess(),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 600),
        padding: const EdgeInsets.all(25),
        margin: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Brand.line),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 55,
              color: Colors.red,
            ),
            const SizedBox(height: 14),
            const Text(
              'خطا در دریافت اطلاعات داشبورد',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Text(
              _error ?? '',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.grey,
                fontSize: 11,
                height: 1.7,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: _loadDashboard,
              icon: const Icon(Icons.refresh),
              label: const Text('تلاش مجدد'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHero() {
    final latest = _latestPeriod;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF0D6249), Color(0xFF063D2F)],
        ),
        borderRadius: BorderRadius.all(Radius.circular(18)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 700;

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _heroText(latest),
                const SizedBox(height: 14),
                _heroButtons(),
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: _heroText(latest)),
              const SizedBox(width: 20),
              _heroButtons(),
            ],
          );
        },
      ),
    );
  }

  Widget _heroText(_PayrollPeriod? latest) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'داشبورد حقوق و دستمزد',
          style: TextStyle(
            color: Colors.white,
            fontSize: 23,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'نمای کلی و تجمیعی اطلاعات حقوق و دستمزد شرکت',
          style: TextStyle(color: Colors.white.withOpacity(0.72), fontSize: 12),
        ),
        const SizedBox(height: 13),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.10),
                borderRadius: BorderRadius.circular(25),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color:
                          latest == null
                              ? Colors.grey
                              : _statusColor(latest.status),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    latest == null ? 'بدون دوره' : _statusTitle(latest.status),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            if (latest != null)
              Text(
                'آخرین دوره: ${latest.title}',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.82),
                  fontSize: 11,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _heroButtons() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: () {
            _go('/consultant/companies/${widget.companyId}/payroll/periods');
          },
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: BorderSide(color: Colors.white.withOpacity(0.35)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
          icon: const Icon(Icons.calendar_month_outlined, size: 18),
          label: const Text('دوره‌های حقوق'),
        ),
        OutlinedButton.icon(
          onPressed: () {
            _go(
              '/consultant/companies/${widget.companyId}/payroll/cost-centers',
            );
          },
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: BorderSide(color: Colors.white.withOpacity(0.35)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
          icon: const Icon(Icons.account_tree_outlined, size: 18),
          label: const Text('مراکز هزینه'),
        ),
      ],
    );
  }

  Widget _buildKpis() {
    return LayoutBuilder(
      builder: (context, constraints) {
        int columns = 1;

        if (constraints.maxWidth >= 1050) {
          columns = 4;
        } else if (constraints.maxWidth >= 650) {
          columns = 2;
        }

        return GridView.count(
          crossAxisCount: columns,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: columns == 4 ? 2.9 : 3.0,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            _KpiCard(
              title: 'تعداد پرسنل',
              value: _employeeCount.toString(),
              unit: 'نفر',
              icon: Icons.groups_rounded,
              iconColor: Brand.navy,
            ),
            _KpiCard(
              title: 'جمع حقوق و مزایای ناخالص',
              value: _formatMoney(_grossSalary),
              unit: 'ریال',
              icon: Icons.account_balance_wallet_outlined,
              iconColor: const Color(0xFF3475C4),
            ),
            _KpiCard(
              title: 'جمع تعهدات کارفرما',
              value: _formatMoney(_employerInsurance + _unemploymentInsurance),
              unit: 'ریال',
              icon: Icons.verified_user_outlined,
              iconColor: const Color(0xFF7651B8),
            ),
            _KpiCard(
              title: 'هزینه کل پرسنلی',
              value: _formatMoney(_totalPersonnelCost),
              unit: 'ریال',
              icon: Icons.bar_chart_rounded,
              iconColor: const Color(0xFFE27832),
            ),
          ],
        );
      },
    );
  }

  Widget _buildOverallSummary() {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 950) {
          return Column(
            children: [
              _buildWorkflow(),
              const SizedBox(height: 12),
              _buildCostCenters(),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 4, child: _buildWorkflow()),
            const SizedBox(width: 12),
            Expanded(flex: 6, child: _buildCostCenters()),
          ],
        );
      },
    );
  }

  Widget _buildWorkflow() {
    final latest = _latestPeriod;
    final status = latest?.status ?? 'draft';

    final steps = [
      _WorkflowStep(
        title: 'ثبت اطلاعات',
        subtitle: 'اطلاعات حقوق',
        active: true,
        done: status != 'draft',
      ),
      _WorkflowStep(
        title: 'تأیید مدیرعامل',
        subtitle: 'بررسی مدیرعامل',
        active: [
          'pending_ceo',
          'ceo_approved',
          'pending_consultant',
          'consultant_approved',
          'paid',
        ].contains(status),
        done: [
          'ceo_approved',
          'pending_consultant',
          'consultant_approved',
          'paid',
        ].contains(status),
      ),
      _WorkflowStep(
        title: 'تأیید نهایی',
        subtitle: 'بررسی مشاور',
        active: [
          'pending_consultant',
          'consultant_approved',
          'paid',
        ].contains(status),
        done: ['consultant_approved', 'paid'].contains(status),
      ),
    ];

    return _DashboardPanel(
      title: 'وضعیت آخرین دوره حقوق',
      trailing: TextButton(
        onPressed: () {
          _go('/consultant/companies/${widget.companyId}/payroll/periods');
        },
        child: const Text('مدیریت'),
      ),
      child: SizedBox(
        height: 145,
        child: Row(
          children: List.generate(steps.length, (index) {
            final step = steps[index];

            return Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        const SizedBox(height: 10),
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color:
                                step.done
                                    ? Brand.navy
                                    : step.active
                                    ? const Color(0xFFEAF4F0)
                                    : const Color(0xFFF0F2F3),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            step.done
                                ? Icons.check
                                : Icons.description_outlined,
                            size: 18,
                            color:
                                step.done
                                    ? Colors.white
                                    : step.active
                                    ? Brand.navy
                                    : Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          step.title,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color:
                                step.active
                                    ? const Color(0xFF174C3E)
                                    : Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          step.subtitle,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 8,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (index < steps.length - 1)
                    Expanded(
                      child: Container(
                        height: 2,
                        color:
                            step.done
                                ? Brand.navy
                                : const Color(0xFFE2E5E5),
                      ),
                    ),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildCostCenters() {
    return _DashboardPanel(
      title: 'تجمیع هزینه به تفکیک مرکز هزینه',
      trailing: TextButton(
        onPressed: () {
          _go('/consultant/companies/${widget.companyId}/payroll/cost-centers');
        },
        child: const Text('جزئیات'),
      ),
      child: SizedBox(
        height: 145,
        child:
            _costCenters.isEmpty
                ? const Center(
                  child: Text(
                    'هنوز اطلاعات مرکز هزینه ثبت نشده است.',
                    style: TextStyle(color: Colors.grey, fontSize: 11),
                  ),
                )
                : SingleChildScrollView(
                  child: Column(
                    children: [
                      _costCenterHeader(),
                      ..._costCenters.take(4).map(_costCenterRow),
                    ],
                  ),
                ),
      ),
    );
  }

  Widget _costCenterHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F7F7),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              'مرکز هزینه',
              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800),
            ),
          ),
          Expanded(
            child: Text(
              'پرسنل',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              'حقوق',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              'هزینه کل',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Widget _costCenterRow(_CostCenterSummary item) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: Color(0xFF16805C),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    item.name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Text(
              item.employeeCount.toString(),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 9),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              _formatCompact(item.grossSalary / 1000000.0),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 9),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              _formatCompact(item.totalCost / 1000000.0),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCharts() {
    final salary = _salaryTrend();
    final benefits = _benefitTrend();
    final composition = _compositionTrend();
    final overtime = _overtimeTrend();
    final insurance = _insuranceTrend();
    final costs = _costAnalysis();

    final cards = [
      _ChartCard(
        title: 'حقوق و تعداد کارمندان',
        child: FinancePeriodChart(
          labels: salary.map((point) => point.label).toList(),
          series: [
            FinanceSeries('حقوق ناخالص', Brand.chart[1], salary.map((point) => point.value).toList()),
            FinanceSeries('تعداد کارکنان', Brand.chart[4],
              salary.map((point) => point.secondaryValue).toList(), line: true, secondaryUnit: 'نفر'),
          ],
        ),
      ),
      _ChartCard(
        title: 'روند مزایای پرداختی و تعهدات کارفرما',
        child: FinancePeriodChart(
          labels: benefits.map((point) => point.label).toList(),
          series: [
            FinanceSeries('مزایای پرداختی', Brand.chart[1], benefits.map((point) => point.value).toList()),
            FinanceSeries('تعهدات کارفرما', Brand.chart[4], benefits.map((point) => point.secondaryValue).toList()),
          ],
        ),
      ),
      _ChartCard(
        title: 'ترکیب هزینه حقوق',
        child: FinancePeriodChart(
          labels: composition.map((point) => point.label).toList(),
          series: [
            FinanceSeries('حقوق پایه', Brand.chart[0], composition.map((point) => point.base).toList(), stackGroup: 'حقوق'),
            FinanceSeries('مزایا', Brand.chart[1], composition.map((point) => point.benefits).toList(), stackGroup: 'حقوق'),
            FinanceSeries('اضافه‌کاری', Brand.chart[2], composition.map((point) => point.overtime).toList(), stackGroup: 'حقوق'),
            FinanceSeries('پاداش', Brand.chart[3], composition.map((point) => point.bonus).toList(), stackGroup: 'حقوق'),
            FinanceSeries('مأموریت', Brand.chart[4], composition.map((point) => point.mission).toList(), stackGroup: 'حقوق'),
          ],
        ),
      ),
      _ChartCard(
        title: 'اضافه‌کاری و سهم آن',
        child: FinancePeriodChart(
          labels: overtime.map((point) => point.label).toList(),
          series: [
            FinanceSeries('مبلغ اضافه‌کاری', Brand.chart[1], overtime.map((point) => point.value).toList()),
            FinanceSeries('سهم از هزینهٔ کل', Brand.chart[4],
              overtime.map((point) => point.secondaryValue).toList(), line: true, percent: true),
          ],
        ),
      ),
      _ChartCard(
        title: 'روند بیمهٔ کارفرما و بیمهٔ بیکاری',
        child: FinancePeriodChart(
          labels: insurance.map((point) => point.label).toList(),
          series: [
            FinanceSeries('بیمهٔ کارفرما', Brand.chart[1], insurance.map((point) => point.value).toList(), line: true),
            FinanceSeries('بیمهٔ بیکاری', Brand.chart[4],
              insurance.map((point) => point.secondaryValue).toList(), line: true),
          ],
        ),
      ),
      _ChartCard(
        title: 'تحلیل هزینه مراکز',
        child: FinancePeriodChart(
          labels: costs.map((point) => point.label).toList(),
          xTitle: 'مرکز هزینه',
          transposed: true,
          series: [
            FinanceSeries('هزینهٔ مرکز', Brand.chart[1], costs.map((point) => point.value).toList()),
          ],
        ),
      ),
    ];
    return _DashboardPanel(
      title: 'تحلیل تجمیعی حقوق و دستمزد',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth >= 820
              ? (constraints.maxWidth - 12) / 2
              : constraints.maxWidth;
          return Wrap(spacing: 12, runSpacing: 12, children: [
            for (final card in cards) SizedBox(width: width, child: card),
          ]);
        },
      ),
    );
  }

  Widget _buildQuickAccess() {
    final items = [
      _QuickAccess(
        title: 'دوره‌های حقوق',
        subtitle: 'مدیریت دوره‌ها',
        icon: Icons.calendar_month_outlined,
        route: '/consultant/companies/${widget.companyId}/payroll/periods',
      ),
      _QuickAccess(
        title: 'مراکز هزینه',
        subtitle: 'مدیریت مراکز',
        icon: Icons.account_tree_outlined,
        route: '/consultant/companies/${widget.companyId}/payroll/cost-centers',
      ),
      _QuickAccess(
        title: 'پرسنل',
        subtitle: 'مدیریت پرسنل',
        icon: Icons.groups_outlined,
        route: '/consultant/companies/${widget.companyId}/payroll/employees',
      ),
      _QuickAccess(
        title: 'قراردادها',
        subtitle: 'مدیریت قراردادها',
        icon: Icons.description_outlined,
        route: '/consultant/companies/${widget.companyId}/payroll/contracts',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(right: 4, bottom: 10),
          child: Text(
            'دسترسی سریع',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            int columns = 1;

            if (constraints.maxWidth >= 1000) {
              columns = 4;
            } else if (constraints.maxWidth >= 650) {
              columns = 2;
            }

            return GridView.count(
              crossAxisCount: columns,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: columns == 4 ? 3 : 2.8,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children:
                  items.map((item) {
                    return InkWell(
                      onTap: () => _go(item.route),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Brand.line),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEAF4F0),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Icon(
                                item.icon,
                                color: Brand.navy,
                                size: 21,
                              ),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.title,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    item.subtitle,
                                    style: const TextStyle(
                                      color: Colors.grey,
                                      fontSize: 9,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.arrow_back_rounded,
                              color: Brand.navy,
                              size: 18,
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
            );
          },
        ),
      ],
    );
  }
}

/* ========================================================================== */
/* MODELS                                                                     */
/* ========================================================================== */

class _IndividualPayrollChartRecord extends PayrollCostCenterRecordModel {
  _IndividualPayrollChartRecord(PayrollRecordModel record)
    : grossPay = record.grossSalary,
      allowances = record.allowanceAmount,
      super(
        id: record.id,
        companyId: record.companyId,
        payrollPeriodId: record.payrollPeriodId,
        costCenterId: '',
        costCenterName: 'سوابق فردی',
        employeeCount: 1,
        baseSalary: record.baseSalary,
        senioritySalary: 0,
        mealAllowance: 0,
        housingAllowance: 0,
        maritalAllowance: 0,
        overtimeAmount: record.overtimeAmount,
        missionAllowance: 0,
        performanceBonus: record.bonusAmount,
        productionIncreaseBonus: 0,
        monthlySeniorityBenefit: 0,
        monthlyEndServiceBonus: 0,
        missionTravelCost: 0,
        employerInsurance: record.employerInsurance,
        unemploymentInsurance: 0,
        netPaidAmount: record.netSalary,
        createdAt: record.createdAt,
        updatedAt: record.updatedAt,
      );

  final double allowances;

  @override
  double get regularBenefits => allowances;

  @override
  final double grossPay;

  @override
  List<(String, num)> get itemizedCosts => individualPayrollCostItems(
    gross: grossPay,
    base: baseSalary,
    overtime: overtimeAmount,
    bonus: performanceBonus,
    allowance: allowances,
    insurance: employerInsurance,
  );
}

class _PayrollPeriod {
  const _PayrollPeriod({
    required this.id,
    required this.companyId,
    required this.year,
    required this.month,
    required this.status,
    this.notes,
  });

  final String id;
  final String companyId;
  final int year;
  final int month;
  final String status;
  final String? notes;

  int get sortKey => year * 100 + month;

  String get monthName {
    const names = [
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

    if (month >= 1 && month <= 12) {
      return names[month - 1];
    }

    return 'ماه $month';
  }

  String get title => '$monthName $year';

  String get shortTitle {
    final y = year.toString();

    if (y.length >= 2) {
      return '$monthName ${y.substring(y.length - 2)}';
    }

    return title;
  }

  factory _PayrollPeriod.fromMap(Map<String, dynamic> map) {
    return _PayrollPeriod(
      id: map['id']?.toString() ?? '',
      companyId: map['company_id']?.toString() ?? '',
      year: _toInt(map['period_year']),
      month: _toInt(map['period_month']),
      status: map['status']?.toString() ?? 'draft',
      notes: map['notes']?.toString(),
    );
  }
}

class _PeriodChartData {
  _PeriodChartData({required this.period});

  final _PayrollPeriod period;

  int employeeCount = 0;

  double baseSalary = 0;
  double benefits = 0;
  double overtime = 0;
  double bonus = 0;
  double mission = 0;

  double employerInsurance = 0;
  double unemploymentInsurance = 0;

  double grossSalary = 0;
  double totalCost = 0;
  double benefitsForEmployer = 0;
  double employerObligations = 0;
}

class _CostCenterSummary {
  const _CostCenterSummary({
    required this.id,
    required this.name,
    required this.code,
    required this.employeeCount,
    required this.grossSalary,
    required this.employerInsurance,
    required this.totalCost,
  });

  final String id;
  final String name;
  final String? code;

  final int employeeCount;
  final double grossSalary;
  final double employerInsurance;
  final double totalCost;

  _CostCenterSummary copyWith({
    int? employeeCount,
    double? grossSalary,
    double? employerInsurance,
    double? totalCost,
  }) {
    return _CostCenterSummary(
      id: id,
      name: name,
      code: code,
      employeeCount: employeeCount ?? this.employeeCount,
      grossSalary: grossSalary ?? this.grossSalary,
      employerInsurance: employerInsurance ?? this.employerInsurance,
      totalCost: totalCost ?? this.totalCost,
    );
  }
}

class _TrendPoint {
  const _TrendPoint({
    required this.label,
    required this.value,
    this.secondaryValue = 0,
  });

  final String label;
  final double value;
  final double secondaryValue;
}

class _CompositionPoint {
  const _CompositionPoint({
    required this.label,
    required this.base,
    required this.benefits,
    required this.overtime,
    required this.bonus,
    required this.mission,
  });

  final String label;
  final double base;
  final double benefits;
  final double overtime;
  final double bonus;
  final double mission;
}

class _HorizontalPoint {
  const _HorizontalPoint({required this.label, required this.value});

  final String label;
  final double value;
}

class _WorkflowStep {
  const _WorkflowStep({
    required this.title,
    required this.subtitle,
    required this.active,
    required this.done,
  });

  final String title;
  final String subtitle;
  final bool active;
  final bool done;
}

class _QuickAccess {
  const _QuickAccess({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.route,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String route;
}

/* ========================================================================== */
/* PANELS                                                                     */
/* ========================================================================== */

class _DashboardPanel extends StatelessWidget {
  const _DashboardPanel({
    required this.title,
    required this.child,
    this.trailing,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Brand.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF183E34),
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.title,
    required this.value,
    required this.unit,
    required this.icon,
    required this.iconColor,
  });

  final String title;
  final String value;
  final String unit;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Brand.line),
      ),
      child: Row(
        children: [
          Container(
            width: 47,
            height: 47,
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0xFF727A78),
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        value,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      unit,
                      style: const TextStyle(color: Colors.grey, fontSize: 8),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/* ========================================================================== */
/* CHART CARD                                                                 */
/* ========================================================================== */

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Brand.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        child,
      ],
    ),
  );
}

int _toInt(dynamic value) {
  if (value is int) {
    return value;
  }

  if (value is double) {
    return value.round();
  }

  if (value is num) {
    return value.toInt();
  }

  return int.tryParse(value?.toString() ?? '') ?? 0;
}

double _toDouble(dynamic value) {
  if (value is double) {
    return value;
  }

  if (value is int) {
    return value.toDouble();
  }

  if (value is num) {
    return value.toDouble();
  }

  return double.tryParse(value?.toString() ?? '') ?? 0.0;
}
