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
    this.points = false,
    this.percent = false,
    this.secondaryUnit,
    this.stackGroup,
  });
  final String title;
  final Color color;
  final List<num?> values;
  final bool line;
  final bool points;
  final bool percent;
  final String? secondaryUnit;
  final String? stackGroup;

  String? get axis => percent ? 'percent' : secondaryUnit;
}

typedef _Point = ({String key, num? value});

class FinancePeriodChart extends StatefulWidget {
  const FinancePeriodChart({
    super.key,
    required this.labels,
    required this.series,
    this.unit = 'ریال',
    this.xTitle = 'دورهٔ مالی',
    this.transposed = false,
    this.transposedPageSize,
    this.categoryLabelWidth,
    this.minimumCategoryWidth = 65,
    this.showZeroLine = false,
  }) : assert(transposedPageSize == null || transposedPageSize > 0);
  final List<String> labels;
  final List<FinanceSeries> series;
  final String unit;
  final String xTitle;
  final bool transposed;
  final int? transposedPageSize;
  final double? categoryLabelWidth;
  final double minimumCategoryWidth;
  final bool showZeroLine;

  @override
  State<FinancePeriodChart> createState() => _FinancePeriodChartState();
}

class _FinancePeriodChartState extends State<FinancePeriodChart> {
  int _pageIndex = 0;

  List<String> get labels => widget.labels;
  List<FinanceSeries> get series => widget.series;
  String get unit => widget.unit;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty ||
        !series.any(
          (item) => item.values.any((value) => value?.isFinite == true),
        )) {
      return const Center(
        child: Text('دادهٔ تأییدشده‌ای برای این نمودار وجود ندارد.'),
      );
    }
    return SizedBox(
      height: 300,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns =
              series
                  .where(
                    (item) =>
                        !item.line && !item.points && item.stackGroup == null,
                  )
                  .length +
              series.map((item) => item.stackGroup).nonNulls.toSet().length;
          final axesWidth = series.any((item) => item.axis != null) ? 106 : 60;
          final cellWidth = math.max(
            widget.minimumCategoryWidth,
            columns * 22.0,
          );
          final count =
              widget.transposed
                  ? math.min(
                    labels.length,
                    widget.transposedPageSize ?? labels.length,
                  )
                  : ((constraints.maxWidth - axesWidth) / cellWidth)
                      .floor()
                      .clamp(2, labels.length < 2 ? 2 : labels.length);
          final lastPage = (labels.length - 1) ~/ count;
          final page = _pageIndex.clamp(0, lastPage);
          final end =
              widget.transposed
                  ? math.min(labels.length, (page + 1) * count)
                  : labels.length - page * count;
          final start =
              widget.transposed ? page * count : math.max(0, end - count);
          final categoryWidth =
              widget.categoryLabelWidth == null
                  ? (widget.transposed ? 92.0 : 72.0)
                  : math.min(
                    widget.categoryLabelWidth!,
                    constraints.maxWidth * .50,
                  );
          final chart = _buildChart(context, start, end, categoryWidth);
          if (lastPage == 0) return chart;

          // با عوض کردن بازه، هر دو محور مقدار همیشه روی صفحه دیده می‌شوند.
          return Column(
            children: [
              Expanded(child: chart),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip:
                        widget.transposed ? 'موارد قبلی' : 'دوره‌های قدیمی‌تر',
                    visualDensity: VisualDensity.compact,
                    onPressed:
                        (widget.transposed ? page > 0 : page < lastPage)
                            ? () => setState(
                              () =>
                                  _pageIndex =
                                      page + (widget.transposed ? -1 : 1),
                            )
                            : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                  Flexible(
                    child: Text(
                      widget.transposed
                          ? '${start + 1} تا $end از ${labels.length}'
                          : start + 1 == end
                          ? labels[start]
                          : '${labels[start]} تا ${labels[end - 1]}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                  IconButton(
                    tooltip:
                        widget.transposed ? 'موارد بعدی' : 'دوره‌های جدیدتر',
                    visualDensity: VisualDensity.compact,
                    onPressed:
                        (widget.transposed ? page < lastPage : page > 0)
                            ? () => setState(
                              () =>
                                  _pageIndex =
                                      page + (widget.transposed ? 1 : -1),
                            )
                            : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildChart(
    BuildContext context,
    int start,
    int end,
    double categoryWidth,
  ) {
    final theme = Theme.of(context);
    final otherAxes = {
      for (final item in series)
        if (item.axis != null)
          item.axis!: item.percent ? '٪' : item.secondaryUnit!,
    };
    return SfCartesianChart(
      isTransposed: widget.transposed,
      plotAreaBorderWidth: 0,
      tooltipBehavior: TooltipBehavior(enable: true),
      onTooltipRender: (details) {
        final seriesIndex = details.seriesIndex;
        final point = details.pointIndex?.toInt();
        final pointIndex = point == null ? null : start + point;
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
        isInversed: widget.transposed && widget.transposedPageSize != null,
        title: AxisTitle(
          text: widget.xTitle,
          textStyle: theme.textTheme.labelSmall,
        ),
        labelStyle: theme.textTheme.labelSmall,
        labelIntersectAction: AxisLabelIntersectAction.wrap,
        maximumLabelWidth: categoryWidth,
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
      series: [for (final item in series) _series(item, start, end)],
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
      if (label == 'درصد' && name == null) 100,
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
        final formatted = groupAccountingDigits(text == '-0' ? '0' : text);
        return ChartAxisLabel(
          label == 'درصد' || label == '٪' ? '$formatted٪' : formatted,
          theme.textTheme.labelSmall,
        );
      },
      majorGridLines: MajorGridLines(
        color: Brand.line,
        width: name == null ? 1 : 0,
      ),
      plotBands: [
        if (widget.showZeroLine && name == null)
          PlotBand(
            start: 0,
            end: 0,
            color: Colors.transparent,
            borderColor: theme.colorScheme.onSurfaceVariant,
            borderWidth: 1.5,
          ),
      ],
    );
  }

  CartesianSeries<_Point, String> _series(
    FinanceSeries item,
    int start,
    int end,
  ) {
    final points = [
      for (var index = start; index < end; index++)
        (
          key: index.toString(),
          value:
              index < item.values.length && item.values[index]?.isFinite == true
                  ? item.values[index]
                  : null,
        ),
    ];
    if (item.points) {
      return ScatterSeries<_Point, String>(
        name: item.title,
        dataSource: points,
        color: item.color,
        yAxisName: item.axis,
        xValueMapper: (point, _) => point.key,
        yValueMapper: (point, _) => point.value,
        markerSettings: const MarkerSettings(
          isVisible: true,
          width: 10,
          height: 10,
        ),
      );
    }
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
