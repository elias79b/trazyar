import 'package:flutter/material.dart';
import 'revenue_chart.dart';
import 'subscriptions_chart.dart';
import 'users_chart.dart';

class DashboardCharts extends StatelessWidget {
  const DashboardCharts({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      final columns =
          size.maxWidth >= 1080
              ? 3
              : size.maxWidth >= 690
              ? 2
              : 1;
      final width = (size.maxWidth - 14 * (columns - 1)) / columns;
      return Wrap(
        spacing: 14,
        runSpacing: 14,
        children: [
          for (final chart in const [
            RevenueChart(),
            UsersChart(),
            SubscriptionsChart(),
          ])
            SizedBox(width: width, height: 320, child: chart),
        ],
      );
    },
  );
}
