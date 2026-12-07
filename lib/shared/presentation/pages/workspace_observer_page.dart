import 'package:tarazyar/shared/domain/fiscal_chart_label.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shamsi_date/shamsi_date.dart';

import 'package:tarazyar/core/constants/brand.dart';
import '../../application/workspace_providers.dart';
import '../widgets/finance_period_chart.dart';
import '../widgets/workspace_navigation.dart';
import '../widgets/workspace_shell.dart';

final _observerSummary = FutureProvider.autoDispose<_ObserverSummary?>((
  ref,
) async {
  ref.watch(workspaceAuthProvider);
  final data = await ref
      .watch(workspaceClientProvider)
      .rpc<Map<String, dynamic>?>('get_my_observer_summary');
  if (data == null) return null;
  final rawPeriods = data['periods'] as List;
  return _ObserverSummary(data['company_name'] as String, [
    for (final row in rawPeriods)
      _ObserverPeriod(
        row['module'] as String,
        row['year'] as int,
        row['month'] as int,
        (row['amount'] as num).toDouble(),
      ),
  ]);
});

class WorkspaceObserverPage extends ConsumerStatefulWidget {
  const WorkspaceObserverPage({super.key});

  @override
  ConsumerState<WorkspaceObserverPage> createState() =>
      _WorkspaceObserverPageState();
}

class _WorkspaceObserverPageState extends ConsumerState<WorkspaceObserverPage> {
  static const _modules = {
    'income': (label: 'درآمد شناسایی‌شده', icon: Icons.trending_up_outlined),
    'expense': (
      label: 'هزینه شناسایی‌شده',
      icon: Icons.stacked_bar_chart_outlined,
    ),
    'cash': (label: 'مانده نقد و بانک', icon: Icons.account_balance_outlined),
    'payroll': (label: 'خالص حقوق', icon: Icons.groups_outlined),
  };
  String _selectedModule = 'income';

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(_observerSummary);
    return WorkspaceShell(
      navigation: WorkspaceNavigation.observer,
      location: '/observer',
      title: 'گزارش‌های شرکت',
      body: state.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error:
            (_, _) => Center(
              child: FilledButton.tonalIcon(
                onPressed: () => ref.invalidate(_observerSummary),
                icon: const Icon(Icons.refresh),
                label: const Text('تلاش دوباره برای بارگیری گزارش‌ها'),
              ),
            ),
        data:
            (summary) =>
                summary == null
                    ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'شرکت فعالی برای حساب ناظر تخصیص داده نشده است.',
                        ),
                      ),
                    )
                    : _buildReports(context, summary),
      ),
    );
  }

  Widget _buildReports(BuildContext context, _ObserverSummary summary) {
    final byModule = {
      for (final module in _modules.keys)
        module:
            summary.periods.where((period) => period.module == module).toList(),
    };
    final selected = byModule[_selectedModule]!.reversed.toList();
    return RefreshIndicator(
      onRefresh: () async {
        await ref.refresh(_observerSummary.future);
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final padding = constraints.maxWidth < 560 ? 16.0 : 24.0;
          final columns =
              constraints.maxWidth >= 940
                  ? 4
                  : constraints.maxWidth >= 540
                  ? 2
                  : 1;
          final cardWidth =
              (constraints.maxWidth - 2 * padding - 12 * (columns - 1)) /
              columns;
          return ListView(
            padding: EdgeInsets.all(padding),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              Text(
                summary.companyName,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text('خلاصهٔ دوره‌های تأیید نهایی‌شدهٔ شرکت به ریال'),
              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final module in _modules.entries)
                    SizedBox(
                      width: cardWidth,
                      child: _periodCard(
                        context,
                        module.value.label,
                        module.value.icon,
                        byModule[module.key]!.firstOrNull,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              Text(
                'روند دوره‌ها',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final module in _modules.entries)
                    ChoiceChip(
                      label: Text(module.value.label),
                      selected: _selectedModule == module.key,
                      onSelected:
                          (_) => setState(() => _selectedModule = module.key),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (selected.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 36),
                  child: Text(
                    'برای این گزارش هنوز دورهٔ نهایی‌شده‌ای وجود ندارد.',
                  ),
                )
              else
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: FinancePeriodChart(
                      labels: [for (final period in selected) fiscalChartLabel(period.year, period.month)],
                      series: [
                        FinanceSeries(
                          _modules[_selectedModule]!.label,
                          Brand.chart[1],
                          [for (final period in selected) period.amount],
                          line: _selectedModule == 'cash',
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _periodCard(
    BuildContext context,
    String title,
    IconData icon,
    _ObserverPeriod? period,
  ) {
    final theme = Theme.of(context);
    final amount =
        period == null
            ? '—'
            : NumberFormat.decimalPattern('fa').format(period.amount);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: theme.colorScheme.primary),
            const SizedBox(height: 8),
            Text(title, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Text(amount, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              period?.label ?? 'بدون دورهٔ نهایی‌شده',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _ObserverSummary {
  const _ObserverSummary(this.companyName, this.periods);

  final String companyName;
  final List<_ObserverPeriod> periods;
}

class _ObserverPeriod {
  const _ObserverPeriod(this.module, this.year, this.month, this.amount);

  final String module;
  final int year;
  final int month;
  final double amount;

  String get label =>
      '${Jalali(year, month, 1).formatter.mN} ${NumberFormat('0', 'fa').format(year)}';
}
