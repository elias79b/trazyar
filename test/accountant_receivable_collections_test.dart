import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarazyar/accountant/income/application/accountant_income_receivables_provider.dart';
import 'package:tarazyar/accountant/income/presentation/pages/accountant_income_receivables_page.dart';

Map<String, dynamic> row(
  int year,
  int month,
  num amount,
  num collected, {
  bool manual = false,
  bool carried = false,
}) => {
  'income_receivable_fiscal_periods': {'year': year, 'month': month},
  'amount': amount,
  'received_documents_amount': collected,
  'is_manual_opening_balance': manual,
  'carried_from_id': carried ? 'prior' : null,
};

void main() {
  testWidgets('فرم وصولی فقط مبلغ وصولی را می‌گیرد', (tester) async {
    const period = AccountantIncomeReceivablePeriod(
      id: 'period',
      fiscalYearId: 'year',
      companyId: 'company',
      year: 1405,
      month: 3,
      title: 'خرداد',
      status: 'open',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountantIncomeReceivablesProvider(period.id).overrideWith(
            (ref) async => const AccountantIncomeReceivablesData(
              period: period,
              receivables: [],
              totals: (opening: 120, claims: 0, collections: 0, closing: 120),
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: AccountantIncomeReceivablesPage(periodId: 'period'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('ثبت وصولی'));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    expect(
      find.descendant(of: dialog, matching: find.byType(TextFormField)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('مبلغ وصولی')),
      findsOneWidget,
    );
  });

  test('وصولی مستقل از ماندهٔ قبلی و مطالبات جاری کم می‌شود', () {
    final totals = receivablePeriodTotals(
      [
        row(1404, 12, 100.25, 30),
        row(1405, 1, 70.25, 0, carried: true),
        row(1405, 1, 20, 2),
        row(1405, 1, 0, 40.5),
        row(1405, 2, 0, 10),
      ],
      year: 1405,
      month: 1,
    );
    expect(totals, (
      opening: 70.25,
      claims: 20.0,
      collections: 42.5,
      closing: 47.75,
    ));
  });

  test('ماندهٔ دستی و دورهٔ فقط وصولی در گردش مانده لحاظ می‌شوند', () {
    final totals = receivablePeriodTotals(
      [
        row(1404, 12, 100, 25),
        row(1405, 1, 80, 0, manual: true),
        row(1405, 3, 0, 90),
      ],
      year: 1405,
      month: 3,
    );
    expect(totals, (
      opening: 80.0,
      claims: 0.0,
      collections: 90.0,
      closing: -10.0,
    ));
  });
}
