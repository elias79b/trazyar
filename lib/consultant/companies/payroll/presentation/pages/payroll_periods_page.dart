import 'package:tarazyar/shared/application/workspace_providers.dart';
import 'package:tarazyar/shared/presentation/widgets/period_cards_layout.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:tarazyar/core/constants/brand.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/payroll_period_provider.dart';
import '../../data/payroll_period_model.dart';
import '../widgets/payroll_period_form_dialog.dart';
import 'payroll_records_page.dart';

import 'package:tarazyar/consultant/dashboard/presentation/widgets/company_scaffold.dart';

class PayrollPeriodsPage extends ConsumerWidget {
  const PayrollPeriodsPage({super.key, required this.companyId});

  final String companyId;

  String get _currentRoute =>
      '/consultant/companies/$companyId/payroll/periods';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final periodsAsync = ref.watch(payrollPeriodsProvider(companyId));

    return CompanyScaffold(
      companyId: companyId,
      currentRoute: _currentRoute,
      title: 'حقوق و دستمزد',
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: periodsAsync.when(
          loading: () {
            return const Center(child: CircularProgressIndicator());
          },
          error: (error, stackTrace) {
            return _ErrorView(
              error: _friendlyError(error),
              onRetry: () {
                ref.invalidate(payrollPeriodsProvider(companyId));
              },
            );
          },
          data: (periods) {
            return _PeriodsContent(companyId: companyId, periods: periods);
          },
        ),
      ),
    );
  }
}

// ============================================================
// PERIODS CONTENT
// ============================================================

class _PeriodsContent extends ConsumerStatefulWidget {
  const _PeriodsContent({required this.companyId, required this.periods});

  final String companyId;
  final List<PayrollPeriodModel> periods;

  @override
  ConsumerState<_PeriodsContent> createState() => _PeriodsContentState();
}

class _PeriodsContentState extends ConsumerState<_PeriodsContent> {
  int _selectedYear = 1405;
  String _statusFilter = 'all';
  String _search = '';

  @override
  void initState() {
    super.initState();

    if (widget.periods.isNotEmpty) {
      _selectedYear = widget.periods
          .map((e) => e.periodYear)
          .reduce((a, b) => a > b ? a : b);
    }
  }

  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final allPeriods = widget.periods;

    final availableYears =
        <int>{1405, ...allPeriods.map((e) => e.periodYear)}.toList()
          ..sort((a, b) => b.compareTo(a));

    if (!availableYears.contains(_selectedYear)) {
      _selectedYear = availableYears.first;
    }

    final yearPeriods =
        allPeriods
            .where((period) => period.periodYear == _selectedYear)
            .toList();

    final filteredRows =
        _buildMonthlyRows(yearPeriods).where(_matchesFilter).toList();

