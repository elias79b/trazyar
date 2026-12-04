import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:tarazyar/accountant/dashboard/presentation/widgets/accountant_scaffold.dart';
import 'package:tarazyar/accountant/payroll/application/accountant_payroll_records_provider.dart';
import 'package:tarazyar/consultant/companies/payroll/data/payroll_cost_center_record_model.dart';
import 'package:tarazyar/consultant/companies/payroll/data/payroll_cost_center_record_provider.dart';
import 'package:tarazyar/consultant/companies/payroll/presentation/widgets/payroll_cost_center_record_form_dialog.dart';

class AccountantPayrollUnitsPage extends ConsumerWidget {
  const AccountantPayrollUnitsPage({super.key, required this.periodId});

  final String periodId;

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    AccountantPayrollPeriodInfo period, [
    PayrollCostCenterRecordModel? record,
  ]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder:
          (_) => PayrollCostCenterRecordFormDialog(
            companyId: period.companyId,
            payrollPeriodId: period.id,
            record: record,
          ),
    );
    if (context.mounted && saved == true) {
      ref.invalidate(payrollCostCenterRecordsProvider(period.id));
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    PayrollCostCenterRecordModel record,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('حذف ثبت حقوق واحد'),
            content: Text(
              'ثبت حقوق «${record.costCenterName ?? 'این واحد'}» حذف شود؟',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('انصراف'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('حذف ثبت'),
              ),
            ],
          ),
    );
    if (!context.mounted || confirmed != true) return;
    try {
      await ref
          .read(payrollCostCenterRecordRepositoryProvider)
          .delete(record.id);
      if (context.mounted) {
        ref.invalidate(payrollCostCenterRecordsProvider(periodId));
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = accountantPayrollRecordsProvider(periodId);
    final records = payrollCostCenterRecordsProvider(periodId);
    final periodState = ref.watch(details);
    final recordState = ref.watch(records);
    void reload() {
      ref.invalidate(details);
      ref.invalidate(records);
    }

    final error = periodState.error ?? recordState.error;
    return AccountantScaffold(
      currentRoute: '/accountant/payroll/periods',
      title: 'حقوق و دستمزد واحدها',
      body:
          error != null
              ? Center(
                child: OutlinedButton.icon(
                  onPressed: reload,
                  icon: const Icon(Icons.refresh),
                  label: const Text('تلاش دوباره برای دریافت حقوق'),
                ),
              )
              : periodState.value == null || recordState.value == null
              ? const Center(child: CircularProgressIndicator())
              : _content(
                context,
                ref,
                periodState.requireValue,
                recordState.requireValue,
              ),
    );
  }

  Widget _content(
    BuildContext context,
    WidgetRef ref,
    AccountantPayrollRecordsData data,
    List<PayrollCostCenterRecordModel> units,
  ) {
    final money = NumberFormat('#,##0.##', 'fa');
    final period = data.period;
    final total = units.fold<double>(
      0,
      (sum, unit) => sum + unit.totalPayrollCost,
    );
    final totalNet =
        units.any((unit) => unit.netPaidAmount == null)
            ? null
            : units.fold<double>(0, (sum, unit) => sum + unit.netPaidAmount!);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'حقوق ${period.title}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text('جمع هزینهٔ واحدها ${money.format(total)} ریال'),
                if (units.isNotEmpty)
                  Text(
                    totalNet == null
                        ? 'جمع خالص پرداختی پس از تکمیل همهٔ واحدها مشخص می‌شود.'
                        : 'جمع خالص پرداختی ${money.format(totalNet)} ریال',
                  ),
                const SizedBox(height: 12),
                if (period.isDraft)
                  FilledButton.icon(
                    onPressed: () => _edit(context, ref, period),
                    icon: const Icon(Icons.add),
                    label: const Text('ثبت حقوق واحد'),
                  ),
              ],
            ),
          ),
        ),
        if (units.isEmpty)
          const ListTile(
            title: Text('هنوز حقوق هیچ واحدی برای این دوره ثبت نشده است.'),
          ),
        for (final unit in units)
          Card(
            child: ListTile(
              leading: const Icon(Icons.apartment_outlined),
              title: Text(unit.costCenterName ?? 'مرکز هزینه'),
              subtitle: Text(
                '${money.format(unit.employeeCount)} نفر · ${money.format(unit.totalPayrollCost)} ریال\n${unit.netPaidAmount == null ? 'خالص پرداختی ثبت نشده' : 'خالص پرداختی ${money.format(unit.netPaidAmount)} ریال'}',
              ),
              isThreeLine: true,
              trailing:
                  period.isDraft
                      ? PopupMenuButton<String>(
                        tooltip: 'عملیات واحد',
                        onSelected: (action) {
                          if (action == 'edit') {
                            _edit(context, ref, period, unit);
                          } else {
                            _delete(context, ref, unit);
                          }
                        },
                        itemBuilder:
                            (_) => const [
                              PopupMenuItem(
                                value: 'edit',
                                child: Text('ویرایش حقوق واحد'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('حذف ثبت'),
                              ),
                            ],
                      )
                      : null,
            ),
          ),
        if (data.records.isNotEmpty)
          Card(
            child: ExpansionTile(
              title: const Text('سوابق حقوق فردی'),
              subtitle: const Text('سوابق این دوره به‌صورت فقط خواندنی'),
              children: [
                for (final record in data.records)
                  ListTile(
                    title: Text(
                      data.employeeById(record.employeeId)?.fullName ??
                          'سند حقوق',
                    ),
                    subtitle: Text(
                      'هزینهٔ حقوق ${money.format(record.totalPayrollCost)} ریال',
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
