const _fiscalMonths = [
  'فروردین',
  'اردیبهشت',
  'خرداد',
  'تیر',
  'مرداد',
  'شهریور',
  'مهر',
  'آبان',
  'آذر',
  'دی',
  'بهمن',
  'اسفند',
];

String fiscalChartLabel(int year, int month) {
  final title =
      month >= 1 && month <= 12 ? _fiscalMonths[month - 1] : 'ماه $month';
  return '$title ${(year % 100).toString().padLeft(2, '0')}';
}
