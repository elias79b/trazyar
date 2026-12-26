import 'package:tarazyar/shared/domain/accounting_amount.dart';

mixin PayrollAmounts {
  double get baseSalary;
  double get senioritySalary;
  double get mealAllowance;
  double get housingAllowance;
  double get maritalAllowance;
  double get overtimeAmount;
  double get missionAllowance;
  double get performanceBonus;
  double get productionIncreaseBonus;
  double get monthlySeniorityBenefit;
  double get monthlyEndServiceBonus;
  double get missionTravelCost;
  double get employerInsurance;
  double get unemploymentInsurance;

  double get regularBenefits =>
      senioritySalary + mealAllowance + housingAllowance + maritalAllowance;
  double get totalAllowances =>
      regularBenefits +
      overtimeAmount +
      missionAllowance +
      performanceBonus +
      productionIncreaseBonus;
  double get totalPersonnelCosts =>
      monthlySeniorityBenefit + monthlyEndServiceBonus + missionTravelCost;
  double get totalEmployerCosts => employerInsurance + unemploymentInsurance;

  // ناخالص پیش از کسورات است. ذخایر، ایاب‌وذهاب و بیمه جدا گزارش می‌شوند.
  double get grossPay => baseSalary + totalAllowances;
  double get totalPayrollCost =>
      grossPay + totalPersonnelCosts + totalEmployerCosts;

  List<(String, num)> get itemizedCosts => [
    ('حقوق پایه', baseSalary),
    ('پایه سنوات', senioritySalary),
    ('حق خواربار', mealAllowance),
    ('حق مسکن', housingAllowance),
    ('حق تأهل', maritalAllowance),
    ('اضافه‌کاری', overtimeAmount),
    ('فوق‌العاده مأموریت', missionAllowance),
    ('پاداش عملکرد', performanceBonus),
    ('پاداش افزایش تولید', productionIncreaseBonus),
    ('ذخیره سنوات', monthlySeniorityBenefit),
    ('ذخیره عیدی', monthlyEndServiceBonus),
    ('ایاب‌وذهاب مأموریت', missionTravelCost),
    ('بیمه سهم کارفرما', employerInsurance),
    ('بیمه بیکاری', unemploymentInsurance),
  ];

  List<(String, num)> get breakdown => [
    ...itemizedCosts,
    ('ناخالص پرداختی', grossPay),
    ('کل هزینه مرکز', totalPayrollCost),
  ];
}

List<(String, num)> individualPayrollCostItems({
  required num gross,
  required num base,
  required num overtime,
  required num bonus,
  required num allowance,
  required num insurance,
}) => [
  ('حقوق پایه', base),
  ('اضافه‌کاری', overtime),
  ('پاداش عملکرد', bonus),
  ('سایر مزایا', allowance),
  ('سایر اجزای ناخالص', gross - base - overtime - bonus - allowance),
  ('بیمه سهم کارفرما', insurance),
];

Map<String, double> sumPayrollCosts(Iterable<(String, num)> items) {
  final cents = <String, int>{};
  for (final (label, amount) in items) {
    final value = accountingCents(amount);
    cents.update(label, (total) => total + value, ifAbsent: () => value);
  }
  return {
    for (final entry in cents.entries)
      if (entry.value != 0) entry.key: entry.value / 100,
  };
}
