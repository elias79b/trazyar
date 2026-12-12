import 'package:flutter_test/flutter_test.dart';
import 'package:tarazyar/accountant/payroll/application/accountant_payroll_dashboard_provider.dart';

void main() {
  test('حقوق قطعی از ثبت واحدی یا سابقهٔ فردی همان دوره خوانده می‌شود', () {
    final data = AccountantPayrollDashboardData.fromRows(
      periods: [
        {
          'id': 'unit',
          'period_year': 1405,
          'period_month': 1,
          'status': 'consultant_approved',
        },
        {
          'id': 'legacy',
          'period_year': 1405,
          'period_month': 1,
          'status': 'paid',
        },
        {
          'id': 'draft',
          'period_year': 1405,
          'period_month': 2,
          'status': 'draft',
        },
      ],
      units: [
        {
          'payroll_period_id': 'unit',
          'cost_center_id': 'operations',
          'employee_count': 3,
          'base_salary': 1000,
          'meal_allowance': 80,
          'overtime_amount': 120,
          'employer_insurance': 240,
          'unemployment_insurance': 36,
          'monthly_end_service_bonus': 90,
          'mission_travel_cost': 90,
          'net_paid_amount': 1100,
        },
      ],
      individuals: [
        {
          'payroll_period_id': 'unit',
          'gross_salary': 20000,
          'net_salary': 19000,
        },
        {
          'payroll_period_id': 'legacy',
          'employee_id': 'older',
          'gross_salary': 800,
          'net_salary': 720,
          'employer_insurance': 184,
        },
        {'payroll_period_id': 'draft', 'gross_salary': 30000},
      ],
      centers: [
        {'id': 'operations', 'name': 'عملیات'},
      ],
      employees: [
        {'id': 'older', 'department': 'اداری', 'status': 'active'},
      ],
    );

    final month = data.months.single;
    expect(month.month, 1);
    expect(month.employeeCount, 4);
    expect(month.entries.map((entry) => entry.unit), ['عملیات', 'اداری']);
    expect(month.gross, 2000);
    expect(month.net, 1820);
    expect(month.employerInsurance, 424);
    expect(month.unemploymentInsurance, 36);
    expect(month.expenseAmount, 2460);
    expect(data.activeEmployees, 1);
  });
}
