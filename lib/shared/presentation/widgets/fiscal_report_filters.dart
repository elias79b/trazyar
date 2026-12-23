import 'package:flutter/material.dart';
import 'package:tarazyar/shared/domain/fiscal_chart_label.dart';

class FiscalReportFilters extends StatelessWidget {
  const FiscalReportFilters({
    super.key,
    required this.years,
    required this.year,
    required this.months,
    required this.month,
    required this.onYearChanged,
    required this.onMonthChanged,
    this.allowAllYears = false,
  });

  final List<int> years;
  final int year;
  final List<int> months;
  final int month;
  final ValueChanged<int> onYearChanged;
  final ValueChanged<int> onMonthChanged;
  final bool allowAllYears;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth < 380 ? constraints.maxWidth : 175.0;
      Widget selector(
        String label,
        int value,
        Map<int, String> options,
        ValueChanged<int> onChanged,
      ) => SizedBox(
        width: width,
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: value,
              isExpanded: true,
              items: [
                for (final entry in options.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged:
                  options.length <= 1 ? null : (value) => onChanged(value!),
            ),
          ),
        ),
      );

      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          selector('سال مالی', year, {
            if (allowAllYears) 0: 'همه سال‌ها',
            for (final value in years) value: '$value',
          }, onYearChanged),
          selector('ماه مالی', month, {
            0: 'همه ماه‌ها',
            for (final value in months) value: fiscalMonthName(value),
          }, onMonthChanged),
        ],
      );
    },
  );
}
