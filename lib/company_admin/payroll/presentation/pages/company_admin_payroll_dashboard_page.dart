import 'package:tarazyar/shared/domain/fiscal_chart_label.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';
import 'package:tarazyar/core/constants/brand.dart';
import 'package:tarazyar/shared/presentation/widgets/finance_period_chart.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:tarazyar/company_admin/dashboard/presentation/widgets/company_admin_scaffold.dart';
import 'package:tarazyar/company_admin/payroll/application/company_admin_payroll_dashboard_provider.dart';

const _pageBackground = Brand.canvas;
const _borderColor = Brand.line;
const _textSecondary = Color(0xff64748b);
const _primaryColor = Color(0xff2563eb);

class CompanyAdminPayrollDashboardPage extends ConsumerWidget {
const CompanyAdminPayrollDashboardPage({super.key});

@override
Widget build(BuildContext context, WidgetRef ref) {
final payrollState = ref.watch(companyAdminPayrollDashboardProvider);

return payrollState.when(
loading: () => const CompanyAdminScaffold(
child: Scaffold(
backgroundColor: _pageBackground,
body: Center(child: CircularProgressIndicator()),
),
),
error: (error, stackTrace) => CompanyAdminScaffold(
child: Scaffold(
backgroundColor: _pageBackground,
body: Center(
child: Padding(
padding: const EdgeInsets.all(24),
child: _ErrorState(error: error),
),
),
),
),
data: (data) => CompanyAdminScaffold(
child: CompanyAdminPayrollDashboardView(
data: data,
onRefresh: () async {
ref.invalidate(companyAdminPayrollDashboardProvider);
await ref.read(companyAdminPayrollDashboardProvider.future);
},
),
),
);
}
}

class CompanyAdminPayrollDashboardView extends StatelessWidget {
final CompanyAdminPayrollDashboardData data;
final Future<void> Function() onRefresh;

const CompanyAdminPayrollDashboardView({
super.key,
required this.data,
required this.onRefresh,
});

@override
Widget build(BuildContext context) {
final monthly = data.monthly;

return Directionality(
textDirection: TextDirection.rtl,
child: Container(
color: _pageBackground,
child: SafeArea(
child: RefreshIndicator(
onRefresh: onRefresh,
child: SingleChildScrollView(
physics: const AlwaysScrollableScrollPhysics(),
padding: const EdgeInsets.all(20),
child: Column(
crossAxisAlignment: CrossAxisAlignment.stretch,
children: [
_Header(data: data),
const SizedBox(height: 20),
if (monthly.isEmpty)
_EmptyState(year: data.currentJalaliYear)
else ...[
_SummaryCards(monthly: monthly),
const SizedBox(height: 20),
_ChartCard(
title: 'روند مبلغ اضافه‌کاری',
subtitle:
'مقایسه مبلغ اضافه‌کاری در دوره‌های تأیید نهایی',
height: 310,
child: _OvertimeColumnChart(monthly: monthly),
),
const SizedBox(height: 18),
_ChartCard(
title: 'مقایسه هزینه مراکز هزینه',
subtitle:
'هزینه ثبت‌شده برای مراکز هزینه در دوره‌های تأیید نهایی',
height: 350,
child: _CostCenterBarChart(monthly: monthly),
),
const SizedBox(height: 18),
LayoutBuilder(
builder: (context, constraints) {
final perCapita = _ChartCard(
title: 'روند هزینه سرانه کارکنان',
subtitle:
'هزینه کل حقوق و دستمزد به ازای هر نفر',
height: 320,
child: _PayrollTrend(
  monthly: monthly,
  title: 'هزینه سرانه',
  value: (item) => item.perCapitaCost,
  color: const Color(0xff7c3aed),
),
);

final employees = _ChartCard(
title: 'روند تعداد کارکنان',
subtitle:
'تعداد کارکنان دارای رکورد حقوق در هر دوره',
height: 320,
child: _PayrollTrend(
  monthly: monthly,
  title: 'تعداد کارکنان',
  value: (item) => item.employeeCount,
  color: const Color(0xff059669),
  unit: 'نفر',
),
);

if (constraints.maxWidth < 900) {
return Column(
children: [
perCapita,
const SizedBox(height: 18),
employees,
],
);
}

return Row(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Expanded(child: perCapita),
const SizedBox(width: 18),
Expanded(child: employees),
],
);
},
),
const SizedBox(height: 18),
_ChartCard(
title: 'روند کل هزینه حقوق و دستمزد',
subtitle: 'حقوق ناخالص به‌علاوه بیمه سهم کارفرما',
height: 320,
child: _PayrollTrend(
  monthly: monthly,
  title: 'کل هزینه حقوق و دستمزد',
  value: (item) => item.totalPayrollCost,
  color: const Color(0xff2563eb),
),
),
],
],
),
),
),
),
),
);
}
}

