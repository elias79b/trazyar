import 'package:flutter_test/flutter_test.dart';
import 'package:tarazyar/shared/domain/payroll_reference.dart';

void main() {
  test('۱۵ فرمول ماهانه با مقدار ذخیره‌شده در اکسل یکسان است', () {
    final results = PayrollReference.monthly(
      dailyWage: 3463656,
      dailySeniority: 94000,
      workDays: 15,
      overtimeHours: 50,
      nightHours: 1,
      fridayHours: 1,
      children: 1,
      missionDays: 1,
      married: true,
      monthDays: 31,
      useDescriptions: false,
    );
    _expectCells(results, const {
      'F11': 51954840,
      'F12': 1410000,
      'F13': 53364840,
      'F14': 10645161.29032258,
      'F15': 4354838.709677419,
      'F16': 5027887.741935484,
      'F17': 2419354.838709677,
      'F18': 33974886.766712144,
      'F19': 3557656,
      'F20': 169874.4338335607,
      'F21': 194142.21009549795,
      'F22': 105123098.24935088,
      'F23': 110150985.99128637,
      'F24': 113708641.99128637,
      'F25': 7358616.877454562,
    });
  });

  test('۷ فرمول مزایای پایان سال با اکسل یکسان است', () {
    final results = PayrollReference.annual(
      dailyWage: 3463656,
      dailySeniority: 94000,
      workDays: 365,
      children: 1,
      jobBenefits: 0,
      unusedLeave: 9,
      marriage: 5000000,
      housing: 9000000,
      food: 22000000,
      useDescriptions: false,
    );
    _expectCells(results, const {
      'D6': 106729680,
      'D7': 46390968,
      'E7': 10390968,
      'D10': 153120648,
      'D11': 213459360.00000003,
      'D13': 320189040,
      'D15': 45936194.4,
    });
  });

  test('۱۵ فرمول حکم و پایان خدمت با اکسل یکسان است', () {
    final results = PayrollReference.settlement(
      dailyWage: 5541850,
      dailySeniority: 0,
      workDays: 365,
      children: 1,
      jobBenefits: 0,
      unusedLeave: 8,
      marriage: 5000000,
      housing: 30000000,
      food: 22000000,
    );
    _expectCells(results, const {
      'K2': 166255500,
      'K3': 0,
      'K7': 16625550,
      'K8': 239881050,
      'K18': 166255500,
      'K19': 0,
      'K23': 16625550,
      'K24': 0,
      'K25': 239881050,
      'D28': 239881050,
      'D29': 332511000,
      'D30': 332511000,
      'D31': 498766500,
      'D32': 498766500,
      'D33': 63968280,
    });
  });

  test('توضیح ردیف مأموریت و شرط تأهل مستقل از فرمول سلول‌اند', () {
    final results = PayrollReference.monthly(
      dailyWage: 3463656,
      dailySeniority: 94000,
      workDays: 14,
      overtimeHours: 0,
      nightHours: 0,
      fridayHours: 4,
      children: 0,
      missionDays: 2,
      married: false,
      monthDays: 29,
      useDescriptions: true,
    );
    final cells = {for (final row in results) row.cell: row.value};
    expect(cells['F17'], 0);
    expect(cells['F19'], 7115312);
  });
}

void _expectCells(List<ReferenceAmount> results, Map<String, num> expected) {
  final values = {for (final row in results) row.cell: row.value};
  expect(values.keys, unorderedEquals(expected.keys));
  for (final entry in expected.entries) {
    expect(values[entry.key], closeTo(entry.value, .00001), reason: entry.key);
  }
}
