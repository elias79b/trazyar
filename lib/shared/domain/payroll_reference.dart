typedef ReferenceAmount = ({String cell, String label, num value});

abstract final class PayrollReference {
  // ترتیب عملیات و ارجاع سلول‌ها عین فایل «حقوق و دستمزد نهایی» است.
  static List<ReferenceAmount> monthly({
    required num dailyWage,
    required num dailySeniority,
    required int workDays,
    required num overtimeHours,
    required num nightHours,
    required num fridayHours,
    required int children,
    required int missionDays,
    required bool married,
    required int monthDays,
    required bool useDescriptions,
  }) {
    final base = dailyWage * workDays;
    final seniority = dailySeniority * workDays;
    final baseWithSeniority = base + seniority;
    final divisor = useDescriptions ? monthDays : 31;
    final food = 22000000 / divisor * workDays;
    final housing = 9000000 / divisor * workDays;
    final childAllowance = 3463656 * 3 * children / divisor * workDays;
    final marriage =
        useDescriptions && !married ? 0 : 5000000 / divisor * workDays;
    final hourly = (dailyWage + dailySeniority) / 7.33;
    final overtime = hourly * 1.4 * overtimeHours;
    final mission =
        (dailyWage + dailySeniority) *
        (useDescriptions ? missionDays : fridayHours);
    final night = hourly * .35 * nightHours;
    final friday = hourly * .4 * fridayHours;
    final basis = baseWithSeniority + food + housing;
    final insuranceBase = basis + marriage + overtime + night + friday;
    final taxBase =
        basis + childAllowance + marriage + overtime + night + friday;
    return [
      (cell: 'F11', label: 'حقوق پایه', value: base),
      (cell: 'F12', label: 'پایه سنوات تجمیعی', value: seniority),
      (cell: 'F13', label: 'حقوق پایه همراه سنوات', value: baseWithSeniority),
      (cell: 'F14', label: 'حق بن', value: food),
      (cell: 'F15', label: 'حق مسکن', value: housing),
      (cell: 'F16', label: 'حق اولاد', value: childAllowance),
      (cell: 'F17', label: 'حق تأهل', value: marriage),
      (cell: 'F18', label: 'اضافه‌کاری', value: overtime),
      (cell: 'F19', label: 'مأموریت', value: mission),
      (cell: 'F20', label: 'شب‌کاری', value: night),
      (cell: 'F21', label: 'جمعه‌کاری', value: friday),
      (cell: 'F22', label: 'حقوق و مزایای مشمول بیمه', value: insuranceBase),
      (cell: 'F23', label: 'حقوق و مزایای مشمول مالیات', value: taxBase),
      (cell: 'F24', label: 'مبلغ شناسایی در دفاتر', value: taxBase + mission),
      (cell: 'F25', label: '۷٪ سهم بیمه‌شده', value: insuranceBase * .07),
    ];
  }

  static List<ReferenceAmount> annual({
    required num dailyWage,
    required num dailySeniority,
    required int workDays,
    required int children,
    required num jobBenefits,
    required num unusedLeave,
    required num marriage,
    required num housing,
    required num food,
    required bool useDescriptions,
  }) {
    final base = (dailyWage + dailySeniority) * 30;
    final child = 3463656 * 3 * children;
    final order = child + marriage + housing + food;
    final annualRatio = workDays / 365;
    final bonusBasis = useDescriptions ? base + jobBenefits : base;
    return [
      (cell: 'D6', label: 'حقوق پایه همراه سنوات', value: base),
      (cell: 'E7', label: 'حق اولاد', value: child),
      (cell: 'D7', label: 'مزایای حکم', value: order),
      (
        cell: 'D10',
        label: 'سنوات پایان سال',
        value:
            useDescriptions
                ? (base + order + jobBenefits) * annualRatio
                : base + order + jobBenefits / 365 * workDays,
      ),
      (
        cell: 'D11',
        label: 'حداقل عیدی محاسبه‌شده',
        value: bonusBasis * 2 / 365 * workDays,
      ),
      (
        cell: 'D13',
        label: 'حداکثر عیدی محاسبه‌شده',
        value: bonusBasis * 3 / 365 * workDays,
      ),
      (
        cell: 'D15',
        label: 'بازخرید مرخصی',
        value: (base + order + jobBenefits) / 30 * unusedLeave,
      ),
    ];
  }

  static List<ReferenceAmount> settlement({
    required num dailyWage,
    required num dailySeniority,
    required int workDays,
    required int children,
    required num jobBenefits,
    required num unusedLeave,
    required num marriage,
    required num housing,
    required num food,
  }) {
    final base = dailyWage * 30;
    final seniority = dailySeniority * 30;
    final child = 5541850 * 3 * children;
    final original = base + seniority + food + housing + marriage + child;
    final finalOrder = original + jobBenefits;
    final bonusBasis = base + seniority + jobBenefits;
    return [
      (cell: 'K2', label: 'حقوق پایه حکم اولیه', value: base),
      (cell: 'K3', label: 'پایه سنوات حکم اولیه', value: seniority),
      (cell: 'K7', label: 'حق اولاد حکم اولیه', value: child),
      (cell: 'K8', label: 'ناخالص حکم اولیه', value: original),
      (cell: 'K18', label: 'حقوق پایه حکم نهایی', value: base),
      (cell: 'K19', label: 'پایه سنوات حکم نهایی', value: seniority),
      (cell: 'K23', label: 'حق اولاد حکم نهایی', value: child),
      (cell: 'K24', label: 'مزایای به تبع شغل', value: jobBenefits),
      (cell: 'K25', label: 'ناخالص حکم نهایی', value: finalOrder),
      (
        cell: 'D28',
        label: 'سنوات پایان خدمت',
        value: finalOrder / 365 * workDays,
      ),
      (
        cell: 'D29',
        label: 'حداقل عیدی محاسبه‌شده',
        value: bonusBasis * 2 / 365 * workDays,
      ),
      (cell: 'D30', label: 'حداقل عیدی مرجع شیت', value: 5541850 * 60),
      (
        cell: 'D31',
        label: 'حداکثر عیدی محاسبه‌شده',
        value: bonusBasis * 3 / 365 * workDays,
      ),
      (cell: 'D32', label: 'حداکثر عیدی مرجع شیت', value: 5541850 * 90),
      (
        cell: 'D33',
        label: 'بازخرید مرخصی',
        value: finalOrder / 30 * unusedLeave,
      ),
    ];
  }
}
