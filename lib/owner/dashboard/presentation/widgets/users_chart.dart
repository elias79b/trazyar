import 'package:tarazyar/core/constants/brand.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:syncfusion_flutter_charts/charts.dart' as charts;
import '../../application/dashboard_provider.dart';
import '../../domain/models/chart_point.dart';

class UsersChart extends ConsumerWidget {
  const UsersChart({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(usersGrowthProvider);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: data.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const Center(child: Text('خطا در دریافت نمودار')),
          data: (list) {
            return charts.SfCartesianChart(
              title: charts.ChartTitle(text: 'رشد کاربران در سال جاری'),
              primaryXAxis: const charts.CategoryAxis(
                labelIntersectAction: charts.AxisLabelIntersectAction.hide,
              ),
              primaryYAxis: charts.NumericAxis(
                interval:
                    (list.fold(0.0, (a, point) => a > point.y ? a : point.y) /
                            4)
                        .ceil()
                        .clamp(1, 1000000000)
                        .toDouble(),
              ),
              series: [
                charts.ColumnSeries<DashboardChartPoint, String>(
                  dataSource: list,
                  color: Brand.chart[1],
                  xValueMapper: (e, _) => e.x,
                  yValueMapper: (e, _) => e.y,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
