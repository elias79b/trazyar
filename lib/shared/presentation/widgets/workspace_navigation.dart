import 'package:flutter/material.dart';

class WorkspaceLink {
  const WorkspaceLink(
    this.label,
    this.icon,
    this.path, {
    this.children = const [],
  });

  final String label;
  final IconData icon;
  final String path;
  final List<WorkspaceLink> children;

  bool matches(String location) =>
      location == path ||
      (children.isNotEmpty && location.startsWith('$path/')) ||
      children.any((child) => child.matches(location));
}

class WorkspaceNavigation {
  const WorkspaceNavigation(this.label, this.home, this.links);

  final String label;
  final String home;
  final List<WorkspaceLink> links;

  static const owner = WorkspaceNavigation('مالک سامانه', '/owner', [
    WorkspaceLink('داشبورد مدیریت', Icons.space_dashboard_outlined, '/owner'),
    WorkspaceLink('شرکت‌ها', Icons.apartment_outlined, '/owner/companies'),
    WorkspaceLink('کاربران', Icons.group_outlined, '/owner/users'),
    WorkspaceLink('گزارش‌ها', Icons.assessment_outlined, '/owner/reports'),
    WorkspaceLink(
      'تنظیمات سامانه',
      Icons.admin_panel_settings_outlined,
      '/owner/settings',
    ),
  ]);

  static const consultant = WorkspaceNavigation('مشاور', '/consultant', [
    WorkspaceLink(
      'داشبورد مشاور',
      Icons.space_dashboard_outlined,
      '/consultant',
    ),
    WorkspaceLink(
      'شرکت‌های من',
      Icons.apartment_outlined,
      '/consultant/companies',
    ),
    WorkspaceLink(
      'محاسبه طبق اکسل',
      Icons.calculate_outlined,
      '/payroll-calculator',
    ),
  ]);

  static final accountant = _financial('حسابدار', '/accountant');
  static final companyAdmin = _financial('مدیر شرکت', '/company-admin');

  static const observer = WorkspaceNavigation('ناظر', '/observer', [
    WorkspaceLink('گزارش‌های شرکت', Icons.assessment_outlined, '/observer'),
  ]);

  static const reviewer = WorkspaceNavigation('کارشناس مؤسسه', '/reviewer', [
    WorkspaceLink('صف بررسی دوره‌ها', Icons.fact_check_outlined, '/reviewer'),
  ]);

  static const hr = WorkspaceNavigation('منابع انسانی', '/hr', [
    WorkspaceLink('منابع انسانی', Icons.space_dashboard_outlined, '/hr'),
    WorkspaceLink('کارکنان', Icons.badge_outlined, '/hr/employees'),
    WorkspaceLink('قراردادها', Icons.description_outlined, '/hr/contracts'),
    WorkspaceLink(
      'ورود و خروج',
      Icons.edit_calendar_outlined,
      '/hr/attendance',
    ),
    WorkspaceLink('دوره‌های حقوق', Icons.payments_outlined, '/hr/periods'),
    WorkspaceLink(
      'محاسبه طبق اکسل',
      Icons.calculate_outlined,
      '/payroll-calculator',
    ),
  ]);

  static WorkspaceNavigation? forRole(String role) => switch (role) {
    'owner' => owner,
    'consultant' => consultant,
    'accountant' => accountant,
    'company_admin' => companyAdmin,
    'observer' => observer,
    'hr' => hr,
    'institution_reviewer' => reviewer,
    _ => null,
  };