    int count(String status) =>
        yearPeriods.where((period) => period.status == status).length;
    final summary = [
      (
        'کل دوره‌ها',
        yearPeriods.length,
        Icons.calendar_month_outlined,
        Brand.navy,
      ),
      ('پیش‌نویس', count('draft'), Icons.edit_note, Colors.orange.shade700),
      (
        'در انتظار مدیرعامل',
        count('pending_ceo'),
        Icons.pending_actions,
        Colors.blue.shade700,
      ),
      (
        'در انتظار مشاور',
        count('pending_consultant'),
        Icons.assignment_outlined,
        Colors.indigo.shade700,
      ),
      (
        'تأیید نهایی',
        count('consultant_approved') + count('paid'),
        Icons.verified_outlined,
        Colors.teal.shade700,
      ),
    ];
    return ListView(
      children: [
        Text('دوره‌های حقوق', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 174,
              child: DropdownButtonFormField<int>(
                value: _selectedYear,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'سال مالی'),
                items: [
                  for (final year in availableYears)
                    DropdownMenuItem(
                      value: year,
                      child: Text(_toPersianDigits(year.toString())),
                    ),
                ],
                onChanged: (year) {
                  if (year != null) setState(() => _selectedYear = year);
                },
              ),
            ),
            FilledButton.icon(
              onPressed:
                  () => _openCreateDialog(context, initialYear: _selectedYear),
              icon: const Icon(Icons.add),
              label: const Text('دورهٔ جدید'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('خلاصهٔ سال مالی'),
          children: [
            PeriodCardsLayout(
              itemCount: summary.length,
              minimumWidth: 208,
              minimumHeight: 88,
              itemBuilder: (_, index) {
                final (title, value, icon, color) = summary[index];
                return _SummaryCard(
                  title: title,
                  value: _toPersianDigits(value.toString()),
                  subtitle: 'دوره',
                  icon: icon,
                  iconColor: color,
                );
              },
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed:
                    () => _openCreateDialog(
                      context,
                      initialYear: _selectedYear,
                      initialMonth: _findNextMissingMonth(yearPeriods),
                    ),
                icon: const Icon(Icons.calendar_today_outlined),
                label: const Text('ایجاد اولین ماهِ ثبت‌نشده'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _FiltersBar(
          search: _search,
          controller: _searchController,
          statusFilter: _statusFilter,
          onSearchChanged: (value) => setState(() => _search = value),
          onStatusChanged: (value) => setState(() => _statusFilter = value),
          onClear:
              () => setState(() {
                _searchController.clear();
                _search = '';
                _statusFilter = 'all';
              }),
        ),
        const SizedBox(height: 14),
        if (filteredRows.isEmpty)
          const _EmptyFilteredView()
        else
          PeriodCardsLayout(
            itemCount: filteredRows.length,
            minimumHeight: 147,
            itemBuilder:
                (context, index) => _MonthPeriodCard(
                  row: filteredRows[index],
                  companyId: widget.companyId,
                  onRefresh:
                      () => ref.invalidate(
                        payrollPeriodsProvider(widget.companyId),
                      ),
                  onCreate:
                      (month) => _openCreateDialog(
                        context,
                        initialYear: _selectedYear,
                        initialMonth: month,
                      ),
                ),
          ),
      ],
    );
  }

  // ============================================================
  // MONTHLY ROWS
  // ============================================================

  List<_MonthlyRow> _buildMonthlyRows(List<PayrollPeriodModel> periods) {
    final map = <int, PayrollPeriodModel>{};

    for (final period in periods) {
      if (period.periodMonth >= 1 && period.periodMonth <= 12) {
        map[period.periodMonth] = period;
      }
    }

    return List.generate(12, (index) {
      final month = index + 1;

      return _MonthlyRow(month: month, period: map[month]);
    });
  }

  bool _matchesFilter(_MonthlyRow row) {
    final period = row.period;

    if (_statusFilter != 'all') {
      if (_statusFilter == 'missing') {
        if (period != null) {
          return false;
        }
      } else {
        if (period == null ||
            (period.status != _statusFilter &&
             !(_statusFilter == 'consultant_approved' && period.status == 'paid'))) {
          return false;
        }
      }
    }

    if (_search.trim().isNotEmpty) {
      final query = _search.trim().toLowerCase();

      final monthName = _monthName(row.month).toLowerCase();

      final title = '${monthName} $_selectedYear'.toLowerCase();

      if (!monthName.contains(query) && !title.contains(query)) {
        return false;
      }
    }

    return true;
  }

  int _findNextMissingMonth(List<PayrollPeriodModel> periods) {
    final existing = periods.map((e) => e.periodMonth).toSet();

    for (var month = 1; month <= 12; month++) {
      if (!existing.contains(month)) {
        return month;
      }
    }

    return 1;
  }

  // ============================================================
  // CREATE DIALOG
  // ============================================================

  Future<void> _openCreateDialog(
    BuildContext context, {
    required int initialYear,
    int? initialMonth,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (_) {
        return PayrollPeriodFormDialog(companyId: widget.companyId);
      },
    );

    if (!mounted) {
      return;
    }

    ref.invalidate(payrollPeriodsProvider(widget.companyId));
  }

  // ============================================================
  // MONTH
  // ============================================================

  String _monthName(int month) {
    const months = [
      'فروردین',
      'اردیبهشت',
      'خرداد',
      'تیر',
      'مرداد',
      'شهریور',
      'مهر',
      'آبان',
      'آذر',
      'دی',
      'بهمن',
      'اسفند',
    ];

    if (month < 1 || month > 12) {
      return 'نامشخص';
    }

    return months[month - 1];
  }

  // ============================================================
  // PERSIAN DIGITS
  // ============================================================

  String _toPersianDigits(String value) {
    const english = '0123456789';

    const persian = '۰۱۲۳۴۵۶۷۸۹';

    var result = value;

    for (var i = 0; i < 10; i++) {
      result = result.replaceAll(english[i], persian[i]);
    }

    return result;
  }
}

// ============================================================
// MONTHLY ROW MODEL
// ============================================================

class _MonthlyRow {
  const _MonthlyRow({required this.month, required this.period});

  final int month;
  final PayrollPeriodModel? period;
}

// ============================================================
// SUMMARY CARD
// ============================================================

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
  });

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: iconColor.withOpacity(.10),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: iconColor),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),

                const SizedBox(height: 3),

                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),

                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, color: Colors.grey.shade500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// FILTERS
