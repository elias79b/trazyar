import 'dart:math' as math;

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
    this.secondaryUnit,
    this.stackGroup,
  });
  final String title;
  final Color color;
  final List<num?> values;
  final bool line;
  final bool percent;
  final String? secondaryUnit;
  final String? stackGroup;

  String? get axis => percent ? 'percent' : secondaryUnit;
}

typedef _Point = ({String key, num? value});

class FinancePeriodChart extends StatelessWidget {
  const FinancePeriodChart({
    super.key,
    required this.labels,
    required this.series,
    this.unit = 'ریال',
    this.xTitle = 'دورهٔ مالی',
    this.transposed = false,
  });
  final List<String> labels;
  final List<FinanceSeries> series;
  final String unit;
  final String xTitle;
  final bool transposed;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty ||
        !series.any(
          (item) => item.values.any((value) => value?.isFinite == true),
        )) {
      return const Center(child: Text('داده‌ای برای این دوره ثبت نشده است.'));
    }
    final theme = Theme.of(context);
    final otherAxes = {
      for (final item in series)
        if (item.axis != null)
          item.axis!: item.percent ? '٪' : item.secondaryUnit!,
    };
    final chart = SfCartesianChart(
      isTransposed: transposed,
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
        if (value?.isFinite != true) return;
        details.header = labels[pointIndex];
        details.text =
            item.percent
                ? '${item.title}\n${formatAccountingAmount(value!)}٪'
                : '${item.title}\n${formatAccountingAmount(value!)} ${item.secondaryUnit ?? unit}';
      },
      legend: Legend(
        isVisible: true,
        position: LegendPosition.bottom,
        overflowMode: LegendItemOverflowMode.wrap,
        textStyle: theme.textTheme.labelSmall,
      ),
      primaryXAxis: CategoryAxis(
        title: AxisTitle(text: xTitle, textStyle: theme.textTheme.labelSmall),
        labelStyle: theme.textTheme.labelSmall,
        labelIntersectAction: AxisLabelIntersectAction.wrap,
        maximumLabelWidth: transposed ? 104 : 76,
        axisLabelFormatter: (details) {
          final index = int.tryParse(details.text);
          return ChartAxisLabel(
            index != null && index >= 0 && index < labels.length
                ? labels[index]
                : details.text,
            theme.textTheme.labelSmall,
          );
        },
        majorGridLines: const MajorGridLines(width: 0),
      ),
      primaryYAxis: _axis(theme, unit),
      axes: [
        for (final entry in otherAxes.entries)
          _axis(theme, entry.value, name: entry.key),
      ],
      series: [for (final item in series) _series(item)],
    );
    return SizedBox(
      height: 280,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // عرض هر گروه ستون ثابت نگه داشته می‌شود تا روی گوشی خوانا بماند.
          final columns =
              series
                  .where((item) => !item.line && item.stackGroup == null)
                  .length +
              series.map((item) => item.stackGroup).nonNulls.toSet().length;
          final minWidth =
              transposed
                  ? 330.0
                  : 90.0 + labels.length * math.max(43.0, columns * 22.0);
          if (constraints.maxWidth >= minWidth) return chart;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: minWidth,
              height: constraints.maxHeight,
              child: chart,
            ),
          );
        },
      ),
    );
  }

  NumericAxis _axis(ThemeData theme, String label, {String? name}) {
    final selected = series.where((item) => item.axis == name).toList();
    final amounts = <num>[];
    final stacks = <(String, int, bool), num>{};
    for (final item in selected) {
      for (final (index, value) in item.values.take(labels.length).indexed) {
        if (value == null || !value.isFinite) continue;
        if (item.stackGroup == null) {
          amounts.add(value);
        } else {
          final key = (item.stackGroup!, index, value < 0);
          stacks.update(key, (total) => total + value, ifAbsent: () => value);
        }
      }
    }
    final range = FinanceChartRange.of([
      ...amounts,
      ...stacks.values,
    ], minimumInterval: label == 'نفر' ? 1 : 0);
    final peak = math.max(range.minimum.abs(), range.maximum.abs());
    final scale =
        label != 'ریال'
            ? 1
            : peak >= 1e9
            ? 1000000000
            : peak >= 1e6
            ? 1000000
            : peak >= 1e3
            ? 1000
            : 1;
    final title = switch (scale) {
      1000000000 => 'میلیارد ریال',
      1000000 => 'میلیون ریال',
      1000 => 'هزار ریال',
      _ => label == '٪' ? 'درصد' : label,
    };
    final digits = (1 - math.log(range.interval / scale) / math.ln10)
        .ceil()
        .clamp(0, 6);
    return NumericAxis(
      name: name,
      minimum: range.minimum,
      maximum: range.maximum,
      interval: range.interval,
      opposedPosition: name != null,
      title: AxisTitle(text: title, textStyle: theme.textTheme.labelSmall),
      labelStyle: theme.textTheme.labelSmall,
      axisLabelFormatter: (details) {
        final fixed = (details.value / scale).toStringAsFixed(digits);
        final text =
            digits == 0 ? fixed : fixed.replaceFirst(RegExp(r'\.?0+$'), '');
        return ChartAxisLabel(
          groupAccountingDigits(text == '-0' ? '0' : text),
          theme.textTheme.labelSmall,
        );
      },
      majorGridLines: MajorGridLines(
        color: Brand.line,
        width: name == null ? 1 : 0,
      ),
    );
  }

  CartesianSeries<_Point, String> _series(FinanceSeries item) {
    final points = [
      for (var index = 0; index < labels.length; index++)
        (
          key: index.toString(),
          value:
              index < item.values.length && item.values[index]?.isFinite == true
                  ? item.values[index]
                  : null,
        ),
    ];
    if (item.line) {
      return LineSeries<_Point, String>(
        name: item.title,
        dataSource: points,
        color: item.color,
        width: 2.5,
        yAxisName: item.axis,
        xValueMapper: (point, _) => point.key,
        yValueMapper: (point, _) => point.value,
        markerSettings: const MarkerSettings(
          isVisible: true,
          width: 5,
          height: 5,
        ),
      );
    }
    if (item.stackGroup != null) {
      return StackedColumnSeries<_Point, String>(
        name: item.title,
        groupName: item.stackGroup!,
        dataSource: points,
        color: item.color,
        xValueMapper: (point, _) => point.key,
        yValueMapper: (point, _) => point.value,
        yAxisName: item.axis,
        width: .78,
      );
    }
    return ColumnSeries<_Point, String>(
      name: item.title,
      dataSource: points,
      color: item.color,
      xValueMapper: (point, _) => point.key,
      yValueMapper: (point, _) => point.value,
      yAxisName: item.axis,
      spacing: .12,
      width: .78,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
    );
  }
}

class FinanceChartRange {
  const FinanceChartRange(this.minimum, this.maximum, this.interval);

  final double minimum;
  final double maximum;
  final double interval;

  factory FinanceChartRange.of(
    Iterable<num> values, {
    double minimumInterval = 0,
  }) {
    var low = 0.0;
    var high = 0.0;
    for (final value in values.where((value) => value.isFinite)) {
      low = math.min(low, value.toDouble());
      high = math.max(high, value.toDouble());
    }
    if (low == high)
      return FinanceChartRange(0, 1, math.max(.2, minimumInterval));
    final raw = math.max((high - low) / 5, minimumInterval);
    final power = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final niceStep =
        [1, 2, 2.5, 5, 10].firstWhere((value) => value * power >= raw) * power;
    final step = minimumInterval >= 1 ? niceStep.ceilToDouble() : niceStep;
    return FinanceChartRange(
      (low / step).floor() * step,
      (high / step).ceil() * step,
      step,
    );
  }
}