// ============================================================
// HEADER
// ============================================================

class _Header extends StatelessWidget {
final CompanyAdminPayrollDashboardData data;

const _Header({required this.data});

@override
Widget build(BuildContext context) {
final latest = data.monthly.isEmpty ? null : data.monthly.last;

return Container(
padding: const EdgeInsets.all(22),
decoration: _cardDecoration(),
child: LayoutBuilder(
builder: (context, constraints) {
final compact = constraints.maxWidth < 600;

final heading = Row(
children: [
Container(
width: 54,
height: 54,
decoration: BoxDecoration(
color: const Color(0xffeef6ff),
borderRadius: BorderRadius.circular(15),
),
child: const Icon(
Icons.payments_outlined,
color: Color(0xff1677d2),
size: 29,
),
),
const SizedBox(width: 14),
const Expanded(
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Text(
'داشبورد حقوق و دستمزد',
style: TextStyle(
fontSize: 20,
fontWeight: FontWeight.w800,
),
),
SizedBox(height: 5),
Text(
'پایش هزینه نیروی انسانی و روند حقوق و دستمزد',
style: TextStyle(
color: _textSecondary,
fontSize: 12,
),
),
],
),
),
],
);

final period = latest == null
? const SizedBox.shrink()
    : Container(
padding: const EdgeInsets.symmetric(
horizontal: 14,
vertical: 10,
),
decoration: BoxDecoration(
color: const Color(0xfff0fdf4),
borderRadius: BorderRadius.circular(12),
),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
const Text(
'آخرین دوره تأییدشده',
style: TextStyle(
fontSize: 11,
color: _textSecondary,
),
),
const SizedBox(height: 4),
Text(
latest.period.label,
style: const TextStyle(
fontWeight: FontWeight.w800,
color: Color(0xff15803d),
),
),
],
),
);

if (compact) {
return Column(
crossAxisAlignment: CrossAxisAlignment.stretch,
children: [
heading,
if (latest != null) ...[
const SizedBox(height: 16),
Align(
alignment: Alignment.centerRight,
child: period,
),
],
],
);
}

return Row(
children: [
Expanded(child: heading),
if (latest != null) ...[
const SizedBox(width: 16),
period,
],
],
);
},
),
);
}
}

// ============================================================
// SUMMARY CARDS
// ============================================================

class _SummaryCards extends StatelessWidget {
final List<PayrollDashboardMonthlyData> monthly;

const _SummaryCards({required this.monthly});

@override
Widget build(BuildContext context) {
final latest = monthly.last;

return LayoutBuilder(
builder: (context, constraints) {
final columns = constraints.maxWidth >= 1100
? 4
    : constraints.maxWidth >= 600
? 2
    : 1;

final spacing = 14.0;
final width =
(constraints.maxWidth - (spacing * (columns - 1))) /
columns;

final cards = [
_SummaryCard(
width: width,
title: 'کل هزینه حقوق',
value: _money(latest.totalPayrollCost),
icon: Icons.account_balance_wallet_outlined,
iconColor: const Color(0xff2563eb),
),
_SummaryCard(
width: width,
title: 'خالص پرداختی',
value: latest.netPaidAmount == null ? 'ثبت نشده' : _money(latest.netPaidAmount!),
icon: Icons.payments_outlined,
iconColor: const Color(0xff087f8c),
),
_SummaryCard(
width: width,
title: 'تعداد کارکنان',
value: _number(latest.employeeCount),
icon: Icons.groups_outlined,
iconColor: const Color(0xff059669),
),
_SummaryCard(
width: width,
title: 'هزینه سرانه',
value: _money(latest.perCapitaCost),
icon: Icons.person_outline,
iconColor: const Color(0xff7c3aed),
),
_SummaryCard(
width: width,
title: 'مبلغ اضافه‌کاری',
value: _money(latest.overtimeAmount),
icon: Icons.more_time_outlined,
iconColor: const Color(0xffea580c),
),
];

return Wrap(
spacing: spacing,
runSpacing: spacing,
children: cards,
);
},
);
}
}

