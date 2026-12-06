import 'package:flutter/material.dart';

/// کارت‌های دوره با عرض قابل‌خواندن و ارتفاع متناسب با عنوان، وضعیت و دکمه‌ها.
class PeriodCardsLayout extends StatelessWidget {
  const PeriodCardsLayout({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.minimumWidth = 272,
    this.minimumHeight = 112,
    this.maximumColumns = 4,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double minimumWidth;
  final double minimumHeight;
  final int maximumColumns;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 12.0;
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final targetWidth = minimumWidth * (scale > 1 ? scale : 1);
      final columns = ((constraints.maxWidth + gap) / (targetWidth + gap))
          .floor()
          .clamp(1, maximumColumns);
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (var index = 0; index < itemCount; index++)
            SizedBox(
              width: width,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: minimumHeight),
                child: itemBuilder(context, index),
              ),
            ),
        ],
      );
    },
  );
}
