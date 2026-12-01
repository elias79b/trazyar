import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../../application/workspace_providers.dart';
import '../widgets/workspace_navigation.dart';
import '../widgets/workspace_shell.dart';

final _reviewQueue = FutureProvider.autoDispose<Map<String, dynamic>?>((ref) {
  ref.watch(workspaceAuthProvider);
  return ref
      .watch(workspaceClientProvider)
      .rpc<Map<String, dynamic>?>('get_my_institution_queue');
});

typedef _ReviewKey = ({String module, String id});

final _periodDetail = FutureProvider.autoDispose
    .family<Map<String, dynamic>?, _ReviewKey>(
      (ref, key) async => ref
          .watch(workspaceClientProvider)
          .rpc<Map<String, dynamic>?>(
            'get_my_institution_period',
            params: {'p_module': key.module, 'p_period_id': key.id},
          ),
    );

const _moduleLabels = {
  'banking': 'نقد و بانک',
  'income': 'درآمد',
  'expense': 'هزینه',
  'receivables': 'مطالبات',
  'payables': 'بدهی‌ها',
  'payroll': 'حقوق و دستمزد',
};

class WorkspaceReviewerPage extends ConsumerStatefulWidget {
  const WorkspaceReviewerPage({super.key});

  @override
  ConsumerState<WorkspaceReviewerPage> createState() =>
      _WorkspaceReviewerPageState();
}

class _WorkspaceReviewerPageState extends ConsumerState<WorkspaceReviewerPage> {
  String? _selectedModule;

  Future<void> _openPeriod(_ReviewKey key, String title, bool reviewed) async {
    final changed = await showDialog<bool>(
      context: context,
      builder:
          (context) =>
              _ReviewDialog(period: key, title: title, reviewed: reviewed),
    );
    if (changed == true && mounted) {
      ref.invalidate(_reviewQueue);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('نتیجهٔ بررسی ثبت شد.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final queue = ref.watch(_reviewQueue);
    return WorkspaceShell(
      navigation: WorkspaceNavigation.reviewer,
      location: '/reviewer',
      title: 'بررسی دوره‌های شرکت',
      body: queue.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error:
            (_, _) => Center(
              child: FilledButton.tonalIcon(
                onPressed: () => ref.invalidate(_reviewQueue),
                icon: const Icon(Icons.refresh),
                label: const Text('بارگذاری دوباره صف بررسی'),
              ),
            ),
        data:
            (data) =>
                data == null
                    ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'شرکت فعالی برای حساب کارشناس تخصیص داده نشده است.',
                        ),
                      ),
                    )
                    : _buildQueue(context, data),
      ),
    );
  }

  Widget _buildQueue(BuildContext context, Map<String, dynamic> data) {
    final entries = (data['periods'] as List).cast<Map<String, dynamic>>();
    final filtered = entries.where(
      (entry) => _selectedModule == null || entry['module'] == _selectedModule,
    );
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(_reviewQueue);
        await ref.read(_reviewQueue.future);
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Text(
            data['company_name'] as String,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          const Text('دوره‌هایی که مدیر شرکت برای بررسی فرستاده است'),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              ChoiceChip(
                label: const Text('همه'),
                selected: _selectedModule == null,
                onSelected: (_) => setState(() => _selectedModule = null),
              ),
              for (final module in _moduleLabels.entries)
                ChoiceChip(
                  label: Text(module.value),
                  selected: _selectedModule == module.key,
                  onSelected:
                      (_) => setState(() => _selectedModule = module.key),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text('دوره‌ای در این صف وجود ندارد.'),
            )
          else
            for (final entry in filtered) _buildPeriod(entry),
        ],
      ),
    );
  }

  Widget _buildPeriod(Map<String, dynamic> entry) {
    final module = entry['module'] as String;
    final period = Jalali(entry['year'] as int, entry['month'] as int, 1);
    final year = NumberFormat('0', 'fa').format(period.year);
    final title = '${_moduleLabels[module]} · ${period.formatter.mN} $year';
    final reviewed = entry['reviewed'] == true;
    return Card(
      child: ListTile(
        leading: Icon(
          reviewed ? Icons.check_circle_outline : Icons.fact_check_outlined,
        ),
        title: Text(title),
        subtitle: Text(
          reviewed ? 'ارسال‌شده برای تأیید نهایی' : 'در انتظار بررسی اولیه',
        ),
        trailing: const Icon(Icons.chevron_left),
        onTap:
            () => _openPeriod(
              (id: entry['id'] as String, module: module),
              title,
              reviewed,
            ),
      ),
    );
  }
}

class _ReviewDialog extends ConsumerStatefulWidget {
  const _ReviewDialog({
    required this.period,
    required this.title,
    required this.reviewed,
  });
  final _ReviewKey period;
  final String title;
  final bool reviewed;

  @override
  ConsumerState<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends ConsumerState<_ReviewDialog> {
  final _note = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit(bool approved) async {
    final note = _note.text.trim();
    if (!approved && note.isEmpty) {
      setState(() => _error = 'دلیل درخواست اصلاح را بنویسید.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref
          .read(workspaceClientProvider)
          .rpc<void>(
            'submit_my_institution_review',
            params: {
              'p_module': widget.period.module,
              'p_period_id': widget.period.id,
              'p_decision': approved ? 'approve' : 'return',
              'p_note': note,
            },
          );
      if (mounted) Navigator.pop(context, true);
    } on Exception {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = 'ثبت نتیجه انجام نشد. وضعیت دوره را تازه‌سازی کنید.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(_periodDetail(widget.period));
    final report = state.valueOrNull;
    final canReview = !widget.reviewed && report != null;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 540,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (state.isLoading)
                const LinearProgressIndicator()
              else if (state.hasError)
                TextButton(
                  onPressed: () => ref.invalidate(_periodDetail(widget.period)),
                  child: const Text('بارگیری دوباره جزئیات'),
                )
              else if (report == null)
                const Text('این دوره اکنون در صف بررسی نیست.')
              else ...[
                Text(
                  'تعداد ردیف‌ها ${report['count']} · جمع ${_money(report['total'] as num)}',
                ),
                const SizedBox(height: 8),
                for (final row in report['rows'] as List)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Text(
                      '${row['label']} — ${_money(row['amount'] as num? ?? 0)}',
                    ),
                  ),
                if ((report['count'] as int) > 200)
                  const Text(
                    '۲۰۰ ردیف اول نمایش داده شده است. جمع شامل همهٔ ردیف‌هاست.',
                  ),
              ],
              if (canReview) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _note,
                  enabled: !_sending,
                  maxLines: 3,
                  maxLength: 500,
                  decoration: InputDecoration(
                    labelText: 'یادداشت بررسی',
                    errorText: _error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.pop(context),
          child: const Text('بستن'),
        ),
        if (canReview) ...[
          OutlinedButton(
            onPressed: _sending ? null : () => _submit(false),
            child: const Text('درخواست اصلاح'),
          ),
          FilledButton(
            onPressed: _sending ? null : () => _submit(true),
            child: const Text('تأیید اولیه'),
          ),
        ],
      ],
    );
  }

  String _money(num value) =>
      '${NumberFormat.decimalPattern('fa').format(value)} ریال';
}
