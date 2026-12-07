import 'package:tarazyar/shared/presentation/widgets/rial_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:tarazyar/shared/domain/accounting_amount.dart';
import 'package:tarazyar/accountant/banking/application/accountant_fiscal_period_entry_provider.dart';
import 'package:tarazyar/accountant/dashboard/presentation/widgets/accountant_scaffold.dart';
import 'package:tarazyar/shared/domain/workbook_import.dart';
import 'package:tarazyar/shared/presentation/widgets/workbook_import_button.dart';

class AccountantFiscalPeriodEntryPage extends ConsumerStatefulWidget {
  final String periodId;

  const AccountantFiscalPeriodEntryPage({super.key, required this.periodId});

  @override
  ConsumerState<AccountantFiscalPeriodEntryPage> createState() =>
      _AccountantFiscalPeriodEntryPageState();
}

class _AccountantFiscalPeriodEntryPageState
    extends ConsumerState<AccountantFiscalPeriodEntryPage> {
  final _formKey = GlobalKey<FormState>();

  bool _saving = false;
  bool _sending = false;

  final Map<String, Map<String, TextEditingController>> _bankControllers = {};
  final Map<String, Map<String, TextEditingController>> _cashControllers = {};
  final Map<String, Map<String, TextEditingController>> _pettyControllers = {};

  @override
  void dispose() {
    _disposeControllers(_bankControllers);
    _disposeControllers(_cashControllers);
    _disposeControllers(_pettyControllers);
    super.dispose();
  }

  void _disposeControllers(
    Map<String, Map<String, TextEditingController>> groups,
  ) {
    for (final fields in groups.values) {
      for (final controller in fields.values) {
        controller.dispose();
      }
    }
  }

  TextEditingController _controller(
    Map<String, Map<String, TextEditingController>> groups,
    String rowId,
    String field,
    double value,
  ) {
    final row = groups.putIfAbsent(rowId, () => {});

    return row.putIfAbsent(
      field,
      () => TextEditingController(text: _formatNumber(value)),
    );
  }

  String _formatNumber(double value) {
    if (value == 0) return '';

    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }

    return value.toString();
  }

  double _parse(String value) {
    return parseAccountingAmount(value) ?? 0;
  }

  String _money(double value) {
    return NumberFormat('#,##0.##', 'fa').format(value);
  }

  void _recalculateBank(Map<String, TextEditingController> fields) {
    final ledger = bankLedgerBalance(
      _parse(fields['opening']!.text),
      _parse(fields['debit']!.text),
      _parse(fields['credit']!.text),
    );
    fields['ledger']!.text = accountingAmountText(ledger);
    fields['discrepancy']!.text = accountingAmountText(bankDiscrepancy(_parse(fields['closing']!.text), ledger));
    setState(() {});
  }

  void _recalculateDiscrepancy(Map<String, TextEditingController> fields) {
    // مانده پایان دوره عدد صورت‌حساب است. مغایرت از مقایسه با دفاتر به دست می‌آید.
    final closing = _parse(fields['closing']!.text);
    final ledger = _parse(fields['ledger']!.text);
    fields['discrepancy']!.text = _formatNumber(closing - ledger);
  }

  Future<void> _save(AccountantFiscalPeriodEntryData data) async {
    if (!data.period.canEdit) {
      _showError('این دوره در حال حاضر قابل ویرایش نیست.');
      return;
    }
    for (final group in [
      _bankControllers,
      _cashControllers,
      _pettyControllers,
    ]) {
      for (final fields in group.values) {
        for (final entry in fields.entries) {
          if (entry.key == 'discrepancy' || group == _bankControllers && entry.key == 'ledger') continue;
          final text = entry.value.text.trim();
          if (text.isEmpty) continue;
          if (parseAccountingAmount(text) == null) {
            _showError('مبلغ را به صورت عدد با حداکثر دو رقم اعشار وارد کنید.');
            return;
          }
        }
      }
    }

    setState(() => _saving = true);

    try {
      for (final item in data.bankAccounts) {
        final fields = _bankControllers[item.bankAccountId]!;

        final opening = _parse(fields['opening']!.text);
        final debit = _parse(fields['debit']!.text);
        final credit = _parse(fields['credit']!.text);
        final closing = _parse(fields['closing']!.text);
        final ledger = bankLedgerBalance(opening, debit, credit);
        final discrepancy = bankDiscrepancy(closing, ledger);

        await AccountantFiscalPeriodEntryRepository.saveBankAccount(
          periodId: data.period.id,
          companyId: data.period.companyId,
          entry: item.copyWith(
            openingBalance: opening,
            debitTurnover: debit,
            creditTurnover: credit,
            closingBalance: closing,
            ledgerBalance: ledger,
            discrepancy: discrepancy,
          ),
        );
      }

      for (final item in data.cashBoxes) {
        final fields = _cashControllers[item.cashBoxId]!;

        final opening = _parse(fields['opening']!.text);
        final receipts = _parse(fields['receipts']!.text);
        final payments = _parse(fields['payments']!.text);
        final closing = _parse(fields['closing']!.text);
        final ledger = _parse(fields['ledger']!.text);
        final discrepancy = closing - ledger;

        await AccountantFiscalPeriodEntryRepository.saveCashBox(
          periodId: data.period.id,
          companyId: data.period.companyId,
          entry: item.copyWith(
            openingBalance: opening,
            totalReceipts: receipts,
            totalPayments: payments,
            closingBalance: closing,
            ledgerBalance: ledger,
            discrepancy: discrepancy,
          ),
        );
      }

      for (final item in data.pettyCashAccounts) {
        final fields = _pettyControllers[item.pettyCashId]!;

        final opening = _parse(fields['opening']!.text);
        final receipts = _parse(fields['receipts']!.text);
        final payments = _parse(fields['payments']!.text);
        final closing = _parse(fields['closing']!.text);
        final ledger = _parse(fields['ledger']!.text);
        final discrepancy = closing - ledger;

        await AccountantFiscalPeriodEntryRepository.savePettyCash(
          periodId: data.period.id,
          companyId: data.period.companyId,
          entry: item.copyWith(
            openingBalance: opening,
            totalReceipts: receipts,
            totalPayments: payments,
            closingBalance: closing,
            ledgerBalance: ledger,
            discrepancy: discrepancy,
          ),
        );
      }

      ref.invalidate(accountantFiscalPeriodEntryProvider(widget.periodId));

      if (mounted) {
        _showSuccess('اطلاعات دوره با موفقیت ذخیره شد.');
      }
    } catch (e) {
      if (mounted) {
        _showError('خطا در ذخیره اطلاعات:\n$e');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _sendToCompanyAdmin(AccountantFiscalPeriodEntryData data) async {
    if (!data.period.canEdit) {
      _showError('این دوره در وضعیت قابل ارسال نیست.');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('ارسال دوره برای مدیرعامل'),
            content: const Text(
              'پس از ارسال، حسابدار دیگر امکان ویرایش اطلاعات این دوره را ندارد.\n\n'
              'آیا از ثبت اولیه و ارسال برای مدیرعامل اطمینان دارید؟',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('انصراف'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('ارسال برای مدیرعامل'),
              ),
            ],
          ),
        );
      },
    );

    if (confirmed != true) return;

    setState(() => _sending = true);

    try {
      await _save(data);

      await AccountantFiscalPeriodEntryRepository.submitToCompanyAdmin(
        periodId: data.period.id,
        note: 'ثبت اولیه توسط حسابدار و ارسال برای بررسی مدیرعامل',
      );

      ref.invalidate(accountantFiscalPeriodEntryProvider(widget.periodId));

      if (mounted) {
        _showSuccess('دوره برای مدیرعامل ارسال شد.');
      }
    } catch (e) {
      if (mounted) {
        _showError('خطا در ارسال دوره:\n$e');
      }
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message, textDirection: TextDirection.rtl)),
    );
  }

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message, textDirection: TextDirection.rtl)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(
      accountantFiscalPeriodEntryProvider(widget.periodId),
    );

    return state.when(
      loading:
          () => const AccountantScaffold(
            currentRoute: '/accountant/banking/fiscal-periods',
            title: 'ثبت اطلاعات دوره',
            body: Center(child: CircularProgressIndicator()),
          ),
      error:
          (error, stackTrace) => AccountantScaffold(
            currentRoute: '/accountant/banking/fiscal-periods',
            title: 'ثبت اطلاعات دوره',
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'خطا در دریافت اطلاعات دوره\n\n$error',
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
      data: (data) {
        return AccountantScaffold(
          currentRoute: '/accountant/banking/fiscal-periods',
          title: 'ثبت اطلاعات دوره',
          body: _buildBody(data),
        );
      },
    );
  }

  Widget _buildBody(AccountantFiscalPeriodEntryData data) {
    final theme = Theme.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 800;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Form(
        key: _formKey,
        child: ListView(
          padding: EdgeInsets.all(compact ? 16 : 24),
          children: [
            _buildHeader(data, compact),
            const SizedBox(height: 20),
            _buildWorkflowCard(data),
            const SizedBox(height: 20),
            _buildLoanClosing(data),
            const SizedBox(height: 20),
            _buildBankSection(data, compact),
            const SizedBox(height: 20),
            _buildCashSection(data, compact),
            const SizedBox(height: 20),
            _buildPettySection(data, compact),
            const SizedBox(height: 24),
            _buildBottomActions(data, compact, theme),
          ],
        ),
      ),
    );
  }

  Widget _buildLoanClosing(AccountantFiscalPeriodEntryData data) {
    final period = data.period;
    final value = period.loanClosingBalance;
    return Card(
      child: ListTile(
        leading: const Icon(Icons.account_balance_outlined),
        title: const Text('ماندهٔ تسهیلات در پایان دوره'),
        subtitle: Text(value == null ? 'ثبت نشده' : _money(value.toDouble())),
        trailing:
            period.canEdit
                ? IconButton(
                  tooltip: 'ثبت ماندهٔ تسهیلات',
                  onPressed: () async {
                    final saved = await showDialog<bool>(
                      context: context,
                      builder: (context) => _LoanClosingDialog(period: period),
                    );
                    if (mounted && saved == true) {
                      ref.invalidate(
                        accountantFiscalPeriodEntryProvider(period.id),
                      );
                    }
                  },
                  icon: const Icon(Icons.edit_outlined),
                )
                : null,
      ),
    );
  }

  Widget _buildHeader(AccountantFiscalPeriodEntryData data, bool compact) {
    return Container(
      padding: EdgeInsets.all(compact ? 18 : 24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Theme.of(context).colorScheme.surface,
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: Theme.of(
                context,
              ).colorScheme.primary.withValues(alpha: .10),
            ),
            child: Icon(
              Icons.calendar_month_rounded,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data.period.title.isEmpty
                      ? 'دوره ${data.period.month} سال ${data.period.year}'
                      : data.period.title,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'ثبت اطلاعات مالی دوره',
                  style: TextStyle(
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: .65),
                  ),
                ),
              ],
            ),
          ),
          _statusChip(data.period.status),
        ],
      ),
    );
  }

  Widget _buildWorkflowCard(AccountantFiscalPeriodEntryData data) {
    final status = data.period.status;

    final steps = [
      ('ثبت حسابدار', 'open'),
      ('بررسی مدیرعامل', 'submitted_to_company_admin'),
      ('بررسی مشاور', 'submitted_to_consultant'),
      ('تأیید نهایی', 'approved'),
    ];

    int activeIndex = 0;

    if (status == 'submitted_to_company_admin') {
      activeIndex = 1;
    } else if (status == 'submitted_to_consultant') {
      activeIndex = 2;
    } else if (status == 'approved' || status == 'closed') {
      activeIndex = 3;
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'گردش بررسی دوره',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 8,
            runSpacing: 10,
            children: List.generate(steps.length, (index) {
              final active = index <= activeIndex;

              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color:
                          active
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(
                                context,
                              ).colorScheme.surfaceContainerHighest,
                    ),
                    child: Center(
                      child:
                          active
                              ? Icon(
                                index < activeIndex
                                    ? Icons.check_rounded
                                    : Icons.circle,
                                size: 16,
                                color: Colors.white,
                              )
                              : Text(
                                '${index + 1}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    steps[index].$1,
                    style: TextStyle(
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  if (index < steps.length - 1)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Icon(Icons.chevron_left_rounded, size: 18),
                    ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildBankSection(AccountantFiscalPeriodEntryData data, bool compact) {
    return _section(
      title: 'حساب‌های بانکی',
      icon: Icons.account_balance_rounded,
      count: data.bankAccounts.length,
      child:
          data.bankAccounts.isEmpty
              ? _empty('حساب بانکی برای این شرکت ثبت نشده است.')
              : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (data.period.canEdit && !_saving && !_sending) ...[
                    _bankWorkbook(data),
                    const SizedBox(height: 12),
                  ],
                  ...data.bankAccounts.map((item) {
                    final fields = _bankControllers.putIfAbsent(
                      item.bankAccountId,
                      () => {
                        'opening': RialEditingController(
                          text: _formatNumber(item.openingBalance),
                        ),
                        'debit': RialEditingController(
                          text: _formatNumber(item.debitTurnover),
                        ),
                        'credit': RialEditingController(
                          text: _formatNumber(item.creditTurnover),
                        ),
                        'closing': RialEditingController(
                          text: _formatNumber(item.closingBalance),
                        ),
                        'ledger': RialEditingController(
                          text: data.period.canEdit
                              ? accountingAmountText(bankLedgerBalance(item.openingBalance, item.debitTurnover, item.creditTurnover))
                              : _formatNumber(item.ledgerBalance),
                        ),
                        'discrepancy': RialEditingController(
                          text: data.period.canEdit
                              ? accountingAmountText(bankDiscrepancy(item.closingBalance, bankLedgerBalance(item.openingBalance, item.debitTurnover, item.creditTurnover)))
                              : _formatNumber(item.discrepancy),
                        ),
                      },
                    );

                    return _bankCard(
                      item,
                      fields,
                      enabled: data.period.canEdit,
                      compact: compact,
                    );
                  }),
                  const SizedBox(height: 8),
                  _bankTotals(data.bankAccounts),
                ],
              ),
    );
  }

  Widget _bankTotals(List<BankAccountPeriodEntry> accounts) {
    var debit = 0;
    var ledger = 0;
    for (final account in accounts) {
      final fields = _bankControllers[account.bankAccountId]!;
      debit += accountingCents(bankDebitTotal(
        _parse(fields['opening']!.text),
        _parse(fields['debit']!.text),
      ));
      final ledgerText = fields['ledger']!.text.replaceAll(',', '');
      ledger += accountingCents(double.tryParse(ledgerText) ?? 0);
    }
    final style = Theme.of(context).textTheme.titleSmall;
    return Wrap(
      spacing: 20,
      runSpacing: 8,
      children: [
        Text('جمع بدهکار با ماندهٔ اول دوره · ${_money(debit / 100)} ریال', style: style),
        Text('جمع ماندهٔ دفاتر · ${_money(ledger / 100)} ریال', style: style),
      ],
    );
  }

  Widget _bankWorkbook(
    AccountantFiscalPeriodEntryData data,
  ) => WorkbookImportButton(
    headers: WorkbookImport.bankHeaders,
    instructions:
        'شماره حساب را در اکسل با قالب متن وارد کنید. ماندهٔ دفاتر و مغایرت از گردش‌ها دوباره محاسبه می‌شوند. پس از انتقال، فرم دوره را بازبینی و ذخیره کنید.',
    confirmLabel: 'انتقال به فرم',
    successLabel: (count) => '$count ردیف به فرم دوره منتقل شد.',
    validate:
        (table) async => WorkbookImport.bank(
          table,
          accounts: [
            for (final account in data.bankAccounts)
              (
                id: account.bankAccountId,
                label: account.bankName,
                code: account.accountNumber,
              ),
          ],
        ),
    describe: (row) {
      final account = data.bankAccounts.firstWhere(
        (account) => account.bankAccountId == row['account_id'],
      );
      final closing = _money((row['closing'] as num).toDouble());
      final discrepancy = _money((row['discrepancy'] as num).toDouble());
      return '${account.bankName} (${account.accountNumber}) — مانده $closing، مغایرت $discrepancy ریال';
    },
    save: (rows) async {
      for (final row in rows) {
        final fields = _bankControllers[row['account_id']]!;
        for (final field in fields.entries) {
          field.value.text = row[field.key].toString();
        }
      }
      if (mounted) setState(() {});
    },
  );

  Widget _buildCashSection(AccountantFiscalPeriodEntryData data, bool compact) {
    return _section(
      title: 'صندوق‌ها',
      icon: Icons.point_of_sale_rounded,
      count: data.cashBoxes.length,
      child:
          data.cashBoxes.isEmpty
              ? _empty('صندوقی برای این شرکت ثبت نشده است.')
              : Column(
                children:
                    data.cashBoxes.map((item) {
                      final fields = _cashControllers.putIfAbsent(
                        item.cashBoxId,
                        () => {
                          'opening': RialEditingController(
                            text: _formatNumber(item.openingBalance),
                          ),
                          'receipts': RialEditingController(
                            text: _formatNumber(item.totalReceipts),
                          ),
                          'payments': RialEditingController(
                            text: _formatNumber(item.totalPayments),
                          ),
                          'closing': RialEditingController(
                            text: _formatNumber(item.closingBalance),
                          ),
                          'ledger': RialEditingController(
                            text: _formatNumber(item.ledgerBalance),
                          ),
                          'discrepancy': RialEditingController(
                            text: _formatNumber(item.discrepancy),
                          ),
                        },
                      );

                      return _cashCard(
                        item,
                        fields,
                        enabled: data.period.canEdit,
                        compact: compact,
                      );
                    }).toList(),
              ),
    );
  }

  Widget _buildPettySection(
    AccountantFiscalPeriodEntryData data,
    bool compact,
  ) {
    return _section(
      title: 'تنخواه‌ها',
      icon: Icons.wallet_rounded,
      count: data.pettyCashAccounts.length,
      child:
          data.pettyCashAccounts.isEmpty
              ? _empty('تنخواهی برای این شرکت ثبت نشده است.')
              : Column(
                children:
                    data.pettyCashAccounts.map((item) {
                      final fields = _pettyControllers.putIfAbsent(
                        item.pettyCashId,
                        () => {
                          'opening': RialEditingController(
                            text: _formatNumber(item.openingBalance),
                          ),
                          'receipts': RialEditingController(
                            text: _formatNumber(item.totalReceipts),
                          ),
                          'payments': RialEditingController(
                            text: _formatNumber(item.totalPayments),
                          ),
                          'closing': RialEditingController(
                            text: _formatNumber(item.closingBalance),
                          ),
                          'ledger': RialEditingController(
                            text: _formatNumber(item.ledgerBalance),
                          ),
                          'discrepancy': RialEditingController(
                            text: _formatNumber(item.discrepancy),
                          ),
                        },
                      );

                      return _pettyCard(
                        item,
                        fields,
                        enabled: data.period.canEdit,
                        compact: compact,
                      );
                    }).toList(),
              ),
    );
  }

  Widget _section({
    required String title,
    required IconData icon,
    required int count,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Theme.of(context).colorScheme.surface,
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon),
              const SizedBox(width: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  color: Theme.of(
                    context,
                  ).colorScheme.primary.withValues(alpha: .10),
                ),
                child: Text('$count مورد'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          child,
        ],
      ),
    );
  }

  Widget _bankCard(
    BankAccountPeriodEntry item,
    Map<String, TextEditingController> fields, {
    required bool enabled,
    required bool compact,
  }) {
    return _entryCard(
      title: item.bankName,
      subtitle:
          item.accountNumber.isEmpty
              ? 'شماره حساب ثبت نشده'
              : 'شماره حساب: ${item.accountNumber}',
      icon: Icons.account_balance_rounded,
      enabled: enabled,
      children: [
        _field(fields['opening']!, 'ماندهٔ اول دوره', enabled, onChanged: (_) => _recalculateBank(fields)),
        _field(fields['debit']!, 'گردش بدهکار', enabled, onChanged: (_) => _recalculateBank(fields)),
        _field(fields['credit']!, 'گردش بستانکار', enabled, onChanged: (_) => _recalculateBank(fields)),
        _field(
          fields['closing']!,
          'مانده پایان',
          enabled,
          onChanged: (_) => _recalculateBank(fields),
        ),
        _field(
          fields['ledger']!,
          'مانده دفاتر (محاسبه‌شده)',
          false,
        ),
        _field(fields['discrepancy']!, 'مغایرت', false),
      ],
    );
  }

  Widget _cashCard(
    CashBoxPeriodEntry item,
    Map<String, TextEditingController> fields, {
    required bool enabled,
    required bool compact,
  }) {
    return _entryCard(
      title: item.boxName,
      subtitle: 'صندوق',
      icon: Icons.point_of_sale_rounded,
      enabled: enabled,
      children: [
        _field(fields['opening']!, 'ماندهٔ اول دوره', enabled),
        _field(fields['receipts']!, 'جمع دریافت‌ها', enabled),
        _field(fields['payments']!, 'جمع پرداخت‌ها', enabled),
        _field(
          fields['closing']!,
          'مانده پایان',
          enabled,
          onChanged: (_) => _recalculateDiscrepancy(fields),
        ),
        _field(
          fields['ledger']!,
          'مانده دفتر',
          enabled,
          onChanged: (_) => _recalculateDiscrepancy(fields),
        ),
        _field(fields['discrepancy']!, 'مغایرت', false),
      ],
    );
  }

  Widget _pettyCard(
    PettyCashPeriodEntry item,
    Map<String, TextEditingController> fields, {
    required bool enabled,
    required bool compact,
  }) {
    return _entryCard(
      title: item.name,
      subtitle: 'تنخواه',
      icon: Icons.wallet_rounded,
      enabled: enabled,
      children: [
        _field(fields['opening']!, 'ماندهٔ اول دوره', enabled),
        _field(fields['receipts']!, 'جمع دریافت‌ها', enabled),
        _field(fields['payments']!, 'جمع پرداخت‌ها', enabled),
        _field(
          fields['closing']!,
          'مانده پایان',
          enabled,
          onChanged: (_) => _recalculateDiscrepancy(fields),
        ),
        _field(
          fields['ledger']!,
          'مانده دفتر',
          enabled,
          onChanged: (_) => _recalculateDiscrepancy(fields),
        ),
        _field(fields['discrepancy']!, 'مغایرت', false),
      ],
    );
  }

  Widget _entryCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool enabled,
    required List<Widget> children,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(icon),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: .60),
                      ),
                    ),
                  ],
                ),
              ),
              if (!enabled)
                const Chip(
                  avatar: Icon(Icons.lock_outline_rounded, size: 16),
                  label: Text('فقط مشاهده'),
                ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns =
                  constraints.maxWidth >= 1050
                      ? 3
                      : constraints.maxWidth >= 650
                      ? 2
                      : 1;

              final spacing = 12.0;
              final itemWidth =
                  columns == 1
                      ? constraints.maxWidth
                      : (constraints.maxWidth - spacing * (columns - 1)) /
                          columns;

              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children:
                    children
                        .map(
                          (child) => SizedBox(width: itemWidth, child: child),
                        )
                        .toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label,
    bool enabled, {
    ValueChanged<String>? onChanged,
  }) {
    return TextFormField(
      controller: controller,
      enabled: enabled,
      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
      inputFormatters: const [RialInputFormatter(signed: true)],
      textDirection: TextDirection.ltr,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        suffixText: 'ریال',
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    );
  }

  Widget _empty(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .60),
        ),
      ),
    );
  }

  Widget _statusChip(String status) {
    String label;

    switch (status) {
      case 'open':
        label = 'در حال ثبت';
        break;
      case 'submitted_to_company_admin':
        label = 'در انتظار مدیرعامل';
        break;
      case 'submitted_to_consultant':
        label = 'در انتظار مشاور';
        break;
      case 'approved':
        label = 'تأیید شده';
        break;
      case 'closed':
        label = 'بسته شده';
        break;
      default:
        label = status;
    }

    return Chip(
      avatar: Icon(
        status == 'open' ? Icons.edit_outlined : Icons.lock_outline_rounded,
        size: 17,
      ),
      label: Text(label),
    );
  }

  Widget _buildBottomActions(
    AccountantFiscalPeriodEntryData data,
    bool compact,
    ThemeData theme,
  ) {
    if (!data.period.canEdit) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: theme.colorScheme.surfaceContainerLowest,
          border: Border.all(color: theme.dividerColor),
        ),
        child: Row(
          children: [
            const Icon(Icons.info_outline_rounded),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'این دوره برای حسابدار قابل ویرایش نیست. '
                'پس از بررسی مدیرعامل یا مشاور، وضعیت دوره از همین مسیر ادامه پیدا می‌کند.',
              ),
            ),
          ],
        ),
      );
    }

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      alignment: WrapAlignment.end,
      children: [
        OutlinedButton.icon(
          onPressed: _saving || _sending ? null : () => _save(data),
          icon:
              _saving
                  ? const SizedBox(
                    width: 17,
                    height: 17,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                  : const Icon(Icons.save_outlined),
          label: const Text('ذخیره ثبت اولیه'),
        ),
        FilledButton.icon(
          onPressed:
              _saving || _sending ? null : () => _sendToCompanyAdmin(data),
          icon:
              _sending
                  ? const SizedBox(
                    width: 17,
                    height: 17,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                  : const Icon(Icons.send_rounded),
          label: const Text('ارسال برای مدیرعامل'),
        ),
      ],
    );
  }
}

