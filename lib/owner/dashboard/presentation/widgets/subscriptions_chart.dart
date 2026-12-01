import 'package:tarazyar/core/constants/brand.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:syncfusion_flutter_charts/charts.dart' as charts;
import '../../application/dashboard_provider.dart';
import '../../domain/models/chart_point.dart';

class SubscriptionsChart extends ConsumerWidget {
  const SubscriptionsChart({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(subscriptionsStatusProvider);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: data.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const Center(child: Text('خطا در دریافت نمودار')),
          data: (list) {
            final visible = list.where((point) => point.y > 0).toList();
            if (visible.isEmpty)
              return const Center(
                child: Text('اشتراکی برای نمایش ثبت نشده است.'),
              );
            return charts.SfCircularChart(
              title: charts.ChartTitle(text: 'وضعیت اشتراک‌ها'),
              legend: const charts.Legend(
                isVisible: true,
                position: charts.LegendPosition.bottom,
                overflowMode: charts.LegendItemOverflowMode.wrap,
              ),
              series: [
                charts.DoughnutSeries<DashboardChartPoint, String>(
                  dataSource: visible,
                  pointColorMapper:
                      (point, _) => Brand.chart[list.indexOf(point)],
                  xValueMapper: (e, _) => e.x,
                  yValueMapper: (e, _) => e.y,
                  dataLabelSettings: const charts.DataLabelSettings(
                    isVisible: true,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
