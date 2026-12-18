import 'package:flutter_test/flutter_test.dart';
import 'package:tarazyar/company_admin/income/application/company_admin_income_dashboard_provider.dart';

void main() {
  test('روند درآمد فقط دوره‌های تأییدشده و بسته‌شده را نمایش می‌دهد', () {
    final data = CompanyAdminIncomeDashboardData.build(
      companyId: 'company',
      years: const [
        {'id': 'year', 'year': 1405},
      ],
      categories: const [],
      periods: const [
        {'id': 'posted', 'year': 1405, 'month': 1, 'status': 'approved'},
        {'id': 'open', 'year': 1405, 'month': 2, 'status': 'open'},
        {
          'id': 'review',
          'year': 1405,
          'month': 3,
          'status': 'submitted_to_consultant',
        },
        {'id': 'closed', 'year': 1405, 'month': 4, 'status': 'closed'},
      ],
      recognitions: const [
        {'fiscal_period_id': 'posted', 'amount': 85},
        {'fiscal_period_id': 'open', 'amount': 1000},
        {'fiscal_period_id': 'review', 'amount': 2000},
        {'fiscal_period_id': 'closed', 'amount': 70},
      ],
      receivables: const [],
    );
    expect(data.totalIncome, 155);
    expect(data.monthlyTrend[0].amount, 85);
    expect(data.monthlyTrend[1].hasData, isFalse);
    expect(data.monthlyTrend[2].hasData, isFalse);
    expect(data.monthlyTrend[3].amount, 70);
    expect(data.recognizedMonthCount, 2);
  });

  test('روند مطالبات و وصولی فقط از دورهٔ مستقلِ تأییدشده خوانده می‌شود', () {
    final report = CompanyAdminIncomeDashboardData.build(
      companyId: 'company',
      years: const [
        {'id': 'income-year', 'year': 1405},
      ],
      categories: const [
        {
          'id': 'other',
          'name': 'سود بانکی',
          'category_type': 'non_operational',
        },
      ],
      periods: const [
        {'id': 'income-month', 'year': 1405, 'month': 2, 'status': 'approved'},
      ],
      recognitions: const [
        {'fiscal_period_id': 'income-month', 'amount': 700},
        {
          'fiscal_period_id': 'income-month',
          'amount': 200,
          'category_id': 'other',
        },
      ],
      receivablePeriods: const [
        {
          'id': 'receivable-month',
          'year': 1405,
          'month': 2,
          'status': 'closed',
        },
        {
          'id': 'receivable-pending',
          'year': 1405,
          'month': 3,
          'status': 'submitted_to_consultant',
        },
      ],
      receivables: const [
        {
          'fiscal_period_id': 'receivable-month',
          'amount': 250,
          'received_documents_amount': 60,
        },
        {
          'fiscal_period_id': 'income-month',
          'amount': 500,
          'received_documents_amount': 100,
        },
        {
          'fiscal_period_id': 'receivable-pending',
          'amount': 900,
          'received_documents_amount': 400,
        },
      ],
    );
    expect(report.totalReceivables, 250);
    expect(report.receivablesTrend[1].amount, 250);
    expect(report.receivablesTrend[1].secondaryAmount, 60);
    expect(report.receivablesTrend[1].remainingAmount, 190);
    expect(report.receivablesTrend[0].hasData, isFalse);
    expect(report.receivablesTrend[2].hasData, isFalse);
    expect(report.monthlyTrend[1].amount, 700);
    expect(report.monthlyTrend[1].secondaryAmount, 200);
  });
}