// ============================================================

class _FiltersBar extends StatelessWidget {
  const _FiltersBar({
    required this.search,
    required this.controller,
    required this.statusFilter,
    required this.onSearchChanged,
    required this.onStatusChanged,
    required this.onClear,
  });

  final String search;
  final TextEditingController controller;
  final String statusFilter;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onStatusChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth < 480 ? constraints.maxWidth : 250.0;
      const statuses = {
        'all': 'همهٔ وضعیت‌ها',
        'draft': 'پیش‌نویس',
        'calculated': 'محاسبه‌شده',
        'approved': 'تأییدشده',
        'pending_ceo': 'در انتظار مدیرعامل',
        'ceo_approved': 'تأیید مدیرعامل',
        'pending_consultant': 'در انتظار مشاور',
        'consultant_approved': 'تأیید نهایی',

        'cancelled': 'لغوشده',
      };
      return Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: width,
            child: TextFormField(
              controller: controller,
              onChanged: onSearchChanged,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                labelText: 'جستجوی ماه یا سال',
              ),
            ),
          ),
          SizedBox(
            width: width,
            child: DropdownButtonFormField<String>(
              value: statuses.containsKey(statusFilter) ? statusFilter : 'all',
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'وضعیت دوره'),
              items: [
                for (final entry in statuses.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (value) {
                if (value != null) onStatusChanged(value);
              },
            ),
          ),
          if (search.isNotEmpty || statusFilter != 'all')
            TextButton(
              onPressed: onClear,
              child: const Text('پاک کردن فیلترها'),
            ),
        ],
      );
    },
  );
}

class _MonthPeriodCard extends ConsumerWidget {
  const _MonthPeriodCard({
    required this.row,
    required this.companyId,
    required this.onRefresh,
    required this.onCreate,
  });

  final _MonthlyRow row;
  final String companyId;
  final VoidCallback onRefresh;
  final Future<void> Function(int month) onCreate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(workspaceAccountProvider).valueOrNull;
    final canEdit = account?.reviewsFinancialPeriods == false;
    final period = row.period;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.calendar_month_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _monthNameStatic(row.month),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (period != null && canEdit)
                  PopupMenuButton<String>(
                    tooltip: 'عملیات دوره',
                    onSelected: (action) async {
                      if (action == 'edit') {
                        await showDialog<void>(
                          context: context,
                          builder:
                              (_) => PayrollPeriodFormDialog(
                                companyId: companyId,
                                period: period,
                              ),
                        );
                      } else {
                        await _deletePeriod(context, period);
                      }
                      if (context.mounted) onRefresh();
                    },
                    itemBuilder:
                        (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('ویرایش')),
                          PopupMenuItem(value: 'delete', child: Text('حذف')),
                        ],
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _StatusBadge(status: period?.status),
            if (period != null) ...[
              const SizedBox(height: 6),
              Text(
                _periodRange(period),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child:
                  period == null
                      ? FilledButton.tonalIcon(
                        onPressed: () => onCreate(row.month),
                        icon: const Icon(Icons.add),
                        label: const Text('ایجاد دوره'),
                      )
                      : OutlinedButton.icon(
                        onPressed: () async {
                          if (period.status == 'draft' && canEdit) {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder:
                                    (_) => PayrollRecordsPage(
                                      companyId: companyId,
                                      period: period,
                                    ),
                              ),
                            );
                          } else {
                            await context.push(
                              '/consultant/companies/$companyId/payroll/periods/${period.id}',
                            );
                          }
                          if (context.mounted) onRefresh();
                        },
                        icon: const Icon(Icons.visibility_outlined),
                        label: const Text('مشاهدهٔ دوره'),
                      ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deletePeriod(
    BuildContext context,
    PayrollPeriodModel period,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text(
            'حذف دوره حقوق',
            style: TextStyle(fontWeight: FontWeight.w900),
          ),
          content: Text('آیا از حذف دوره ${period.title} مطمئن هستید؟'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text('انصراف'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade700,
              ),
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('حذف'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    try {
      final repository = ProviderScope.containerOf(
        context,
        listen: false,
      ).read(payrollPeriodRepositoryProvider);

      await repository.deletePeriod(period.id);

      if (!context.mounted) {
        return;
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('دوره حقوق حذف شد.')));
    } catch (error) {
      if (!context.mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade700,
          content: Text(_friendlyError(error)),
        ),
      );
    }
  }
}
// ============================================================
// STATUS BADGE
// ============================================================

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final String? status;

