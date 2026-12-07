import 'package:tarazyar/shared/presentation/widgets/period_review_totals.dart';
import 'package:tarazyar/shared/presentation/widgets/rial_input.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';
import '../../data/payroll_cost_center_record_provider.dart';
import '../../data/payroll_cost_center_record_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tarazyar/accountant/payroll/application/accountant_payroll_records_provider.dart';
import 'package:tarazyar/consultant/dashboard/presentation/widgets/company_scaffold.dart';
import 'package:tarazyar/core/constants/brand.dart';
import 'package:tarazyar/shared/application/workspace_providers.dart';

class ConsultantPayrollReviewPage extends ConsumerStatefulWidget {
  const ConsultantPayrollReviewPage({
    super.key,
    required this.companyId,
    required this.periodId,
  });
  final String companyId;
  final String periodId;

  @override
  ConsumerState<ConsultantPayrollReviewPage> createState() =>
      _ConsultantPayrollReviewPageState();
}

class _ConsultantPayrollReviewPageState
    extends ConsumerState<ConsultantPayrollReviewPage> {
  bool _saving = false;

  Future<void> _recordDecision({required bool approve}) async {
    final note = await showDialog<String>(
      context: context,
      builder: (context) => _DecisionDialog(approve: approve),
    );
    if (!mounted || note == null || _saving) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(workspaceClientProvider)
          .rpc(
            'process_payroll_period',
            params: {
              'p_period_id': widget.periodId,
              'p_action':
                  approve ? 'approve_by_consultant' : 'return_by_consultant',
              'p_note': note.isEmpty ? null : note,
            },
          );
      if (!mounted) return;
      ref.invalidate(accountantPayrollRecordsProvider(widget.periodId));
      ref.invalidate(workspaceNotificationsProvider);
      _message(
        approve
            ? 'تأیید نهایی حقوق ثبت شد.'
            : 'دورهٔ حقوق برای اصلاح برگردانده شد.',
      );
    } on PostgrestException catch (error) {
      if (mounted) _message(error.message);
    } on Exception {
      if (mounted) _message('ثبت نتیجه انجام نشد. دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmLegacyNet(PayrollCostCenterRecordModel unit) async {
    final form = GlobalKey<FormState>();
    String amountText = '';
    final amount = await showDialog<double>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text('خالص پرداختی ${unit.costCenterName ?? 'واحد'}'),
            scrollable: true,
            content: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'مبلغ مستند پرداختی پس از کسورات را از سند حقوق همان دوره وارد کنید.',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    autofocus: true,
                    textDirection: TextDirection.ltr,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: const [RialInputFormatter()],
                    decoration: const InputDecoration(
                      labelText: 'خالص پرداختی',
                      suffixText: 'ریال',
                    ),
                    onChanged: (value) => amountText = value,
                    validator: (_) {
                      final amount = parseAccountingAmount(amountText);
                      return amount == null || amount < 0
                          ? 'مبلغ معتبر وارد کنید.'
                          : null;
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('انصراف'),
              ),
              FilledButton(
                onPressed: () {
                  if (form.currentState!.validate()) {
                    Navigator.pop(context, parseAccountingAmount(amountText));
                  }
                },
                child: const Text('تأیید مبلغ'),
              ),
            ],
          ),
    );
    if (!mounted || amount == null || _saving) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(workspaceClientProvider)
          .rpc<void>(
            'confirm_legacy_payroll_unit_net',
            params: {'p_unit_id': unit.id, 'p_net': amount},
          );
      if (!mounted) return;
      ref.invalidate(payrollCostCenterRecordsProvider(widget.periodId));
      _message('خالص پرداختی تأیید شد.');
    } on PostgrestException catch (error) {
      if (mounted) _message(error.message);
    } on Exception {
      if (mounted) _message('ثبت مبلغ انجام نشد. دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _message(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) {
    final provider = accountantPayrollRecordsProvider(widget.periodId);
    final state = ref.watch(provider);
    return CompanyScaffold(
      companyId: widget.companyId,
      currentRoute: '/consultant/companies/${widget.companyId}/payroll/periods',
      title: 'بررسی دورهٔ حقوق',
      body: state.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error:
            (_, _) => Center(
              child: OutlinedButton.icon(
                onPressed: () => ref.invalidate(provider),
                icon: const Icon(Icons.refresh),
                label: const Text('دریافت دوبارهٔ دوره'),
              ),
            ),
        data: (data) {
          if (data.period.companyId != widget.companyId) {
            return const Center(child: Text('دوره در این شرکت پیدا نشد.'));
          }
          final unitsProvider = payrollCostCenterRecordsProvider(
            widget.periodId,
          );
          return ref
              .watch(unitsProvider)
              .when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error:
                    (_, _) => Center(
                      child: OutlinedButton(
                        onPressed: () => ref.invalidate(unitsProvider),
                        child: const Text('دریافت دوبارهٔ ثبت حقوق واحدها'),
                      ),
                    ),
                data: (units) => _buildPeriod(context, data, units),
              );
        },
      ),
    );
  }

  Widget _buildPeriod(
    BuildContext context,
    AccountantPayrollRecordsData data,
    List<PayrollCostCenterRecordModel> units,
  ) {
    final period = data.period;
    final status = switch (period.normalizedStatus) {
      'pending_consultant' => 'ارسال‌شده برای بررسی',
      'consultant_approved' => 'تأیید نهایی شده',
      'draft' => 'پیش‌نویس',
      'paid' => 'تأیید نهایی',
      'pending_ceo' => 'در انتظار مدیرعامل',
      'ceo_approved' => 'تأیید مدیرعامل',
      'cancelled' => 'لغو شده',
      'rejected' => 'برگشت داده شده',
      _ => 'وضعیت دوره',
    };
    final money = NumberFormat.decimalPattern('fa');
    final count = NumberFormat('0', 'fa');
    final unitTotal = units.fold<double>(
      0,
      (sum, unit) => sum + unit.totalPayrollCost,
    );
    final net =
        units.any((unit) => unit.netPaidAmount == null)
            ? null
            : units.fold<double>(0, (sum, unit) => sum + unit.netPaidAmount!);
    final finalPayroll = const {
      'consultant_approved',
      'paid',
    }.contains(period.normalizedStatus);
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: (units.isEmpty ? data.records.length : units.length) + 2,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Card(
            margin: const EdgeInsets.only(bottom: 14),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'حقوق ${period.monthTitle} ${count.format(period.year)}',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(status, style: const TextStyle(color: Brand.slate)),
                  const SizedBox(height: 14),
                  if (period.normalizedStatus == 'pending_consultant') ...[
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed:
                              _saving
                                  ? null
                                  : () => _recordDecision(approve: true),
                          icon: const Icon(Icons.verified_outlined),
                          label: const Text('تأیید نهایی'),
                        ),
                        OutlinedButton.icon(
                          onPressed:
                              _saving
                                  ? null
                                  : () => _recordDecision(approve: false),
                          icon: const Icon(Icons.undo),
                          label: const Text('برگشت برای اصلاح'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          );
        }
        final rowCount = units.isEmpty ? data.records.length : units.length;
        if (index == rowCount + 1) {
          return PeriodReviewTotals(amounts: [
            ('ناخالص پرداختی', units.isEmpty ? data.totalGrossSalary
                : units.fold<double>(0, (sum, unit) => sum + unit.grossPay)),
            if (units.isEmpty || net != null) ('خالص پرداختی', units.isEmpty ? data.totalNetSalary : net!),
            ('کل هزینه کارفرما', units.isEmpty ? data.totalPayrollCost : unitTotal),
          ]);
        }
        if (units.isNotEmpty) {
          final unit = units[index - 1];
          return Card(
            child: ExpansionTile(
              leading: const Icon(Icons.apartment_outlined),
              title: Text(unit.costCenterName ?? 'مرکز هزینه'),
              subtitle: Text('${count.format(unit.employeeCount)} نفر · ${money.format(unit.totalPayrollCost)} ریال'),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ReviewAmounts(amounts: [
                  ...unit.breakdown,
                  if (unit.netPaidAmount != null) ('خالص پرداختی', unit.netPaidAmount!),
                ]),
                if (unit.netPaidAmount == null && finalPayroll)
                  TextButton(
                    onPressed: _saving ? null : () => _confirmLegacyNet(unit),
                    child: const Text('تأیید خالص سابقه'),
                  ),
              ],
            ),
          );
        }
        final record = data.records[index - 1];
        final employee = data.employeeById(record.employeeId);
        return Card(
          child: ExpansionTile(
            leading: const Icon(Icons.badge_outlined),
            title: Text(employee?.fullName ?? 'رکورد حقوق'),
            subtitle: Text('خالص حقوق ${money.format(record.netSalary)} ریال'),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              ReviewAmounts(amounts: [
                ('حقوق پایه', record.baseSalary), ('اضافه‌کاری', record.overtimeAmount),
                ('پاداش', record.bonusAmount), ('مزایا', record.allowanceAmount),
                ('ناخالص پرداختی', record.grossSalary), ('بیمه کارکنان', record.employeeInsurance),
                ('بیمه کارفرما', record.employerInsurance), ('مالیات', record.taxAmount),
                ('خالص پرداختی', record.netSalary),
              ]),
            ],
          ),
        );
      },
    );
  }
}

class _DecisionDialog extends StatefulWidget {
  const _DecisionDialog({required this.approve});
  final bool approve;

  @override
  State<_DecisionDialog> createState() => _DecisionDialogState();
}

class _DecisionDialogState extends State<_DecisionDialog> {
  final _form = GlobalKey<FormState>();
  String _note = '';

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.approve ? 'تأیید نهایی حقوق' : 'برگشت حقوق برای اصلاح'),
    content: Form(
      key: _form,
      child: TextFormField(
        autofocus: !widget.approve,
        maxLength: 500,
        maxLines: 3,
        decoration: InputDecoration(
          labelText: widget.approve ? 'یادداشت اختیاری' : 'دلیل برگشت',
        ),
        onChanged: (value) => _note = value.trim(),
        validator:
            (_) =>
                !widget.approve && _note.isEmpty
                    ? 'دلیل برگشت را بنویسید.'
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
        child: const Text('ثبت نتیجه'),
      ),
    ],
  );
}
