import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:shamsi_date/shamsi_date.dart';
import 'package:tarazyar/core/constants/brand.dart';
import 'package:tarazyar/shared/application/workspace_providers.dart';

import 'workspace_account_page.dart';

class WorkspaceNotificationsPage extends ConsumerStatefulWidget {
  const WorkspaceNotificationsPage({super.key});

  @override
  ConsumerState<WorkspaceNotificationsPage> createState() =>
      _WorkspaceNotificationsPageState();
}

class _WorkspaceNotificationsPageState
    extends ConsumerState<WorkspaceNotificationsPage> {
  bool _onlyUnread = false;
  bool _markingAll = false;
  final _markingIds = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(workspaceNotificationsProvider);
    });
  }

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(workspaceNotificationsProvider);
    final prefs =
        ref.watch(workspacePreferencesProvider).valueOrNull ??
        const WorkspacePreferences();
    final role = ref.watch(workspaceAccountProvider).valueOrNull?.role;
    return WorkspaceAccountPage(
      location: '/notifications',
      title: 'مرکز اعلان‌ها',
      child: feed.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error:
            (_, _) => Center(
              child: FilledButton.tonalIcon(
                onPressed: () => ref.invalidate(workspaceNotificationsProvider),
                icon: const Icon(Icons.refresh),
                label: const Text('دریافت دوبارهٔ اعلان‌ها'),
              ),
            ),
        data: (events) {
          final unread =
              events
                  .where((event) => event.isUnread(prefs.readAt, prefs.readIds))
                  .toList();
          final visible = _onlyUnread ? unread : events;
          final groups = <String, List<WorkspaceNotification>>{};
          for (final event in visible) {
            groups.putIfAbsent(_dayGroup(event.createdAt), () => []).add(event);
          }
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(workspaceNotificationsProvider);
              ref.invalidate(workspacePreferencesProvider);
              await ref.read(workspaceNotificationsProvider.future);
            },
            child: ListView(
              padding: const EdgeInsets.all(16),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 880),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            'فعالیت دوره‌ها',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                        ),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                ChoiceChip(
                                  label: const Text('همه'),
                                  selected: !_onlyUnread,
                                  onSelected:
                                      (_) =>
                                          setState(() => _onlyUnread = false),
                                ),
                                ChoiceChip(
                                  label: Text(
                                    'خوانده‌نشده · ${NumberFormat('0', 'fa').format(unread.length)}',
                                  ),
                                  selected: _onlyUnread,
                                  onSelected:
                                      (_) => setState(() => _onlyUnread = true),
                                ),
                              ],
                            ),
                            TextButton.icon(
                              onPressed:
                                  unread.isEmpty || _markingAll
                                      ? null
                                      : () => _markAll(events.first.createdAt),
                              icon: const Icon(Icons.done_all),
                              label: const Text(
                                'علامت‌زدن همه به‌عنوان خوانده‌شده',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (visible.isEmpty)
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(28),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.notifications_none_outlined,
                                    color: Brand.slate,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      _onlyUnread
                                          ? 'اعلان خوانده‌نشده‌ای ندارید.'
                                          : 'فعالیتی برای نمایش وجود ندارد.',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        for (final group in groups.entries) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              group.key,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                          for (final event in group.value)
                            _ActivityTile(
                              key: ValueKey('${event.module}-${event.id}'),
                              event: event,
                              unread: event.isUnread(
                                prefs.readAt,
                                prefs.readIds,
                              ),
                              onRead:
                                  _markingIds.contains(event.id)
                                      ? null
                                      : () => _markOne(event),
                              destination: _destination(role, event),
                              onOpen: (path) async {
                                if (event.isUnread(prefs.readAt, prefs.readIds))
                                  await _markOne(event);
                                if (context.mounted) context.push(path);
                              },
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _markOne(WorkspaceNotification event) async {
    if (_markingIds.contains(event.id)) return;
    setState(() => _markingIds.add(event.id));
    try {
      await ref
          .read(workspaceClientProvider)
          .rpc<void>(
            'read_workspace_activity_item',
            params: {'p_id': event.id},
          );
      if (mounted) ref.invalidate(workspacePreferencesProvider);
    } on Exception {
      if (mounted) _showReadError();
    } finally {
      if (mounted) setState(() => _markingIds.remove(event.id));
    }
  }

  Future<void> _markAll(DateTime through) async {
    setState(() => _markingAll = true);
    try {
      await ref
          .read(workspaceClientProvider)
          .rpc<void>(
            'mark_workspace_notifications_read',
            params: {'p_through': through.toUtc().toIso8601String()},
          );
      if (mounted) ref.invalidate(workspacePreferencesProvider);
    } on Exception {
      if (mounted) _showReadError();
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  void _showReadError() => ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('وضعیت خواندن ذخیره نشد. دوباره تلاش کنید.')),
  );
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({
    super.key,
    required this.event,
    required this.unread,
    required this.destination,
    required this.onRead,
    required this.onOpen,
  });
  final WorkspaceNotification event;
  final bool unread;
  final String? destination;
  final VoidCallback? onRead;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (label, icon, color) = _presentation(event.status);
    final period = _period(event);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        margin: EdgeInsets.zero,
        color: unread ? Brand.selected : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: unread ? Brand.navy.withValues(alpha: .16) : Brand.line,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 20, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: unread ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${_modules[event.module] ?? 'گردش کار'}${period == null ? '' : ' · $period'}',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${event.company} · ${_time(event.createdAt)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Brand.slate,
                      ),
                    ),
                    if (event.note case final note?) ...[
                      const SizedBox(height: 10),
                      SelectableText(
                        note,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: Brand.ink,
                        ),
                      ),
                    ],
                    if (destination case final path?)
                      TextButton.icon(
                        onPressed: () => onOpen(path),
                        icon: const Icon(Icons.arrow_back, size: 16),
                        label: Text(
                          event.status == 'institution_pending'
                              ? 'باز کردن صف بررسی'
                              : 'مشاهدهٔ دوره',
                        ),
                      ),
                  ],
                ),
              ),
              if (unread)
                IconButton(
                  tooltip: 'علامت‌زدن به‌عنوان خوانده‌شده',
                  onPressed: onRead,
                  icon: const Icon(Icons.done, color: Brand.navy),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

const _modules = {
  'payroll': 'حقوق و دستمزد',
  'income': 'درآمد',
  'expense': 'هزینه',
  'banking': 'نقد و بانک',
  'receivables': 'دریافتنی‌ها',
  'payables': 'پرداختنی‌ها',
};

(String, IconData, Color) _presentation(String kind) => switch (kind) {
  'manager_pending' => (
    'ارسال برای بررسی مدیرعامل',
    Icons.assignment_outlined,
    Brand.navy,
  ),
  'institution_pending' => (
    'در انتظار بررسی اولیهٔ کارشناس',
    Icons.fact_check_outlined,
    Brand.navy,
  ),
  'review_pending' => (
    'ارسال برای بررسی مشاور',
    Icons.assignment_outlined,
    Brand.navy,
  ),
  'initial_approved' => (
    'تأیید اولیهٔ کارشناس ثبت شد',
    Icons.playlist_add_check,
    Brand.navy,
  ),
  'manager_approved' => (
    'مدیرعامل دوره را تأیید کرد',
    Icons.check_circle_outline,
    Brand.chart[2],
  ),
  'approved' => (
    'تأیید نهایی مشاور ثبت شد',
    Icons.verified_outlined,
    Brand.chart[2],
  ),
  'returned' => (
    'دوره برای اصلاح برگشت داده شد',
    Icons.assignment_return_outlined,
    Brand.chart[3],
  ),
  'paid' => ('پرداخت ثبت شد', Icons.payments_outlined, Brand.chart[2]),
  'closed' => ('دوره بسته شد', Icons.lock_outline, Brand.slate),
  _ => ('وضعیت دوره تغییر کرد', Icons.info_outline, Brand.slate),
};

String? _period(WorkspaceNotification event) {
  final month = event.periodMonth;
  final year = event.periodYear;
  if (month == null || month < 1 || month > 12 || year == null || year < 1)
    return null;
  return '${Jalali(year, month, 1).formatter.mN} ${NumberFormat('0', 'fa').format(year)}';
}

String _dayGroup(DateTime timestamp) {
  final date = DateUtils.dateOnly(timestamp.toLocal());
  final today = DateUtils.dateOnly(DateTime.now());
  if (date == today) return 'امروز';
  if (date == DateUtils.addDaysToDate(today, -1)) return 'دیروز';
  final jalali = Jalali.fromDateTime(date);
  final digits = NumberFormat('0', 'fa');
  return '${digits.format(jalali.day)} ${jalali.formatter.mN} ${digits.format(jalali.year)}';
}

String _time(DateTime timestamp) {
  final local = timestamp.toLocal();
  final digits = NumberFormat('00', 'fa');
  return '${digits.format(local.hour)}:${digits.format(local.minute)}';
}

String? _destination(String? role, WorkspaceNotification event) {
  if (role == 'owner') return '/owner/companies';
  if (role == 'institution_reviewer') return '/reviewer';
  final id = event.periodId;
  if (id == null) return null;
  if (role == 'hr') return '/hr/records/$id';
  if (role == 'consultant') {
    final company = Uri.encodeComponent(event.companyId);
    final detail = switch (event.module) {
      'banking' => 'banking/consultant-review',
      'payroll' => 'payroll/periods',
      'income' => 'income/recognition',
      'expense' => 'expenses/recognition',
      'receivables' => 'income/receivables',
      'payables' => 'expenses/payables/periods',
      _ => null,
    };
    return detail == null ? null : '/consultant/companies/$company/$detail/$id';
  }
  if (role == 'company_admin') {
    return switch (event.module) {
      'banking' => '/company-admin/banking/fiscal-periods/$id',
      'payroll' => '/company-admin/payroll/periods/$id',
      'income' => '/company-admin/income/periods/$id',
      'expense' => '/company-admin/expense/periods/$id',
      'receivables' => '/company-admin/income/receivables?period=$id',
      'payables' => '/company-admin/expenses/payables?period=$id',
      _ => null,
    };
  }
  if (role != 'accountant') return null;
  return switch (event.module) {
    'banking' => '/accountant/banking/fiscal-periods/$id',
    'payroll' => '/accountant/payroll/records/$id',
    'income' => '/accountant/income/recognition/$id',
    'expense' => '/accountant/expenses/recognition/$id',
    'receivables' => '/accountant/income/receivables/$id',
    'payables' => '/accountant/expenses/payables/periods/$id',
    _ => null,
  };
}
