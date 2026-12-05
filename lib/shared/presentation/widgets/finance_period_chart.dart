import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_charts/charts.dart';
import 'package:tarazyar/core/constants/brand.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';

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
    this.unit = 'ریال',
  });
  final List<String> labels;
  final List<FinanceSeries> series;
  final String unit;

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
        tooltipBehavior: TooltipBehavior(enable: true),
        onTooltipRender: (details) {
          final seriesIndex = details.seriesIndex;
          final pointIndex = details.pointIndex?.toInt();
          if (seriesIndex is! int ||
              seriesIndex < 0 ||
              seriesIndex >= series.length ||
              pointIndex == null ||
              pointIndex < 0 ||
              pointIndex >= labels.length) {
            return;
          }
          final item = series[seriesIndex];
          final value =
              pointIndex < item.values.length ? item.values[pointIndex] : null;
          if (value == null) return;
          details.header = labels[pointIndex];
          details.text =
              item.percent
                  ? '${item.title}\n${formatAccountingAmount(value)}٪'
                  : '${item.title}\n${formatAccountingAmount(value)} $unit';
        },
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
                unit == 'ریال'
                    ? _amount(details.value)
                    : formatAccountingAmount(details.value),
                theme.textTheme.labelSmall,
              ),
          title: AxisTitle(text: unit, textStyle: theme.textTheme.labelSmall),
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
      yAxisName: item.percent ? 'percent' : null,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
    );
  }

  static String _amount(num value) {
    if (value.abs() >= 1000000000) {
      return '${formatAccountingAmount(value / 1000000000)} میلیارد';
    }
    if (value.abs() >= 1000000) {
      return '${formatAccountingAmount(value / 1000000)} میلیون';
    }
    if (value.abs() >= 1000) {
      return '${formatAccountingAmount(value / 1000)} هزار';
    }
    return formatAccountingAmount(value);
  }
}
