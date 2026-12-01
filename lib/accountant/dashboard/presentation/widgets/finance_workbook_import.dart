import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:tarazyar/shared/domain/workbook_import.dart';
import 'package:tarazyar/shared/presentation/widgets/workbook_import_button.dart';

class FinanceWorkbookImport extends StatelessWidget {
  const FinanceWorkbookImport({
    super.key,
    required this.income,
    required this.periodId,
    required this.year,
    required this.month,
    required this.categories,
    required this.onSaved,
  });

  final bool income;
  final String periodId;
  final int year;
  final int month;
  final List<({WorkbookCatalogItem item, bool operational})> categories;
  final VoidCallback onSaved;

  @override
  Widget build(BuildContext context) => WorkbookImportButton(
    headers: WorkbookImport.financeHeaders(income),
    instructions:
        'فقط ردیف‌های دورهٔ انتخاب‌شده را وارد کنید. ثبت فایل مبلغ و توضیحات سرفصل‌های هم‌نام را در همین دوره به‌روزرسانی می‌کند.',
    validate:
        (table) async => WorkbookImport.finance(
          table,
          income: income,
          year: year,
          month: month,
          categories: categories,
        ),
    describe: (row) {
      final category = categories.firstWhere(
        (category) => category.item.id == row['category_id'],
      );
      final amount = NumberFormat.decimalPattern('fa').format(row['amount']);
      return '${category.item.label} — $amount ریال';
    },
    save: (rows) async {
      await Supabase.instance.client.rpc<int>(
        'import_accounting_recognitions',
        params: {
          'p_module': income ? 'income' : 'expense',
          'p_period_id': periodId,
          'p_values': rows,
        },
      );
    },
    onSaved: onSaved,
  );
}
