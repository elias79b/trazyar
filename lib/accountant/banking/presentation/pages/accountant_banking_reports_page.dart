import 'package:tarazyar/shared/domain/accounting_amount.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tarazyar/shared/presentation/widgets/fiscal_report_filters.dart';

import 'package:tarazyar/accountant/banking/application/accountant_banking_reports_provider.dart';
import 'package:tarazyar/accountant/dashboard/presentation/widgets/accountant_scaffold.dart';

class AccountantBankingReportsPage extends ConsumerWidget {
  final String companyId;

  const AccountantBankingReportsPage({super.key, required this.companyId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(accountantBankingReportsProvider(companyId));

    return AccountantScaffold(
      currentRoute: '/accountant/banking/reports',
      title: 'گزارش‌های بانکی',
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: state.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) {
            return _ErrorView(
              error: error.toString(),
              onRetry: () {
                ref.invalidate(accountantBankingReportsProvider(companyId));
              },
            );
          },
          data: (data) {
            return BankingReportsView(
              data: data,
              onRefresh: () async {
                ref.invalidate(accountantBankingReportsProvider(companyId));
                await ref.read(
                  accountantBankingReportsProvider(companyId).future,
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class BankingReportsView extends StatefulWidget {
  final AccountantBankingReportsData data;
  final Future<void> Function() onRefresh;
  final bool defaultToLatestYear;

  const BankingReportsView({
    super.key,
    required this.data,
    required this.onRefresh,
    this.defaultToLatestYear = false,
  });

  @override
  State<BankingReportsView> createState() => BankingReportsViewState();
}

class BankingReportsViewState extends State<BankingReportsView> {
  final _search = TextEditingController();
  int? _year;
  int _month = 0;
  String _account = '';
  bool _onlyDiscrepancies = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;

    final years =
        data.rows
            .map((row) => row.year)
            .where((year) => year > 0)
            .toSet()
            .toList()
          ..sort((a, b) => b.compareTo(a));
    final year =
        _year == 0 || years.contains(_year)
            ? _year!
            : widget.defaultToLatestYear
            ? years.firstOrNull ?? 0
            : 0;
    final yearRows = data.rows.where((row) => year == 0 || row.year == year);
    final months =
        yearRows
            .map((row) => row.month)
            .where((month) => month >= 1 && month <= 12)
            .toSet()
            .toList()
          ..sort();
    final month = months.contains(_month) ? _month : 0;

    final accounts = {
      '': 'همه حساب‌ها',
      for (final row in yearRows) _accountKey(row): _accountLabel(row),
    };
    final account = accounts.containsKey(_account) ? _account : '';

    final filteredRows =
        yearRows.where((row) {
          final search = _search.text.trim().toLowerCase();

          final matchesSearch =
              search.isEmpty ||
              row.bankName.toLowerCase().contains(search) ||
              row.accountNumber.toLowerCase().contains(search) ||
              row.periodTitle.toLowerCase().contains(search);

          final matchesPeriod = month == 0 || row.month == month;

          final matchesAccount = account.isEmpty || _accountKey(row) == account;

          final matchesDiscrepancy = !_onlyDiscrepancies || row.hasDiscrepancy;

          return matchesSearch &&
              matchesPeriod &&
              matchesAccount &&
              matchesDiscrepancy;
        }).toList();

    final totals = AccountantBankingReportTotals.fromRows(filteredRows);
    final grouped = <String, List<AccountantBankingReportRow>>{};
    for (final row in filteredRows) {
      (grouped[_accountKey(row)] ??= []).add(row);
    }
    final accountsWithTotals = [
      for (final rows in grouped.values)
        (rows: rows, totals: AccountantBankingReportTotals.fromRows(rows)),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 700;
        final isTablet = constraints.maxWidth < 1100;

        return RefreshIndicator(
          onRefresh: widget.onRefresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(isMobile ? 16 : 24),
            children: [
              _Header(rowCount: filteredRows.length),

              const SizedBox(height: 20),

              _FilterPanel(
                search: _search,
                dateFilters: FiscalReportFilters(
                  years: years,
                  year: year,
                  months: months,
                  month: month,
                  allowAllYears: true,
                  onYearChanged:
                      (value) => setState(() {
                        _year = value;
                        _month = 0;
                      }),
                  onMonthChanged: (value) => setState(() => _month = value),
                ),
                selectedAccount: account,
                onlyDiscrepancies: _onlyDiscrepancies,
                accounts: accounts,
                onSearchChanged: (_) => setState(() {}),
                onAccountChanged:
                    (value) => setState(() => _account = value ?? ''),
                onDiscrepancyChanged: (value) {
                  setState(() {
                    _onlyDiscrepancies = value;
                  });
                },
                onClear: () {
                  setState(() {
                    _search.clear();
                    _year = widget.defaultToLatestYear ? null : 0;
                    _month = 0;
                    _account = '';
                    _onlyDiscrepancies = false;
                  });
                },
              ),

              const SizedBox(height: 20),

              GridView.count(
                crossAxisCount:
                    isMobile
                        ? 1
                        : isTablet
                        ? 2
                        : 4,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                childAspectRatio: isMobile ? 4.1 : 2.35,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _KpiCard(
                    title: 'ماندهٔ ابتدای اولین دوره',
                    value: _money(totals.opening),
                    icon: Icons.account_balance_wallet_outlined,
                  ),
                  _KpiCard(
                    title: 'جمع بدهکار با ماندهٔ اول دوره',
                    value: _money(totals.debitWithOpening),
                    icon: Icons.arrow_downward_rounded,
                  ),
                  _KpiCard(
                    title: 'جمع بستانکار',
                    value: _money(totals.credit),
                    icon: Icons.arrow_upward_rounded,
                  ),
                  _KpiCard(
                    title: 'ماندهٔ پایان محاسبه‌شده',
                    value: _money(totals.closing),
                    icon: Icons.account_balance_outlined,
                  ),
                ],
              ),

              const SizedBox(height: 14),

              GridView.count(
                crossAxisCount:
                    isMobile
                        ? 1
                        : isTablet
                        ? 2
                        : 3,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                childAspectRatio: isMobile ? 4.1 : 2.35,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _KpiCard(
                    title: 'مانده دفتر',
                    value: _money(totals.closing),
                    icon: Icons.menu_book_outlined,
                  ),
                  _KpiCard(
                    title: 'مغایرت',
                    value: _money(totals.discrepancy),
                    icon: Icons.compare_arrows_rounded,
                  ),
                  _KpiCard(
                    title: 'تعداد موارد مغایرت',
                    value: _digits(
                      filteredRows
                          .where((row) => row.hasDiscrepancy)
                          .length
                          .toString(),
                    ),
                    icon: Icons.warning_amber_rounded,
                  ),
                ],
              ),

              const SizedBox(height: 24),

              _SectionTitle(
                title: 'گزارش حساب‌های بانکی',
                subtitle:
                    'مانده، گردش و مغایرت حساب‌های بانکی در دوره‌های مالی',
              ),

              const SizedBox(height: 12),

              if (filteredRows.isEmpty)
                const _EmptyReport()
              else
                for (final group in accountsWithTotals) ...[
                  _SectionTitle(
                    title: _accountLabel(group.rows.first),
                    subtitle:
                        'ماندهٔ ابتدا ${_money(group.totals.opening)} · '
                        'ماندهٔ پایان ${_money(group.totals.closing)}',
                  ),
                  const SizedBox(height: 8),
                  _ReportsTable(rows: group.rows),
                  const SizedBox(height: 16),
                ],
            ],
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  final int rowCount;

  const _Header({required this.rowCount});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final mobile = constraints.maxWidth < 650;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'گزارش‌های بانکی',
                    style: TextStyle(
                      fontSize: mobile ? 21 : 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    'بررسی گردش، مانده دفتر و مغایرت حساب‌های بانکی',
                    style: TextStyle(
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: .62),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
              ),
              child: Text(
                '${_digits(rowCount.toString())} رکورد',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _FilterPanel extends StatelessWidget {
  final TextEditingController search;
  final Widget dateFilters;
  final String selectedAccount;
  final bool onlyDiscrepancies;

  final Map<String, String> accounts;

  final ValueChanged<String> onSearchChanged;

  final ValueChanged<String?> onAccountChanged;

  final ValueChanged<bool> onDiscrepancyChanged;

  final VoidCallback onClear;

  const _FilterPanel({
    required this.search,
    required this.dateFilters,
    required this.selectedAccount,
    required this.onlyDiscrepancies,
    required this.accounts,
    required this.onSearchChanged,
    required this.onAccountChanged,
    required this.onDiscrepancyChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final mobile = constraints.maxWidth < 700;

            final children = [
              SizedBox(
                width: mobile ? double.infinity : 280,
                child: TextField(
                  controller: search,
                  onChanged: onSearchChanged,
                  decoration: const InputDecoration(
                    labelText: 'جستجو',
                    hintText: 'بانک، شماره حساب یا دوره',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              dateFilters,
              SizedBox(
                width: mobile ? double.infinity : 240,
                child: DropdownButtonFormField<String>(
                  key: ValueKey(selectedAccount),
                  isExpanded: true,
                  value: selectedAccount,
                  decoration: const InputDecoration(
                    labelText: 'حساب بانکی',
                    border: OutlineInputBorder(),
                  ),
                  items:
                      accounts.entries
                          .map(
                            (item) => DropdownMenuItem<String>(
                              value: item.key,
                              child: Text(
                                item.value,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                  onChanged: onAccountChanged,
                ),
              ),
              SizedBox(
                width: mobile ? double.infinity : 220,
                child: SwitchListTile(
                  value: onlyDiscrepancies,
                  onChanged: onDiscrepancyChanged,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  title: const Text('فقط دارای مغایرت'),
                  subtitle: const Text('نمایش موارد اختلاف'),
                ),
              ),
              OutlinedButton.icon(
                onPressed: onClear,
                icon: const Icon(Icons.clear_all),
                label: const Text('پاک کردن فیلتر'),
              ),
            ];

            if (mobile) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (int i = 0; i < children.length; i++) ...[
                    children[i],
                    if (i < children.length - 1) const SizedBox(height: 12),
                  ],
                ],
              );
            }

            return Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: children,
            );
          },
        ),
      ),
    );
  }
}

class _ReportsTable extends StatelessWidget {
  final List<AccountantBankingReportRow> rows;

  const _ReportsTable({required this.rows});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 54,
          dataRowMinHeight: 62,
          dataRowMaxHeight: 72,
          columnSpacing: 28,
          columns: const [
            DataColumn(label: Text('دوره')),
            DataColumn(label: Text('بانک')),
            DataColumn(label: Text('شماره حساب')),
            DataColumn(label: Text('ابتدای دوره')),
            DataColumn(label: Text('بدهکار')),
            DataColumn(label: Text('بستانکار')),
            DataColumn(label: Text('پایان دوره')),
            DataColumn(label: Text('مانده دفتر')),
            DataColumn(label: Text('مغایرت')),
          ],
          rows:
              rows.map((row) {
                final discrepancy = row.hasDiscrepancy;

                return DataRow(
                  color: WidgetStateProperty.resolveWith((states) {
                    if (discrepancy) {
                      return Theme.of(
                        context,
                      ).colorScheme.errorContainer.withValues(alpha: .25);
                    }
                    return null;
                  }),
                  cells: [
                    DataCell(
                      Text(
                        row.periodTitle,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    DataCell(Text(row.bankName)),
                    DataCell(
                      Text(row.accountNumber.isEmpty ? '—' : row.accountNumber),
                    ),
                    DataCell(Text(_money(row.openingBalance))),
                    DataCell(Text(_money(row.debitTurnover))),
                    DataCell(Text(_money(row.creditTurnover))),
                    DataCell(Text(_money(row.closingBalance))),
                    DataCell(Text(_money(row.ledgerBalance))),
                    DataCell(
                      discrepancy
                          ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 18,
                                color: Theme.of(context).colorScheme.error,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _money(row.discrepancy),
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          )
                          : Text(_money(row.discrepancy)),
                    ),
                  ],
                );
              }).toList(),
        ),
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;

  const _KpiCard({
    required this.title,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(radius: 23, child: Icon(icon)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: .62),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '$value ریال',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final String subtitle;

  const _SectionTitle({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 5),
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
    );
  }
}

class _EmptyReport extends StatelessWidget {
  const _EmptyReport();

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(45),
        child: Column(
          children: [
            Icon(
              Icons.assessment_outlined,
              size: 58,
              color: Colors.grey.shade500,
            ),
            const SizedBox(height: 14),
            const Text(
              'اطلاعاتی برای گزارش وجود ندارد.',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 7),
            Text(
              'پس از ثبت اطلاعات حساب‌های بانکی در دوره‌های مالی، گزارش در این بخش نمایش داده می‌شود.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;

  const _ErrorView({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Card(
          elevation: 0,
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  size: 58,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(height: 16),
                const Text(
                  'خطا در دریافت گزارش بانکی',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  error,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('تلاش مجدد'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _money(double value) {
  return _digits(formatAccountingAmount(value));
}

String _digits(String value) {
  return value
      .replaceAll('0', '۰')
      .replaceAll('1', '۱')
      .replaceAll('2', '۲')
      .replaceAll('3', '۳')
      .replaceAll('4', '۴')
      .replaceAll('5', '۵')
      .replaceAll('6', '۶')
      .replaceAll('7', '۷')
      .replaceAll('8', '۸')
      .replaceAll('9', '۹');
}

String _accountKey(AccountantBankingReportRow row) =>
    row.bankAccountId.isEmpty
        ? '${row.bankName}/${row.accountNumber}'
        : row.bankAccountId;

String _accountLabel(AccountantBankingReportRow row) =>
    row.accountNumber.isEmpty
        ? row.bankName
        : '${row.bankName} · ${row.accountNumber}';
