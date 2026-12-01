import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:tarazyar/core/constants/brand.dart';

class FinanceSeries {
  const FinanceSeries(
    this.title,
    this.color,
    this.values, {
    this.line = false,
    this.percent = false,
  });
  final String title;
  final Color color;
  final List<num?> values;
  final bool line;
  final bool percent;
}

typedef _Point = ({String label, num? value});

class FinancePeriodChart extends StatelessWidget {
  const FinancePeriodChart({
    super.key,
    required this.labels,
    required this.series,
  });
  final List<String> labels;
  final List<FinanceSeries> series;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty ||
        !series.any((item) => item.values.any((value) => value != null))) {
      return const Center(child: Text('داده‌ای برای این دوره ثبت نشده است.'));
    }
    final theme = Theme.of(context);
    return SizedBox(
      height: 270,
      child: SfCartesianChart(
        plotAreaBorderWidth: 0,
        tooltipBehavior: TooltipBehavior(enable: true, shared: true),
        legend: Legend(
          isVisible: true,
          position: LegendPosition.bottom,
          overflowMode: LegendItemOverflowMode.wrap,
          textStyle: theme.textTheme.labelSmall,
        ),
        primaryXAxis: CategoryAxis(
          labelStyle: theme.textTheme.labelSmall,
          labelIntersectAction: AxisLabelIntersectAction.hide,
          majorGridLines: const MajorGridLines(width: 0),
        ),
        primaryYAxis: NumericAxis(
          labelStyle: theme.textTheme.labelSmall,
          axisLabelFormatter:
              (details) => ChartAxisLabel(
                _amount(details.value),
                theme.textTheme.labelSmall,
              ),
          title: AxisTitle(text: 'ریال', textStyle: theme.textTheme.labelSmall),
          majorGridLines: const MajorGridLines(color: Brand.line, width: 1),
        ),
        axes: [
          if (series.any((item) => item.percent))
            NumericAxis(
              name: 'percent',
              opposedPosition: true,
              labelFormat: '{value}٪',
              labelStyle: theme.textTheme.labelSmall,
              majorGridLines: const MajorGridLines(width: 0),
            ),
        ],
        series: [for (final item in series) _series(item)],
      ),
    );
  }

  CartesianSeries<_Point, String> _series(FinanceSeries item) {
    final points = [
      for (final (index, label) in labels.indexed)
        (
          label: label,
          value: index < item.values.length ? item.values[index] : null,
        ),
    ];
    if (item.line) {
      return LineSeries<_Point, String>(
        name: item.title,
        dataSource: points,
        color: item.color,
        width: 2.5,
        yAxisName: item.percent ? 'percent' : null,
        xValueMapper: (point, _) => point.label,
        yValueMapper: (point, _) => point.value,
        markerSettings: const MarkerSettings(
          isVisible: true,
          width: 5,
          height: 5,
        ),
      );
    }
    return ColumnSeries<_Point, String>(
      name: item.title,
      dataSource: points,
      color: item.color,
      xValueMapper: (point, _) => point.label,
      yValueMapper: (point, _) => point.value,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
    );
  }

  static String _amount(num value) {
    if (value.abs() >= 1000000000)
      return '${(value / 1000000000).toStringAsFixed(1)} میلیارد';
    if (value.abs() >= 1000000)
      return '${(value / 1000000).toStringAsFixed(1)} میلیون';
    if (value.abs() >= 1000) return '${(value / 1000).toStringAsFixed(0)} هزار';
    return value.toStringAsFixed(0);
  }
}
