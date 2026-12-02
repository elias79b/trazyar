import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../application/income_subcategories_provider.dart';

class IncomeSubcategoriesDialog extends ConsumerStatefulWidget {
  const IncomeSubcategoriesDialog({
    super.key,
    required this.companyId,
    required this.parentId,
    required this.parentName,
  });

  final String companyId;
  final String parentId;
  final String parentName;

  @override
  ConsumerState<IncomeSubcategoriesDialog> createState() =>
      _IncomeSubcategoriesDialogState();
}

class _IncomeSubcategoriesDialogState
    extends ConsumerState<IncomeSubcategoriesDialog> {
  final _name = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save([IncomeSubcategory? item]) async {
    final name = _name.text.trim();
    if (_saving || (item == null && name.isEmpty)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final table = Supabase.instance.client.from('income_subcategories');
    try {
      if (item == null) {
        await table.insert({
          'company_id': widget.companyId,
          'parent_category_id': widget.parentId,
          'name': name,
        });
      } else {
        await table
            .update({'is_active': !item.isActive})
            .eq('company_id', widget.companyId)
            .eq('parent_category_id', widget.parentId)
            .eq('id', item.id);
      }
      if (!mounted) return;
      if (item == null) _name.clear();
      ref.invalidate(incomeSubcategoriesProvider(widget.companyId));
    } on PostgrestException catch (error) {
      if (!mounted) return;
      _error =
          error.code == '23505'
              ? 'این نام برای همین سرفصل تعریف شده است.'
              : error.message;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = incomeSubcategoriesProvider(widget.companyId);
    final state = ref.watch(provider);
    return AlertDialog(
      title: Text('زیرسرفصل‌های ${widget.parentName}'),
      scrollable: true,
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              maxLength: 100,
              enabled: !_saving,
              onSubmitted: (_) => _save(),
              decoration: InputDecoration(
                labelText: 'نام زیرسرفصل',
                hintText: 'مثلاً طراحی یا نظارت',
                errorText: _error,
              ),
            ),
            const SizedBox(height: 8),
            state.when(
              loading: () => const LinearProgressIndicator(),
              error:
                  (_, _) => TextButton(
                    onPressed: () => ref.invalidate(provider),
                    child: const Text('دریافت دوبارهٔ زیرسرفصل‌ها'),
                  ),
              data:
                  (items) => Column(
                    children: [
                      for (final item in items.where(
                        (i) => i.parentId == widget.parentId,
                      ))
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(item.name),
                          subtitle: Text(item.isActive ? 'فعال' : 'غیرفعال'),
                          value: item.isActive,
                          onChanged: _saving ? null : (_) => _save(item),
                        ),
                    ],
                  ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('بستن'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : () => _save(),
          icon: const Icon(Icons.add),
          label: const Text('افزودن زیرسرفصل'),
        ),
      ],
    );
  }
}