  static WorkspaceNavigation _financial(String label, String home) {
    final admin = home == '/company-admin';
    final banking = '$home/banking';
    final payroll = '$home/payroll';
    final income = '$home/income';
    final expense = '$home/${admin ? 'expense' : 'expenses'}';
    return WorkspaceNavigation(label, home, [
      WorkspaceLink('داشبورد $label', Icons.space_dashboard_outlined, home),
      WorkspaceLink(
        'نقد و بانک',
        Icons.account_balance_outlined,
        banking,
        children: [
          WorkspaceLink('نمای کلی', Icons.dashboard_outlined, banking),
          WorkspaceLink(
            'حساب‌های بانکی',
            Icons.account_balance_outlined,
            '$banking/accounts',
          ),
          WorkspaceLink(
            'صندوق‌ها',
            Icons.point_of_sale_outlined,
            '$banking/cash-boxes',
          ),
          WorkspaceLink('تنخواه', Icons.wallet_outlined, '$banking/petty-cash'),
          WorkspaceLink(
            'تسهیلات',
            Icons.request_quote_outlined,
            '$banking/loans',
          ),
          WorkspaceLink(
            'چک‌های دریافتی',
            Icons.call_received_outlined,
            '$banking/received-checks',
          ),
          WorkspaceLink(
            'چک‌های پرداختی',
            Icons.call_made_outlined,
            '$banking/paid-checks',
          ),
          WorkspaceLink(
            'دوره‌های مالی',
            Icons.calendar_month_outlined,
            '$banking/fiscal-periods',
          ),
          WorkspaceLink(
            'گزارش‌ها',
            Icons.assessment_outlined,
            '$banking/reports',
          ),
        ],
      ),
      WorkspaceLink(
        'حقوق و دستمزد',
        Icons.groups_outlined,
        payroll,
        children: [
          WorkspaceLink('نمای کلی', Icons.dashboard_outlined, payroll),
          WorkspaceLink('کارکنان', Icons.badge_outlined, '$payroll/employees'),
          WorkspaceLink(
            'قراردادها',
            Icons.description_outlined,
            '$payroll/contracts',
          ),
          WorkspaceLink(
            'دوره‌های حقوق',
            Icons.calendar_month_outlined,
            '$payroll/periods',
          ),
          WorkspaceLink(
            'مراکز هزینه',
            Icons.account_tree_outlined,
            '$payroll/cost-centers',
          ),
          if (admin)
            WorkspaceLink(
              'گزارش‌ها',
              Icons.assessment_outlined,
              '$payroll/reports',
            ),
          WorkspaceLink(
            'محاسبه طبق اکسل',
            Icons.calculate_outlined,
            '/payroll-calculator',
          ),
        ],
      ),
      WorkspaceLink(
        'درآمد',
        Icons.bar_chart_outlined,
        income,
        children: [
          WorkspaceLink('نمای کلی', Icons.dashboard_outlined, income),
          WorkspaceLink(
            'دوره‌های مالی',
            Icons.calendar_month_outlined,
            '$income/periods',
          ),
          WorkspaceLink(
            'دسته‌بندی‌ها',
            Icons.category_outlined,
            '$income/categories',
          ),
          WorkspaceLink(
            'شناسایی درآمد',
            Icons.add_chart_outlined,
            '$income/${admin ? 'recognitions' : 'recognition'}',
          ),
          WorkspaceLink(
            'حساب‌های دریافتنی',
            Icons.receipt_long_outlined,
            '$income/receivables',
          ),
          WorkspaceLink(
            'گزارش‌ها',
            Icons.assessment_outlined,
            '$income/reports',
          ),
        ],
      ),
      WorkspaceLink(
        'هزینه',
        Icons.stacked_bar_chart_outlined,
        expense,
        children: [
          WorkspaceLink('نمای کلی', Icons.dashboard_outlined, expense),
          WorkspaceLink(
            'دوره‌های مالی',
            Icons.calendar_month_outlined,
            '$expense/periods',
          ),
          WorkspaceLink(
            'دسته‌بندی‌ها',
            Icons.category_outlined,
            '$expense/categories',
          ),
          if (admin)
            WorkspaceLink(
              'شناسایی هزینه',
              Icons.add_chart_outlined,
              '$expense/recognitions',
            ),
          WorkspaceLink(
            'حساب‌های پرداختنی',
            Icons.receipt_long_outlined,
            admin ? '$home/expenses/payables' : '$expense/payables/periods',
          ),
          WorkspaceLink(
            'گزارش‌ها',
            Icons.assessment_outlined,
            '$home/expenses/reports',
          ),
        ],
      ),
    ]);
  }

  String? labelFor(String location) {
    for (final section in links) {
      for (final child in section.children) {
        if (child.path == location) return child.label;
      }
      if (section.matches(location)) return section.label;
    }
    return null;
  }
}
