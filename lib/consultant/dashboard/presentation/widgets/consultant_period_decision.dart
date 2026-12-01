import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/shared/application/workspace_providers.dart';

String consultantPeriodStatusTitle(String? status) => switch (status) {
  'open' => 'باز برای ثبت',
  'submitted_to_company_admin' => 'در انتظار مدیرعامل',
  'submitted_to_consultant' => 'ارسال‌شده برای بررسی',
  'approved' => 'تأیید نهایی',
  'closed' => 'بسته‌شده',
  _ => 'وضعیت نامشخص',
};

class ConsultantPeriodDecision extends ConsumerStatefulWidget {
  const ConsultantPeriodDecision({
    super.key,
    required this.periodId,
    required this.rpc,
    required this.onChanged,
  });

  final String periodId;
  final String rpc;
  final VoidCallback onChanged;

  @override
  ConsumerState<ConsultantPeriodDecision> createState() =>
      _ConsultantPeriodDecisionState();
}

class _ConsultantPeriodDecisionState
    extends ConsumerState<ConsultantPeriodDecision> {
  bool _busy = false;

  Future<void> _submit(bool approved) async {
    final note = await showDialog<String>(
      context: context,
      builder: (context) => _DecisionDialog(approved: approved),
    );
    if (!mounted || note == null || _busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(workspaceClientProvider)
          .rpc(
            widget.rpc,
            params: {
              'p_period_id': widget.periodId,
              'p_action':
                  approved ? 'approve_by_consultant' : 'return_by_consultant',
              'p_note': note.isEmpty ? null : note,
            },
          );
      if (!mounted) return;
      _message(
        approved ? 'تأیید نهایی ثبت شد.' : 'دوره برای اصلاح برگشت داده شد.',
      );
      ref.invalidate(workspaceNotificationsProvider);
      widget.onChanged();
    } on PostgrestException catch (error) {
      if (mounted) _message(error.message);
    } on Exception {
      if (mounted) _message('ثبت تصمیم انجام نشد. دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.symmetric(vertical: 12),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'تصمیم مشاور برای دوره',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : () => _submit(true),
                icon: const Icon(Icons.verified_outlined),
                label: const Text('تأیید نهایی'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _submit(false),
                icon: const Icon(Icons.undo),
                label: const Text('برگشت برای اصلاح'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _DecisionDialog extends StatefulWidget {
  const _DecisionDialog({required this.approved});
  final bool approved;

  @override
  State<_DecisionDialog> createState() => _DecisionDialogState();
}

class _DecisionDialogState extends State<_DecisionDialog> {
  final _form = GlobalKey<FormState>();
  String _note = '';

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.approved ? 'تأیید نهایی دوره' : 'برگشت دوره برای اصلاح'),
    content: Form(
      key: _form,
      child: TextFormField(
        autofocus: !widget.approved,
        maxLength: 500,
        maxLines: 3,
        decoration: InputDecoration(
          labelText: widget.approved ? 'یادداشت اختیاری' : 'دلیل برگشت',
        ),
        onChanged: (value) => _note = value.trim(),
        validator:
            (_) =>
                !widget.approved && _note.isEmpty
                    ? 'دلیل برگشت را وارد کنید.'
                    : null,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('انصراف'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) Navigator.pop(context, _note);
        },
        child: const Text('ثبت تصمیم'),
      ),
    ],
  );
}