class _LoanClosingDialog extends StatefulWidget {
  const _LoanClosingDialog({required this.period});
  final AccountantFiscalPeriodInfo period;

  @override
  State<_LoanClosingDialog> createState() => _LoanClosingDialogState();
}

class _LoanClosingDialogState extends State<_LoanClosingDialog> {
  late final _controller = RialEditingController(
    text: widget.period.loanClosingBalance?.toString() ?? '',
  );
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    var value = _controller.text.trim().replaceAll(',', '').replaceAll('٬', '');
    for (var i = 0; i < 10; i++) {
      value = value.replaceAll('۰۱۲۳۴۵۶۷۸۹'[i], i.toString());
    }
    final amount = int.tryParse(value);
    if (value.isNotEmpty &&
        (amount == null || amount < 0 || amount > 9007199254740991)) {
      setState(() => _error = 'مانده را به ریال و به صورت عدد صحیح وارد کنید.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await AccountantFiscalPeriodEntryRepository.saveLoanClosingBalance(
        widget.period.id,
        amount,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted)
        setState(() {
          _saving = false;
          _error =
              'ذخیره انجام نشد. باز بودن دوره و دسترسی شرکت را بررسی کنید.';
        });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('ماندهٔ پایان دوره'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      enabled: !_saving,
      keyboardType: TextInputType.number,
      inputFormatters: const [RialInputFormatter(decimalDigits: 0)],
      textDirection: TextDirection.ltr,
      decoration: InputDecoration(
        labelText: 'مانده تسهیلات (ریال)',
        helperText: 'خالی بودن به معنی ثبت‌نشدن است.',
        errorText: _error,
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('انصراف'),
      ),
      FilledButton(
        onPressed: _saving ? null : _submit,
        child: const Text('ذخیره'),
      ),
    ],
  );
}