class _SummaryCard extends StatelessWidget {
final double width;
final String title;
final String value;
final IconData icon;
final Color iconColor;

const _SummaryCard({
required this.width,
required this.title,
required this.value,
required this.icon,
required this.iconColor,
});

@override
Widget build(BuildContext context) {
return SizedBox(
width: width,
child: Container(
constraints: const BoxConstraints(minHeight: 100),
padding: const EdgeInsets.all(17),
decoration: _cardDecoration(),
child: Row(
children: [
Container(
width: 44,
height: 44,
decoration: BoxDecoration(
color: iconColor.withOpacity(.10),
borderRadius: BorderRadius.circular(12),
),
child: Icon(icon, color: iconColor),
),
const SizedBox(width: 12),
Expanded(
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
mainAxisAlignment: MainAxisAlignment.center,
children: [
Text(
title,
style: const TextStyle(
fontSize: 12,
color: _textSecondary,
),
),
const SizedBox(height: 7),
Text(
value,
maxLines: 2,
overflow: TextOverflow.ellipsis,
style: const TextStyle(
fontSize: 17,
fontWeight: FontWeight.w800,
),
),
],
),
),
],
),
),
);
}
}

// ============================================================
// CHART CARD
// ============================================================

class _ChartCard extends StatelessWidget {
final String title;
final String subtitle;
final double height;
final Widget child;

const _ChartCard({
required this.title,
required this.subtitle,
required this.height,
required this.child,
});

@override
Widget build(BuildContext context) {
return Container(
height: height,
padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
decoration: _cardDecoration(),
child: Column(
crossAxisAlignment: CrossAxisAlignment.stretch,
children: [
Text(
title,
style: const TextStyle(
fontSize: 15,
fontWeight: FontWeight.w800,
),
),
const SizedBox(height: 4),
Text(
subtitle,
style: const TextStyle(
fontSize: 11,
color: _textSecondary,
),
),
const SizedBox(height: 12),
Expanded(child: child),
],
),
);
}
}

// ============================================================
// LINE CHARTS
// ============================================================

class _OvertimeColumnChart extends StatelessWidget {
  final List<PayrollDashboardMonthlyData> monthly;

  const _OvertimeColumnChart({required this.monthly});

  @override
  Widget build(BuildContext context) => FinancePeriodChart(
    labels: monthly.map((item) => fiscalChartLabel(item.period.periodYear, item.period.periodMonth)).toList(),
    series: [FinanceSeries('مبلغ اضافه‌کاری', Brand.chart[3],
      monthly.map((item) => item.overtimeAmount).toList())],
  );
}

class _PayrollTrend extends StatelessWidget {
  const _PayrollTrend({
    required this.monthly,
    required this.title,
    required this.value,
    required this.color,
    this.unit = 'ریال',
  });

  final List<PayrollDashboardMonthlyData> monthly;
  final String title;
  final num Function(PayrollDashboardMonthlyData) value;
  final Color color;
  final String unit;

  @override
  Widget build(BuildContext context) => FinancePeriodChart(
    labels: monthly.map((item) => fiscalChartLabel(item.period.periodYear, item.period.periodMonth)).toList(),
    series: [FinanceSeries(title, color, monthly.map(value).toList(), line: true)],
    unit: unit,
  );
}

class _CostCenterBarChart extends StatelessWidget {
  const _CostCenterBarChart({required this.monthly});

  final List<PayrollDashboardMonthlyData> monthly;

