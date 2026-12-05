import 'package:flutter_test/flutter_test.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:tarazyar/company_admin/income/application/company_admin_income_dashboard_provider.dart';

void main() {
  test(
    'از ثبت‌های تأییدشده برای همان ماه بدون شمارش دوباره استفاده می‌کند',
    () {
      final data = CompanyAdminIncomeDashboardData.build(
        companyId: 'company',
        years: const [
          {'id': 'year', 'year': 1405},
        ],
        categories: const [],
        records: [
          {
            'income_date': Jalali(1405, 1, 2).toDateTime().toIso8601String(),
            'amount': 100,
          },
          {
            'income_date': Jalali(1405, 2, 2).toDateTime().toIso8601String(),
            'amount': 70,
          },
        ],
        periods: const [
          {
            'id': 'posted',
            'year': 1405,
            'month': 1,
            'status': 'submitted_to_consultant',
          },
          {'id': 'open', 'year': 1405, 'month': 2, 'status': 'open'},
        ],
        recognitions: const [
          {'fiscal_period_id': 'posted', 'amount': 85},
          {'fiscal_period_id': 'open', 'amount': 1000},
        ],
        receivables: const [],
      );
      expect(data.totalIncome, 155);
      expect(data.monthlyTrend[0].amount, 85);
      expect(data.monthlyTrend[1].amount, 70);
      expect(data.recognizedMonthCount, 1);
    },
  );

  test('روند مطالبات از دورهٔ مستقل و به تفکیک حساب و اسناد محاسبه می‌شود', () {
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
      records: [
        {
          'income_date': Jalali(1405, 2, 1).toDateTime().toIso8601String(),
          'amount': 700,
        },
        {
          'income_date': Jalali(1405, 2, 2).toDateTime().toIso8601String(),
          'amount': 200,
          'category_id': 'other',
        },
      ],
      periods: const [
        {'id': 'income-month', 'fiscal_year_id': 'income-year', 'month': 2},
      ],
      recognitions: const [],
      receivablePeriods: const [
        {'id': 'receivable-month', 'year': 1405, 'month': 2},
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
      ],
    );
    expect(report.totalReceivables, 250);
    expect(report.receivablesTrend[1].amount, 250);
    expect(report.receivablesTrend[1].secondaryAmount, 60);
    expect(report.receivablesTrend[1].remainingAmount, 190);
    expect(report.receivablesTrend[0].hasData, isFalse);
    expect(report.monthlyTrend[1].amount, 700);
    expect(report.monthlyTrend[1].secondaryAmount, 200);
  });
}
