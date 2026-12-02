// کدهای قدیمی حقوق برای نمایش سوابق حفظ شده‌اند.
bool isPayrollExpenseCategory(String? code, String name) {
  if (const {'OP-PAYROLL', 'OP-012'}.contains(code?.trim().toUpperCase())) {
    return true;
  }
  final normalized = name.replaceAll('‌', ' ').trim();
  return normalized == 'حقوق' ||
      RegExp(
        r'حقوق\s+و\s+(مزایا|دستمزد)|دستمزد|حقوق\s+کارکنان',
      ).hasMatch(normalized);
}