  @override
  Widget build(BuildContext context) {
    final totals = <String, double>{};
    for (final item in monthly) {
      for (final center in item.costCenterCosts.entries) {
        totals.update(center.key, (total) => total + center.value, ifAbsent: () => center.value);
      }
    }
    final ranked = totals.keys.toList()
      ..sort((a, b) => totals[b]!.compareTo(totals[a]!));
    final centers = ranked.take(6).toList();

    if (centers.isEmpty) {
      return const Center(
        child: Text(
          'اطلاعات مرکز هزینه برای دوره‌های تأییدشده وجود ندارد.',
          textAlign: TextAlign.center,
        ),
      );
    }

    return FinancePeriodChart(
      labels: monthly.map((item) => fiscalChartLabel(item.period.periodYear, item.period.periodMonth)).toList(),
      series: [
        for (final (index, center) in centers.indexed)
          FinanceSeries(
            center,
            Brand.chart[index % Brand.chart.length],
            monthly.map((item) => item.costCenterCosts[center] ?? 0).toList(),
          ),
      ],
    );
  }
}

// ============================================================
// EMPTY / ERROR STATES
// ============================================================

class _EmptyState extends StatelessWidget {
final int year;

const _EmptyState({required this.year});

@override
Widget build(BuildContext context) {
return Container(
padding: const EdgeInsets.symmetric(vertical: 65, horizontal: 24),
decoration: _cardDecoration(),
child: Column(
children: [
const Icon(
Icons.analytics_outlined,
size: 55,
color: Color(0xff94a3b8),
),
const SizedBox(height: 16),
const Text(
'هنوز اطلاعات حقوق و دستمزد تأیید نهایی نشده است.',
textAlign: TextAlign.center,
style: TextStyle(
fontWeight: FontWeight.w800,
fontSize: 16,
),
),
const SizedBox(height: 8),
Text(
'دوره‌های تأیید نهایی‌شده در داشبورد مدیریتی نمایش داده می‌شوند.',
textAlign: TextAlign.center,
style: const TextStyle(color: _textSecondary),
),
const SizedBox(height: 8),
Text(
'سال جاری: ${_number(year)}',
style: const TextStyle(
color: _textSecondary,
fontSize: 12,
),
),
],
),
);
}
}

class _ErrorState extends StatelessWidget {
final Object error;

const _ErrorState({required this.error});

@override
Widget build(BuildContext context) {
return Container(
constraints: const BoxConstraints(maxWidth: 600),
padding: const EdgeInsets.all(28),
decoration: BoxDecoration(
color: Colors.white,
borderRadius: BorderRadius.circular(18),
border: Border.all(color: const Color(0xfffecaca)),
),
child: Column(
mainAxisSize: MainAxisSize.min,
children: [
const Icon(
Icons.error_outline,
color: Color(0xffdc2626),
size: 52,
),
const SizedBox(height: 15),
const Text(
'خطا در دریافت اطلاعات حقوق و دستمزد',
textAlign: TextAlign.center,
style: TextStyle(
fontWeight: FontWeight.w800,
fontSize: 16,
),
),
const SizedBox(height: 10),
Text(
error.toString(),
textAlign: TextAlign.center,
style: const TextStyle(
color: _textSecondary,
fontSize: 13,
),
),
],
),
);
}
}

BoxDecoration _cardDecoration() {
return BoxDecoration(
color: Colors.white,
borderRadius: BorderRadius.circular(16),
border: Border.all(color: _borderColor),
boxShadow: [
BoxShadow(
color: Colors.black.withOpacity(.025),
blurRadius: 12,
offset: const Offset(0, 4),
),
],
);
}

// ============================================================
// NUMBER FORMATTERS
// ============================================================

String _money(double value) => '${formatAccountingAmount(value)} ریال';

String _number(int value) => _formatNumber(value);

String _formatNumber(int value) {
final formatted = value.toString().replaceAllMapped(
RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
(match) => '${match.group(1)},',
);

return formatted
    .replaceAll('0', '۰')
    .replaceAll('1', '۱')
    .replaceAll('2', '۲')
    .replaceAll('3', '۳')
    .replaceAll('4', '۴')
    .replaceAll('5', '۵')
    .replaceAll('6', '۶')
    .replaceAll('7', '۷')
    .replaceAll('8', '۸')
    .replaceAll('9', '۹');
}
