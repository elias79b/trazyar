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

String fiscalMonthName(int month) =>
    month >= 1 && month <= 12 ? _fiscalMonths[month - 1] : 'ماه $month';

String fiscalChartLabel(int year, int month) =>
    '${fiscalMonthName(month)} ${(year % 100).toString().padLeft(2, '0')}';
