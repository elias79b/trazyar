import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:tarazyar/core/constants/brand.dart';
import 'package:tarazyar/shared/application/workspace_providers.dart';
import 'workspace_account_page.dart';

class WorkspaceNotificationsPage extends ConsumerWidget {
  const WorkspaceNotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(workspaceNotificationsProvider);
    final readAt = ref.watch(workspacePreferencesProvider).valueOrNull?.readAt;
    final role = ref.watch(workspaceAccountProvider).valueOrNull?.role;
    return WorkspaceAccountPage(
      location: '/notifications',
      title: 'مرکز اعلان‌ها',
      child: feed.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error:
            (_, _) => Center(
              child: FilledButton.icon(
                onPressed: () => ref.invalidate(workspaceNotificationsProvider),
                icon: const Icon(Icons.refresh),
                label: const Text('دریافت دوبارهٔ اعلان‌ها'),
              ),
            ),
        data:
            (events) => RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(workspacePreferencesProvider);
                ref.invalidate(workspaceNotificationsProvider);
                await ref.read(workspaceNotificationsProvider.future);
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 880),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            runSpacing: 8,
                            children: [
                              Text(
                                'گردش‌کارهای مالی',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              TextButton.icon(
                                onPressed:
                                    events.any(
                                          (event) => event.isUnread(readAt),
                                        )
                                        ? () => _markRead(
                                          context,
                                          ref,
                                          events.first.createdAt,
                                        )
                                        : null,
                                icon: const Icon(Icons.done_all),
                                label: const Text('خواندن همه'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (events.isEmpty)
                            const Card(
                              child: Padding(
                                padding: EdgeInsets.all(28),
                                child: Text('اعلانی برای نمایش وجود ندارد.'),
                              ),
                            ),
                          for (final event in events)
                            Padding(
                              key: ValueKey('${event.module}-${event.id}'),
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Card(
                                color:
                                    event.isUnread(readAt)
                                        ? Brand.selected
                                        : null,
                                child: ListTile(
                                  leading: const Icon(
                                    Icons.fact_check_outlined,
                                  ),
                                  title: Text(
                                    '${_modules[event.module] ?? 'گردش‌کار'} · ${_statuses[event.status] ?? event.status}',
                                  ),
                                  subtitle: Text(
                                    '${event.company}  ·  ${_date(event.createdAt)}',
                                  ),
                                  trailing: const Icon(Icons.chevron_left),
                                  onTap: () {
                                    final path = _destination(role, event);
                                    if (path != null) context.go(path);
                                  },
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
      ),
    );
  }

  Future<void> _markRead(
    BuildContext context,
    WidgetRef ref,
    DateTime through,
  ) async {
    try {
      await ref
          .read(workspaceClientProvider)
          .rpc<void>(
            'mark_workspace_notifications_read',
            params: {'p_through': through.toUtc().toIso8601String()},
          );
      if (context.mounted) ref.invalidate(workspacePreferencesProvider);
    } catch (_) {
      if (context.mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('وضعیت اعلان‌ها ذخیره نشد.')),
        );
    }
  }

  static String _date(DateTime value) {
    final f = Jalali.fromDateTime(value.toLocal()).formatter;
    return '${f.yyyy}/${f.mm}/${f.dd}';
  }

  static const _modules = {
    'payroll': 'حقوق و دستمزد',
    'income': 'درآمد',
    'expense': 'هزینه',
    'banking': 'نقد و بانک',
    'receivables': 'دریافتنی‌ها',
    'payables': 'پرداختنی‌ها',
  };
  static const _statuses = {
    'draft': 'پیش‌نویس',
    'open': 'باز',
    'closed': 'بسته',
    'locked': 'قفل‌شده',
    'submitted': 'ارسال شد',
    'submitted_to_company_admin': 'ارسال به مدیر شرکت',
    'submitted_to_consultant': 'ارسال به مشاور',
    'pending_consultant': 'در انتظار بررسی مشاور',
    'institution_pending': 'در انتظار بررسی اولیه',
    'ceo_approved': 'تأیید مدیر شرکت',
    'approved': 'تأیید شد',
    'rejected': 'رد شد',
    'final_approved': 'تأیید نهایی شد',
    'returned': 'برگشت برای اصلاح',
    'pending_company_approval': 'در انتظار مدیر شرکت',
    'pending_consultant_approval': 'در انتظار مشاور',
    'company_approved': 'تأیید مدیر شرکت',
    'consultant_approved': 'تأیید مشاور',
  };

  static String? _destination(String? role, WorkspaceNotification event) {
    if (role == 'hr') return '/hr/periods';
    if (role == 'institution_reviewer') return '/reviewer';
    if (role == 'owner') return '/owner/companies';
    if (role == 'consultant')
      return '/consultant/companies/${Uri.encodeComponent(event.companyId)}';
    final home = switch (role) {
      'accountant' => '/accountant',
      'company_admin' => '/company-admin',
      _ => null,
    };
    if (home == null) return null;
    final target = switch (event.module) {
      'receivables' => 'income/receivables',
      'payables' =>
        role == 'accountant'
            ? 'expenses/payables/periods'
            : 'expenses/payables',
      'expense' =>
        role == 'accountant' ? 'expenses/periods' : 'expense/periods',
      'banking' => 'banking/fiscal-periods',
      _ => '${event.module}/periods',
    };
    return '$home/$target';
  }
}
