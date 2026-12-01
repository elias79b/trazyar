import 'package:tarazyar/shared/presentation/widgets/workspace_navigation.dart';
import 'package:tarazyar/core/constants/brand.dart';
import 'package:tarazyar/shared/presentation/widgets/workspace_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../application/company_alerts_provider.dart';
import 'company_sidebar.dart';

class CompanyScaffold extends ConsumerWidget {
  const CompanyScaffold({
    super.key,
    required this.companyId,
    required this.currentRoute,
    required this.title,
    required this.body,
  });

  final String companyId;
  final String currentRoute;
  final String title;
  final Widget body;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return WorkspaceShell(
      navigation: WorkspaceNavigation.consultant,
      location: currentRoute,
      title: title,
      body: body,
      sidebar: CompanySidebar(companyId: companyId, currentRoute: currentRoute),
      actions: [_CompanyAlertBell(companyId: companyId)],
    );
  }
}

class _CompanyAlertBell extends ConsumerWidget {
  const _CompanyAlertBell({required this.companyId});

  final String companyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count =
        ref.watch(companyAlertsProvider(companyId)).valueOrNull?.length ?? 0;
    return IconButton(
      tooltip: count > 0 ? '$count هشدار شرکت' : 'هشدارهای شرکت',
      onPressed:
          () => showDialog<void>(
            context: context,
            builder:
                (dialogContext) => Dialog(
                  insetPadding: const EdgeInsets.all(16),
                  child: _AlertPopup(
                    companyId: companyId,
                    onClose: () => Navigator.pop(dialogContext),
                    onNavigate: (path) {
                      Navigator.pop(dialogContext);
                      if (context.mounted) context.go(path);
                    },
                  ),
                ),
          ),
      icon: Badge(
        isLabelVisible: count > 0,
        label: Text(count > 99 ? '۹۹+' : '$count'),
        child: const Icon(Icons.warning_amber_outlined, color: Brand.navy),
      ),
    );
  }
}

class _AlertPopup extends ConsumerWidget {
  const _AlertPopup({
    required this.companyId,
    required this.onClose,
    required this.onNavigate,
  });

  final String companyId;
  final VoidCallback onClose;
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alertsAsync = ref.watch(companyAlertsProvider(companyId));

    return Material(
      color: Colors.transparent,
      child: Container(
        width: 380,
        constraints: const BoxConstraints(maxHeight: 500),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(.10),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 15, 12, 12),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'هشدارهای شرکت',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: onClose,
                    tooltip: 'بستن',
                    icon: const Icon(Icons.close_rounded, size: 19),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: Colors.grey.shade200),
            Flexible(
              child: alertsAsync.when(
                loading: () {
                  return const SizedBox(
                    height: 180,
                    child: Center(child: CircularProgressIndicator()),
                  );
                },
                error: (error, stackTrace) {
                  return SizedBox(
                    height: 180,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          error.toString(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                  );
                },
                data: (alerts) {
                  if (alerts.isEmpty) {
                    return const SizedBox(
                      height: 180,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.verified_rounded,
                              color: Brand.navy,
                              size: 42,
                            ),
                            SizedBox(height: 10),
                            Text(
                              'هشدار فعالی وجود ندارد',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'وضعیت فعلی شرکت مناسب است.',
                              style: TextStyle(
                                color: Colors.grey,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: [
                        for (var i = 0; i < alerts.length; i++) ...[
                          _AlertItem(
                            alert: alerts[i],
                            onTap: () => onNavigate(alerts[i].route),
                          ),
                          if (i != alerts.length - 1) const SizedBox(height: 8),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
            Divider(height: 1, color: Colors.grey.shade200),
            Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed:
                      () => onNavigate(
                        '/consultant/companies/$companyId/banking',
                      ),
                  icon: const Icon(Icons.account_balance_rounded, size: 18),
                  label: const Text('مشاهده داشبورد بانک و نقد'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// ALERT ITEM
// ============================================================

class _AlertItem extends StatelessWidget {
  const _AlertItem({required this.alert, required this.onTap});

  final CompanyAlert alert;
  final VoidCallback onTap;

  Color get _color {
    switch (alert.severity) {
      case CompanyAlertSeverity.danger:
        return Colors.red.shade700;

      case CompanyAlertSeverity.warning:
        return Colors.orange.shade700;

      case CompanyAlertSeverity.info:
        return Colors.blue.shade700;
    }
  }

  IconData get _icon {
    switch (alert.type) {
      // ========================================================
      // BANKING
      // ========================================================

      case CompanyAlertType.bankDiscrepancy:
        return Icons.account_balance_rounded;

      case CompanyAlertType.cashDiscrepancy:
        return Icons.point_of_sale_rounded;

      case CompanyAlertType.pettyCashDiscrepancy:
        return Icons.payments_outlined;

      case CompanyAlertType.upcomingCheck:
        return Icons.schedule_rounded;

      case CompanyAlertType.overdueCheck:
        return Icons.warning_amber_rounded;

      case CompanyAlertType.loan:
        return Icons.request_quote_rounded;

      // ========================================================
      // PAYROLL
      // ========================================================

      case CompanyAlertType.payrollPendingCeo:
        return Icons.pending_actions_rounded;

      case CompanyAlertType.payrollCeoApproved:
        return Icons.verified_rounded;

      case CompanyAlertType.payrollPendingConsultant:
        return Icons.fact_check_rounded;

      case CompanyAlertType.payrollRejected:
        return Icons.cancel_rounded;

      case CompanyAlertType.payrollDraft:
        return Icons.edit_note_rounded;

      // ========================================================
      // INCOME
      // ========================================================

      case CompanyAlertType.incomeNoRecognition:
        return Icons.pending_actions_rounded;

      case CompanyAlertType.incomeReceivableWithoutRecognition:
        return Icons.warning_amber_rounded;

      case CompanyAlertType.incomeReceivableExceededRecognition:
        return Icons.difference_rounded;

      case CompanyAlertType.incomeUnreceivedReceivable:
        return Icons.receipt_long_rounded;

      case CompanyAlertType.incomeOpenPeriod:
        return Icons.calendar_month_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _color;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: color.withOpacity(.05),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: color.withOpacity(.12)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withOpacity(.10),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(_icon, color: color, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alert.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      alert.description,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 10,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_left_rounded,
                color: Colors.grey.shade500,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
