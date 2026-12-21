import 'package:tarazyar/shared/domain/accounting_amount.dart';

List<double?> fiscalQuarterAmounts(
  Iterable<({int month, double amount})> rows,
) {
  final totals = List<int?>.filled(4, null);
  for (final row in rows) {
    if (row.month < 1 || row.month > 12) continue;
    final quarter = (row.month - 1) ~/ 3;
    totals[quarter] = (totals[quarter] ?? 0) + accountingCents(row.amount);
  }
  return totals.map((amount) => amount == null ? null : amount / 100).toList();
}
