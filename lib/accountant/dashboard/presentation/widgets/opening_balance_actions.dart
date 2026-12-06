import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';
import 'package:tarazyar/shared/presentation/widgets/rial_input.dart';

import 'prior_year_balance_button.dart';

class OpeningBalanceActions extends StatelessWidget {
  const OpeningBalanceActions({
    super.key,
    required this.type,
    required this.companyId,
    required this.periodId,
    required this.hasTransferred,
    required this.hasManual,
    required this.onSaved,
  });

  final PriorYearBalanceType type;
  final String companyId;
  final String periodId;
  final bool hasTransferred;
  final bool hasManual;
  final VoidCallback onSaved;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ماندهٔ اول دوره',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Text(
            hasManual
                ? 'مانده بر اساس اسناد افتتاحیهٔ دستی ثبت می‌شود.'
                : hasTransferred
                ? 'مانده از اسفند سال قبل منتقل شده است.'
                : 'اگر نخستین سال ثبت اطلاعات است، ماندهٔ افتتاحیه را دستی وارد کنید.',
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!hasManual)
                PriorYearBalanceButton(
                  type: type,
                  periodId: periodId,
                  onTransferred: onSaved,
                ),
              if (!hasTransferred)
                OutlinedButton.icon(
                  onPressed: () async {
                    final saved = await showDialog<bool>(
                      context: context,
                      builder:
                          (_) => _OpeningBalanceDialog(
                            type: type,
                            companyId: companyId,
                            periodId: periodId,
                          ),
                    );
                    if (context.mounted && saved == true) onSaved();
                  },
                  icon: const Icon(Icons.edit_note_outlined),
                  label: const Text('ثبت دستی مانده'),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _OpeningBalanceDialog extends StatefulWidget {
  const _OpeningBalanceDialog({
    required this.type,
    required this.companyId,
    required this.periodId,
  });

  final PriorYearBalanceType type;
  final String companyId;
  final String periodId;

  @override
  State<_OpeningBalanceDialog> createState() => _OpeningBalanceDialogState();
}

class _OpeningBalanceDialogState extends State<_OpeningBalanceDialog> {
  final _form = GlobalKey<FormState>();
  String _title = '';
  String _creditor = '';
  String _amount = '';
  String _note = '';
  String? _error;
  bool _saving = false;

  bool get _payable => widget.type == PriorYearBalanceType.payable;

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final client = Supabase.instance.client;
    final actor = client.auth.currentUser?.id;
    if (actor == null) {
      setState(() => _error = 'ابتدا وارد حساب کاربری شوید.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await client.from(_payable ? 'payables' : 'income_receivables').insert({
        'company_id': widget.companyId,
        'fiscal_period_id': widget.periodId,
        'created_by': actor,
        'title': _title,
        'amount': parseAccountingAmount(_amount),
        'description': _note.isEmpty ? null : _note,
        'is_manual_opening_balance': true,
        if (_payable) 'creditor_name': _creditor,
        if (_payable) 'status': 'pending',
        if (!_payable) 'status': 'open',
        if (!_payable) 'received_documents_amount': 0,
      });
      if (mounted) Navigator.pop(context, true);
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Exception {
      if (mounted) setState(() => _error = 'ذخیرهٔ مانده انجام نشد.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('ثبت دستی ماندهٔ اول دوره'),
    scrollable: true,
    content: SizedBox(
      width: 420,
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_payable) ...[
              TextFormField(
                enabled: !_saving,
                decoration: const InputDecoration(labelText: 'نام طلبکار'),
                onChanged: (value) => _creditor = value.trim(),
                validator:
                    (_) =>
                        _creditor.isEmpty ? 'نام طلبکار را وارد کنید.' : null,
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              enabled: !_saving,
              decoration: InputDecoration(
                labelText: _payable ? 'عنوان بدهی' : 'عنوان مطالبه',
              ),
              onChanged: (value) => _title = value.trim(),
              validator: (_) => _title.isEmpty ? 'عنوان را وارد کنید.' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              enabled: !_saving,
              textDirection: TextDirection.ltr,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: const [RialInputFormatter()],
              decoration: const InputDecoration(
                labelText: 'ماندهٔ تسویه‌نشده',
                suffixText: 'ریال',
              ),
              onChanged: (value) => _amount = value,
              validator: (_) {
                final amount = parseAccountingAmount(_amount);
                return amount == null || amount <= 0
                    ? 'مبلغی بیشتر از صفر وارد کنید.'
                    : null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              enabled: !_saving,
              decoration: const InputDecoration(
                labelText: 'توضیحات یا شمارهٔ سند',
              ),
              onChanged: (value) => _note = value.trim(),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('انصراف'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: Text(_saving ? 'در حال ذخیره' : 'ذخیرهٔ مانده'),
      ),
    ],
  );
}
