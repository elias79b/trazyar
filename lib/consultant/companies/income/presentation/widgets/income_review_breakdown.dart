import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/presentation/widgets/period_review_totals.dart';

final _names = FutureProvider.autoDispose.family<Map<String, String>, String>((
  ref,
  companyId,
) async {
  final rows = await Supabase.instance.client
      .from('income_subcategories')
      .select('id, name')
      .eq('company_id', companyId);
  return {for (final row in rows) row['id'].toString(): row['name'].toString()};
});

class IncomeReviewBreakdown extends ConsumerWidget {
  const IncomeReviewBreakdown({
    super.key,
    required this.companyId,
    required this.raw,
  });

  final String companyId;
  final Object? raw;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lines = raw;
    if (lines is! List || lines.isEmpty) return const SizedBox.shrink();
    return ref
        .watch(_names(companyId))
        .when(
          loading:
              () => const Padding(
                padding: EdgeInsets.only(top: 6),
                child: LinearProgressIndicator(),
              ),
          error:
              (_, _) => TextButton(
                onPressed: () => ref.invalidate(_names(companyId)),
                child: const Text('بارگذاری مجدد نام ریز سرفصل‌ها'),
              ),
          data:
              (names) => Padding(
                padding: const EdgeInsets.only(top: 8),
                child: ReviewAmounts(
                  amounts: [
                    for (final item in lines.whereType<Map>())
                      (
                        names[item['subcategory_id']] ?? 'ریز سرفصل',
                        num.tryParse('${item['amount']}') ?? 0,
                      ),
                  ],
                ),
              ),
        );
  }
}
