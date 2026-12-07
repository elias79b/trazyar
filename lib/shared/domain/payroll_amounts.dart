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

  List<(String, num)> get breakdown => [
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
    ('ناخالص پرداختی', grossPay),
    ('کل هزینه مرکز', totalPayrollCost),
  ];
}