  @override
  Widget build(BuildContext context) {
    if (status == null) {
      return _badge(
        text: 'ایجاد نشده',
        icon: Icons.radio_button_unchecked_rounded,
        foreground: Colors.grey.shade600,
        background: Colors.grey.shade100,
      );
    }

    switch (status) {
      case 'draft':
        return _badge(
          text: 'پیش‌نویس',
          icon: Icons.edit_note_rounded,
          foreground: Colors.orange.shade800,
          background: Colors.orange.shade50,
        );

      case 'calculated':
        return _badge(
          text: 'محاسبه شده',
          icon: Icons.calculate_rounded,
          foreground: Colors.blue.shade800,
          background: Colors.blue.shade50,
        );

      case 'approved':
        return _badge(
          text: 'تأیید شده',
          icon: Icons.verified_rounded,
          foreground: Colors.indigo.shade800,
          background: Colors.indigo.shade50,
        );

      case 'paid':
        return _badge(
          text: 'تأیید نهایی',
          icon: Icons.payments_rounded,
          foreground: Colors.green.shade800,
          background: Colors.green.shade50,
        );

      case 'cancelled':
        return _badge(
          text: 'لغو شده',
          icon: Icons.cancel_rounded,
          foreground: Colors.red.shade800,
          background: Colors.red.shade50,
        );

      default:
        return _badge(
          text: status!,
          icon: Icons.help_outline_rounded,
          foreground: Colors.grey.shade700,
          background: Colors.grey.shade100,
        );
    }
  }

  Widget _badge({
    required String text,
    required IconData icon,
    required Color foreground,
    required Color background,
  }) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: foreground),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: foreground,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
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
// YEAR INFO
// ============================================================

class _EmptyFilteredView extends StatelessWidget {
  const _EmptyFilteredView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_off_rounded, size: 54, color: Colors.grey.shade400),

          const SizedBox(height: 12),

          const Text(
            'دوره‌ای با این فیلتر پیدا نشد.',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),

          const SizedBox(height: 6),

          Text(
            'فیلترها را تغییر دهید یا پاک کنید.',
            style: TextStyle(color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// ERROR
// ============================================================

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.error, required this.onRetry});

  final String error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 50,
            color: Colors.red.shade700,
          ),

          const SizedBox(height: 12),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 30),
            child: Text(error, textAlign: TextAlign.center),
          ),

          const SizedBox(height: 14),

          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('تلاش مجدد'),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// HELPERS
// ============================================================

String _monthNameStatic(int month) {
  const months = [
    'فروردین',
    'اردیبهشت',
    'خرداد',
    'تیر',
    'مرداد',
    'شهریور',
    'مهر',
    'آبان',
    'آذر',
    'دی',
    'بهمن',
    'اسفند',
  ];

  if (month < 1 || month > 12) {
    return 'نامشخص';
  }

  return months[month - 1];
}

String _periodRange(PayrollPeriodModel period) {
  final year = _toPersianDigitsStatic(period.periodYear.toString());

  final month = _toPersianDigitsStatic(
    period.periodMonth.toString().padLeft(2, '0'),
  );

  return '$year/$month/۰۱  تا  $year/$month/۳۱';
}

String _toPersianDigitsStatic(String value) {
  const english = '0123456789';

  const persian = '۰۱۲۳۴۵۶۷۸۹';

  var result = value;

  for (var i = 0; i < 10; i++) {
    result = result.replaceAll(english[i], persian[i]);
  }

  return result;
}

String _friendlyError(Object error) {
  final message = error.toString();

  if (message.contains('23505') ||
      message.toLowerCase().contains('duplicate')) {
    return 'این دوره حقوق قبلاً برای این ماه ثبت شده است.';
  }

  if (message.contains('42501') ||
      message.toLowerCase().contains('permission denied')) {
    return 'دسترسی لازم برای انجام این عملیات وجود ندارد.';
  }

  if (message.contains('23503')) {
    return 'اطلاعات مرتبط با این دوره معتبر نیست.';
  }

  if (message.startsWith('Exception: ')) {
    return message.substring('Exception: '.length);
  }

  return message;
}
