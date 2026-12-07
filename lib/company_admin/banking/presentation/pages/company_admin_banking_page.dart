import 'package:tarazyar/shared/domain/fiscal_chart_label.dart';
import 'package:tarazyar/core/constants/brand.dart';
import 'package:tarazyar/shared/presentation/widgets/finance_period_chart.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../application/company_admin_banking_provider.dart';
import '../../../dashboard/presentation/widgets/company_admin_scaffold.dart';

class CompanyAdminBankingPage
    extends ConsumerWidget {
  const CompanyAdminBankingPage({
    super.key,
  });

  @override
  Widget build(
      BuildContext context,
      WidgetRef ref,
      ) {
    final banking =
    ref.watch(
      companyAdminBankingProvider,
    );

    return CompanyAdminScaffold(
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: banking.when(
          loading: () => const Center(
            child: CircularProgressIndicator(),
          ),
          error: (error, stack) {
            return _ErrorView(
              error: error,
              onRetry: () {
                ref.invalidate(
                  companyAdminBankingProvider,
                );
              },
            );
          },
          data: (data) {
            return _BankingDashboard(
              data: data,
            );
          },
        ),
      ),
    );
  }
}

// ============================================================
// DASHBOARD
// ============================================================

class _BankingDashboard
    extends StatelessWidget {
  final CompanyAdminBankingData data;

  const _BankingDashboard({
    required this.data,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 12 : 24),
      child: Column(
        crossAxisAlignment:
        CrossAxisAlignment.start,
        children: [
          _buildHeader(),

          const SizedBox(height: 22),

          _buildKpis(),

          const SizedBox(height: 24),

          Text(
            'نمودارها ثبت‌های موجود در دوره‌های قطعی، باز و در حال بررسی را نمایش می‌دهند.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          _buildCharts(),

          const SizedBox(height: 24),

          _buildQuickAccess(),
        ],
      ),
    );
  }

  // ============================================================
  // HEADER
  // ============================================================

  Widget _buildHeader() {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment:
            CrossAxisAlignment.start,
            children: [
              const Text(
                'نقد و بانک',
                style: TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF17221D),
                ),
              ),
              const SizedBox(height: 7),
              const Text(
                'نمای مدیریتی نقدینگی، بانک‌ها، چک‌ها و تعهدات بانکی',
                style: TextStyle(
                  fontSize: 13,
                  color: Color(0xFF718078),
                ),
              ),
            ],
          ),
        ),
        Container(
          padding:
          const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 9,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFEAF7F0),
            borderRadius:
            BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.calendar_today_outlined,
                size: 15,
                color: Color(0xFF167A4A),
              ),
              const SizedBox(width: 7),
              Text(
                fiscalChartLabel(data.currentMonth.year, data.currentMonth.month),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF167A4A),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ============================================================
  // KPI
  // ============================================================

  Widget _buildKpis() {
    final month = data.balanceMonth;
    String balance(double amount) => month == null ? '—' : _money(amount);
    final items = [
      _KpiCard(
        icon: Icons.account_balance_wallet_rounded,
        title: 'نقدینگی کل',
        value: balance(data.totalLiquidity),
        subtitle: 'بانک + صندوق + تنخواه',
      ),
      _KpiCard(
        icon: Icons.account_balance_rounded,
        title: 'موجودی بانک',
        value: balance(data.bankBalance),
        subtitle: '${data.bankAccountCount} حساب بانکی',
      ),
      _KpiCard(
        icon: Icons.account_balance_wallet_outlined,
        title: 'موجودی صندوق',
        value: balance(data.cashBalance),
        subtitle: '${data.cashBoxCount} صندوق',
      ),
      _KpiCard(
        icon: Icons.payments_outlined,
        title: 'موجودی تنخواه',
        value: balance(data.pettyCashBalance),
        subtitle: '${data.pettyCashCount} تنخواه',
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns =
            constraints.maxWidth >= 860
                ? 4
                : constraints.maxWidth >= 470
                ? 2
                : 1;
        final width = (constraints.maxWidth - 14 * (columns - 1)) / columns;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              month == null
                  ? 'دورهٔ قطعی برای محاسبهٔ موجودی ثبت نشده است.'
                  : 'موجودی پایان دورهٔ ${fiscalChartLabel(month.year, month.month)}',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                for (final card in items) SizedBox(width: width, child: card),
              ],
            ),
          ],
        );
      },
    );
  }

  // ============================================================
  // CHARTS
  // ============================================================

  Widget _buildCharts() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width =
            constraints.maxWidth >= 820
                ? (constraints.maxWidth - 16) / 2
                : constraints.maxWidth;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final chart in [
              _buildBankBalanceChart(),
              _buildTurnoverChart(),
              _buildLoanChart(),
              _buildChecksChart(),
              _buildCashBoxChart(),
            ])
              SizedBox(width: width, child: chart),
          ],
        );
      },
    );
  }

  // CHART 1
  // روند مانده بانک‌ها
  // ============================================================

  Widget _periodChart(List<FinanceSeries> series, {String xTitle = 'دورهٔ مالی'}) {
    // هر نمودار فقط ماه‌های دارای ثبت همان نمودار را روی محور نمایش می‌دهد.
    final indices = [
      for (var index = 0; index < data.months.length; index++)
        if (series.any((item) => item.values[index] != null)) index,
    ];
    return FinancePeriodChart(
      labels: [
        for (final index in indices)
          fiscalChartLabel(data.months[index].year, data.months[index].month),
      ],
      xTitle: xTitle,
      series: [
        for (final item in series)
          if (item.values.any((value) => value != null))
            FinanceSeries(
              item.title,
              item.color,
              [for (final index in indices) item.values[index]],
              line: item.line,
            ),
      ],
    );
  }

  Widget _buildBankBalanceChart() => _ChartCard(
    title: 'روند ماندهٔ صورتحساب بانک‌ها',
    child: _periodChart([
      for (final (index, bank) in data.bankBalanceSeries.indexed)
        FinanceSeries(
          bank.bankName,
          _chartColor(index),
          bank.values,
          line: true,
        ),
    ]),
  );

  Widget _buildTurnoverChart() => _ChartCard(
    title: 'روند ماندهٔ دفاتر بانک',
    child: _periodChart([
      FinanceSeries(
        'جمع بدهکار با ماندهٔ اول دوره',
        Brand.chart[1],
        data.bankDebitTotals,
      ),
      FinanceSeries('بستانکار', Brand.chart[4], data.bankCredits),
      FinanceSeries(
        'ماندهٔ دفاتر بانک',
        Brand.chart[2],
        data.bankLedgerBalances,
        line: true,
      ),
    ]),
  );

  Widget _buildLoanChart() {
    final current = data.currentLoanBalance;
    if (current != null && !data.loanBalances.any((value) => value != null)) {
      return _ChartCard(
        title: 'ماندهٔ جاری تسهیلات',
        child: FinancePeriodChart(
          labels: const ['ماندهٔ جاری'],
          xTitle: 'تسهیلات',
          series: [FinanceSeries('ماندهٔ جاری', Brand.chart[1], [current])],
        ),
      );
    }

    return _ChartCard(
      title: 'ماندهٔ تسهیلات در پایان دوره',
      child: _periodChart([
        FinanceSeries('ماندهٔ پایان دوره', Brand.chart[1], data.loanBalances, line: true),
      ]),
    );
  }

  Widget _buildChecksChart() => _ChartCard(
    title: 'مبلغ چک‌های دریافتی و پرداختی بر اساس سررسید',
    child: _periodChart(
      [
        FinanceSeries('دریافتی', Brand.chart[1], data.receivedCheckValues),
        FinanceSeries('پرداختی', Brand.chart[4], data.paidCheckValues),
      ],
      xTitle: 'ماه سررسید',
    ),
  );

  Widget _buildCashBoxChart() => _ChartCard(
    title: 'روند ماندهٔ صندوق و تنخواه',
    child: _periodChart([
      FinanceSeries('صندوق', Brand.chart[1], data.cashBoxBalances, line: true),
      FinanceSeries('تنخواه', Brand.chart[4], data.pettyCashBalances, line: true),
    ]),
  );

  Widget _buildQuickAccess() {
    return Row(
      children: [
        Expanded(
          child: _QuickAction(
            icon:
            Icons.account_balance_outlined,
            title:
            'حساب‌های بانکی',
            route:
            '/company-admin/banking/accounts',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _QuickAction(
            icon:
            Icons.account_balance_wallet_outlined,
            title:
            'صندوق‌ها',
            route:
            '/company-admin/banking/cash-boxes',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _QuickAction(
            icon:
            Icons.receipt_long_outlined,
            title:
            'چک‌ها',
            route:
            '/company-admin/banking/received-checks',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _QuickAction(
            icon:
            Icons.bar_chart_outlined,
            title:
            'دوره‌های نقد و بانک',
            route:
            '/company-admin/banking/fiscal-periods',
          ),
        ),
      ],
    );
  }


}

// ============================================================
// KPI CARD
// ============================================================

class _KpiCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final String subtitle;

  const _KpiCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.subtitle,
  });

  @override
  Widget build(
      BuildContext context,
      ) {
    return Container(
      padding:
      const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius:
        BorderRadius.circular(16),
        border: Border.all(
          color:
          const Color(0xFFE2E8E5),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 45,
            height: 45,
            decoration:
            BoxDecoration(
              color:
              const Color(0xFFEAF7F0),
              borderRadius:
              BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color:
              const Color(0xFF167A4A),
              size: 22,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment:
              CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style:
                  const TextStyle(
                    fontSize: 11,
                    color:
                    Color(0xFF718078),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  value,
                  maxLines: 1,
                  overflow:
                  TextOverflow.ellipsis,
                  style:
                  const TextStyle(
                    fontSize: 16,
                    fontWeight:
                    FontWeight.w800,
                    color:
                    Color(0xFF17221D),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style:
                  const TextStyle(
                    fontSize: 9,
                    color:
                    Color(0xFF718078),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// CHART CARD
// ============================================================

class _ChartCard
    extends StatelessWidget {
  final String title;
  final Widget child;

  const _ChartCard({
    required this.title,
    required this.child,
  });

  @override
  Widget build(
      BuildContext context,
      ) {
    return Container(
      width: double.infinity,
      padding:
      const EdgeInsets.fromLTRB(
        18,
        16,
        18,
        14,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius:
        BorderRadius.circular(15),
        border: Border.all(
          color:
          const Color(0xFFE2E8E5),
        ),
      ),
      child: Column(
        crossAxisAlignment:
        CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style:
            const TextStyle(
              fontSize: 14,
              fontWeight:
              FontWeight.w800,
              color:
              Color(0xFF17221D),
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

// ============================================================
// LEGEND
// ============================================================

class _QuickAction
    extends StatelessWidget {
  final IconData icon;
  final String title;
  final String route;

  const _QuickAction({
    required this.icon,
    required this.title,
    required this.route,
  });

  @override
  Widget build(
      BuildContext context,
      ) {
    return Material(
      color: Colors.white,
      borderRadius:
      BorderRadius.circular(13),
      child: InkWell(
        borderRadius:
        BorderRadius.circular(13),
        onTap: () {
          context.go(route);
        },
        child: Container(
          padding:
          const EdgeInsets.all(15),
          decoration:
          BoxDecoration(
            borderRadius:
            BorderRadius.circular(13),
            border: Border.all(
              color:
              const Color(0xFFE2E8E5),
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 20,
                color:
                const Color(0xFF167A4A),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  title,
                  style:
                  const TextStyle(
                    fontSize: 12,
                    fontWeight:
                    FontWeight.w700,
                    color:
                    Color(0xFF17221D),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// EMPTY CHART
// ============================================================

class _ErrorView
    extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;

  const _ErrorView({
    required this.error,
    required this.onRetry,
  });

  @override
  Widget build(
      BuildContext context,
      ) {
    return Center(
      child: Padding(
        padding:
        const EdgeInsets.all(30),
        child: Column(
          mainAxisSize:
          MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 52,
              color: Colors.redAccent,
            ),
            const SizedBox(height: 14),
            const Text(
              'خطا در دریافت اطلاعات نقد و بانک',
              style:
              TextStyle(
                fontSize: 16,
                fontWeight:
                FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              error.toString(),
              textAlign:
              TextAlign.center,
              style:
              const TextStyle(
                fontSize: 11,
                color:
                Color(0xFF718078),
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(
                Icons.refresh_rounded,
              ),
              label: const Text(
                'تلاش مجدد',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// COLORS
// ============================================================

Color _chartColor(
    int index,
    ) {
  const colors = [
    Color(0xFF3978D5),
    Color(0xFF5DAE72),
    Color(0xFFF39A27),
    Color(0xFFE04B4B),
    Color(0xFF8B5FBF),
    Color(0xFF26A6A1),
  ];

  return colors[
  index % colors.length];
}

// ============================================================
// FORMAT
// ============================================================

String _money(double value) => '${formatAccountingAmount(value)} ریال';
