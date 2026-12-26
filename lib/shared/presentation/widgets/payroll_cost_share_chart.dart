import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:tarazyar/core/constants/brand.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';

class PayrollCostShareChart extends StatelessWidget {
  const PayrollCostShareChart({super.key, required this.costs});

  final Map<String, double> costs;

  static const _colors = [
    ...Brand.chart,
    Color(0xFFAD4263),
    Color(0xFF078B91),
    Color(0xFF816B16),
    Color(0xFF5679C5),
    Color(0xFF739344),
    Color(0xFFC66031),
    Color(0xFF9A69B3),
    Color(0xFF937A61),
    Color(0xFF459BB4),
    Color(0xFF5C626F),
  ];

  @override
  Widget build(BuildContext context) {
    final positive =
        costs.entries.where((entry) => entry.value > 0).toList()
          ..sort((a, b) => b.value.compareTo(a.value));
    final negative = costs.entries.where((entry) => entry.value < 0);
    final total = positive.fold<double>(0, (sum, entry) => sum + entry.value);
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'سهم هر هزینه از حقوق و دستمزد',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            if (positive.isEmpty)
              const Text('هزینهٔ مثبت تأییدشده‌ای برای محاسبهٔ سهم وجود ندارد.')
            else ...[
              SizedBox(
                height: 184,
                child: PieChart(
                  PieChartData(
                    centerSpaceRadius: 42,
                    sectionsSpace: 2,
                    sections: [
                      for (final (index, entry) in positive.indexed)
                        PieChartSectionData(
                          color: _colors[index % _colors.length],
                          value: entry.value,
                          showTitle: false,
                          radius: 34,
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              for (final (index, entry) in positive.indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(
                        Icons.circle,
                        size: 10,
                        color: _colors[index % _colors.length],
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(entry.key)),
                      Flexible(
                        child: Text(
                          '${formatAccountingAmount(entry.value)} ریال · ${(entry.value / total * 100).toStringAsFixed(1)}٪',
                          textAlign: TextAlign.end,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            for (final entry in negative)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${entry.key} · ${formatAccountingAmount(entry.value)} ریال',
                ),
              ),
            if (negative.isNotEmpty)
              const Text('درصدهای نمودار بر اساس مبالغ مثبت محاسبه شده‌اند.'),
          ],
        ),
      ),
    );
  }
}
