import 'package:flutter/material.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';

class PeriodReviewTotals extends StatelessWidget {
  const PeriodReviewTotals({
    super.key,
    required this.amounts,
    this.title = 'جمع‌بندی دوره',
  });

  final List<(String, num)> amounts;
  final String title;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    color: Theme.of(context).colorScheme.surfaceContainerLow,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          ReviewAmounts(amounts: amounts),
        ],
      ),
    ),
  );
}

class ReviewAmounts extends StatelessWidget {
  const ReviewAmounts({super.key, required this.amounts});
  final List<(String, num)> amounts;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 26,
    runSpacing: 12,
    children: [
      for (final (label, amount) in amounts)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            Text(
              '${formatAccountingAmount(amount)} ریال',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ],
        ),
    ],
  );
}
