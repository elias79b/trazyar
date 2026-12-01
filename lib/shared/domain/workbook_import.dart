import 'package:shamsi_date/shamsi_date.dart';

import 'workbook_table.dart';

typedef ImportValues = Map<String, Object?>;
typedef WorkbookCatalogItem = ({String id, String label, String? code});

class WorkbookImport {
  const WorkbookImport._(this.values, this.errors);

  final List<ImportValues> values;
  final List<String> errors;

  static const monthNames = [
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

  static List<String> financeHeaders(bool income) => [
    'سال مالی',
    'ماه گزارش',
    income ? 'نوع درآمد' : 'نوع هزینه',
    income ? 'سرفصل درآمد' : 'سرفصل هزینه',
    income ? 'مبلغ درآمد ماه (ریال)' : 'مبلغ هزینه ماه (ریال)',
    'توضیحات',
  ];

  static const personnelHeaders = [
    'نام',
    'نام خانوادگی',
    'کد ملی',
    'شماره شناسنامه',
    'نام پدر',
    'تاریخ تولد',
    'محل تولد',
    'وضعیت تأهل',
    'تعداد فرزندان',
    'شماره تلفن همراه',
    'کد کارپذیر / کد پرسنلی',
    'عنوان شغلی',
    'واحد سازمانی',
    'مرکز هزینه',
    'نوع همکاری',
    'تاریخ شروع همکاری',
    'وضعیت همکاری',
    'شرح وظایف',
    'وضعیت تضمین',
    'نوع تضمین',
    'مبلغ تضمین',
    'توضیحات تضمین',
  ];

  static const bankHeaders = [
    'بانک',
    'شماره/شناسه حساب',
    'مانده اول ماه',
    'گردش بدهکار',
    'گردش بستانکار',
    'مانده پایان ماه',
    'مانده دفاتر',
    'مغایرت',
  ];

  factory WorkbookImport.bank(
    WorkbookTable table, {
    required List<WorkbookCatalogItem> accounts,
  }) {
    final seen = <String>{};
    return _validate(
      table,
      fields: [
        for (final (index, label) in bankHeaders.indexed)
          [label, if (index == 1) 'شماره حساب'],
      ],
      requiredColumns: const {0, 1, 2, 3, 4, 5, 6},
      convert: (read) {
        final bankName = _normalize(_required(read(0), 'بانک'));
        final account = _catalog(read(1), [
          for (final account in accounts)
            if (_normalize(account.label) == bankName)
              (id: account.id, label: account.code ?? '', code: null),
        ], 'شماره حساب');
        const max = 4500000000000000;
        final opening = _integer(
          read(2),
          bankHeaders[2],
          max: max,
          signed: true,
        );
        final debit = _integer(read(3), bankHeaders[3], max: max);
        final credit = _integer(read(4), bankHeaders[4], max: max);
        final closing = _integer(
          read(5),
          bankHeaders[5],
          max: max,
          signed: true,
        );
        final ledger = _integer(
          read(6),
          bankHeaders[6],
          max: max,
          signed: true,
        );
        final discrepancy = closing - ledger;
        if (read(7).isNotEmpty &&
            _integer(read(7), bankHeaders[7], max: 2 * max, signed: true) !=
                discrepancy) {
          throw const FormatException(
            'مغایرت باید برابر مانده پایان ماه منهای مانده دفاتر باشد.',
          );
        }
        if (!seen.add(account)) {
          throw const FormatException('شماره حساب در همین فایل تکرار شده است.');
        }
        return {
          'account_id': account,
          'opening': opening,
          'debit': debit,
          'credit': credit,
          'closing': closing,
          'ledger': ledger,
          'discrepancy': discrepancy,
        };
      },
    );
  }

  factory WorkbookImport.finance(
    WorkbookTable table, {
    required bool income,
    required int year,
    required int month,
    required List<({WorkbookCatalogItem item, bool operational})> categories,
  }) {
    final headers = financeHeaders(income);
    final categoryMatches =
        categories.map((category) => category.item).toList();
    final byId = {
      for (final category in categories) category.item.id: category,
    };
    final seen = <String>{};

    return _validate(
      table,
      fields: [
        [headers[0], 'سال'],
        [headers[1], 'ماه'],
        [
          headers[2],
          income
              ? 'نوع درآمد عملیاتی/غیرعملیاتی'
              : 'نوع هزینه عملیاتی/غیرعملیاتی',
        ],
        [headers[3], 'کد سرفصل'],
        [headers[4], 'مبلغ (ریال)', 'مبلغ'],
        [headers[5], 'شرح'],
      ],
      requiredColumns: const {0, 1, 2, 3, 4},
      convert: (read) {
        final yearOfRow = int.tryParse(_normalize(read(0)));
        final monthText = _normalize(read(1));
        final monthOfRow =
            int.tryParse(monthText) ??
            (monthNames.indexWhere((name) => _normalize(name) == monthText) +
                1);
        if (yearOfRow != year || monthOfRow != month) {
          throw const FormatException(
            'سال یا ماه با دورهٔ انتخاب‌شده یکی نیست.',
          );
        }
        final type = switch (_normalize(read(2))) {
          'عملیاتی' || 'operational' => true,
          'غیرعملیاتی' || 'nonoperational' || 'non_operational' => false,
          _ =>
            throw const FormatException(
              'نوع سرفصل باید عملیاتی یا غیرعملیاتی باشد.',
            ),
        };
        final id = _catalog(read(3), categoryMatches, 'سرفصل');
        if (byId[id]!.operational != type) {
          throw const FormatException(
            'نوع سرفصل با دسته‌بندی ثبت‌شدهٔ شرکت یکی نیست.',
          );
        }
        final amount = _integer(read(4), 'مبلغ', max: 9007199254740991);
        if (!seen.add(id)) {
          throw const FormatException('سرفصل در همین فایل تکرار شده است.');
        }
        return {
          'category_id': id,
          'amount': amount,
          'description': _optional(read(5)),
        };
      },
    );
  }

  factory WorkbookImport.personnel(
    WorkbookTable table, {
    required Iterable<String> registeredCodes,
    required Iterable<String> registeredNationalIds,
    required List<WorkbookCatalogItem> costCenters,
  }) {
    final codes = registeredCodes.map(_normalize).toSet();
    final nationalIds = registeredNationalIds.map(_normalize).toSet();
    return _validate(
      table,
      fields: [
        for (final (index, title) in personnelHeaders.indexed)
          [
            title,
            if (index == 10) ...['کد پرسنلی', 'کد کارپذیر'],
            if (index == 9) 'موبایل',
          ],
      ],
      requiredColumns: const {0, 1, 2, 10},
      convert: (read) {
        final firstName = _required(read(0), 'نام');
        final lastName = _required(read(1), 'نام خانوادگی');
        final nationalId = _digits(read(2)).trim();
        final personnelCode = _required(_digits(read(10)), 'کد پرسنلی');
        final mobile = _digits(read(9)).trim();
        if (!RegExp(r'^\d{10}$').hasMatch(nationalId)) {
          throw const FormatException(
            'کد ملی باید ۱۰ رقم داشته باشد. صفر آغازین را در قالب متن وارد کنید.',
          );
        }
        if (mobile.isNotEmpty && !RegExp(r'^09\d{9}$').hasMatch(mobile)) {
          throw const FormatException(
            'شماره همراه باید ۱۱رقمی و با ۰۹ شروع شود.',
          );
        }
        final marital = switch (_normalize(read(7))) {
          '' => null,
          'مجرد' || 'single' => 'single',
          'متأهل' || 'متاهل' || 'married' => 'married',
          _ =>
            throw const FormatException('وضعیت تأهل باید مجرد یا متأهل باشد.'),
        };
        final status = switch (_normalize(read(16))) {
          '' || 'فعال' || 'active' => 'active',
          'غیرفعال' || 'inactive' => 'inactive',
          'ترککار' || 'پایانهمکاری' || 'terminated' => 'terminated',
          'تعلیق' || 'معلق' || 'suspended' => 'suspended',
          _ => throw const FormatException('وضعیت همکاری معتبر نیست.'),
        };
        final center = read(13);
        final values = <String, Object?>{
          'first_name': firstName,
          'last_name': lastName,
          'national_id': nationalId,
          'identity_number': _optional(_digits(read(3))),
          'father_name': _optional(read(4)),
          'birth_date': _date(read(5), 'تاریخ تولد', table.uses1904Dates),
          'birth_place': _optional(read(6)),
          'marital_status': marital,
          'child_count':
              read(8).isEmpty
                  ? null
                  : _integer(read(8), 'تعداد فرزندان', max: 99),
          'mobile': _optional(mobile),
          'personnel_code': personnelCode,
          'job_title': _optional(read(11)),
          'department': _optional(read(12)),
          'cost_center_id':
              center.isEmpty
                  ? null
                  : _catalog(center, costCenters, 'مرکز هزینه'),
          'employment_type': _optional(read(14)),
          'hire_date': _date(
            read(15),
            'تاریخ شروع همکاری',
            table.uses1904Dates,
          ),
          'status': status,
          'duties': _optional(read(17)),
          'guarantee_status': _optional(read(18)),
          'guarantee_type': _optional(read(19)),
          'guarantee_amount':
              read(20).isEmpty
                  ? null
                  : _integer(read(20), 'مبلغ تضمین', max: 9007199254740991),
          'guarantee_notes': _optional(read(21)),
        };
        if (codes.contains(_normalize(personnelCode)) ||
            nationalIds.contains(nationalId)) {
          throw const FormatException(
            'کد پرسنلی یا کد ملی قبلاً در شرکت یا همین فایل ثبت شده است.',
          );
        }
        codes.add(_normalize(personnelCode));
        nationalIds.add(nationalId);
        return values;
      },
    );
  }

  static WorkbookImport _validate(
    WorkbookTable table, {
    required List<List<String>> fields,
    required Set<int> requiredColumns,
    required ImportValues Function(String Function(int) read) convert,
  }) {
    final columns = <int, int>{};
    final errors = <String>[];
    final values = <ImportValues>[];
    final aliases = {
      for (final (index, names) in fields.indexed)
        for (final name in names) _normalize(name): index,
    };
    for (final header in table.rows.first.cells.entries) {
      final index = aliases[_normalize(header.value)];
      if (index == null) {
        errors.add('عنوان یکی از ستون‌های فایل با الگو هم‌خوانی ندارد.');
      } else if (columns.containsKey(index)) {
        errors.add('ستون «${fields[index].first}» تکرار شده است.');
      } else {
        columns[index] = header.key;
      }
    }
    for (final index in requiredColumns.difference(columns.keys.toSet())) {
      errors.add('ستون «${fields[index].first}» در فایل وجود ندارد.');
    }
    if (errors.isNotEmpty) return WorkbookImport._(values, errors);

    for (final row in table.rows.skip(1)) {
      if (row.cells.keys.any((index) => !columns.containsValue(index))) {
        errors.add(
          'ردیف ${row.number} — خانه‌ای خارج از ستون‌های عنوان‌دار داده دارد.',
        );
        continue;
      }
      try {
        values.add(convert((index) => row.cells[columns[index]] ?? ''));
      } on FormatException catch (error) {
        errors.add('ردیف ${row.number} — ${error.message}');
      }
    }
    return WorkbookImport._(values, errors);
  }

  static String _catalog(
    String raw,
    List<WorkbookCatalogItem> items,
    String label,
  ) {
    final key = _normalize(_required(raw, label));
    final candidates = items.where(
      (item) =>
          _normalize(item.label) == key ||
          (item.code != null && _normalize(item.code!) == key),
    );
    if (candidates.length != 1) {
      throw FormatException(
        '$label باید با یک نام یا کد یکتای فعال در شرکت مطابقت داشته باشد.',
      );
    }
    return candidates.first.id;
  }

  static String _digits(String value) => value.replaceAllMapped(
    RegExp('[۰-۹٠-٩]'),
    (match) => (match[0]!.codeUnitAt(0) % 16).toString(),
  );

  static String _normalize(String value) => _digits(value)
      .toLowerCase()
      .replaceAll('ي', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll(RegExp(r'[\s\u200c\u200e\u200f]'), '');

  static String _required(String value, String label) {
    if (value.isEmpty) throw FormatException('$label خالی است.');
    return value;
  }

  static String? _optional(String value) => value.isEmpty ? null : value;

  static int _integer(
    String raw,
    String label, {
    required int max,
    bool signed = false,
  }) {
    final value = _digits(raw).trim();
    final magnitude =
        signed && value.startsWith('-') ? value.substring(1) : value;
    final valid = RegExp(r'^(\d+|\d{1,3}([,٬]\d{3})+)$');
    final number =
        valid.hasMatch(magnitude)
            ? int.tryParse(value.replaceAll(RegExp('[,٬]'), ''))
            : null;
    if (number == null || number.abs() > max) {
      final range = signed ? 'عدد صحیح' : 'عدد صحیح نامنفی';
      throw FormatException('$label باید $range در محدودهٔ مجاز باشد.');
    }
    return number;
  }

  static String? _date(String raw, String label, bool uses1904) {
    if (raw.isEmpty) return null;
    final text = _digits(raw);
    final parts = RegExp(
      r'^(\d{4})[/-](\d{1,2})[/-](\d{1,2})$',
    ).firstMatch(text);
    try {
      if (parts != null) {
        final year = int.parse(parts[1]!);
        final month = int.parse(parts[2]!);
        final day = int.parse(parts[3]!);
        final date =
            year < 1700
                ? Jalali(year, month, day).toGregorian().toDateTime()
                : DateTime.utc(year, month, day);
        if (year >= 1700 && (date.month != month || date.day != day)) {
          throw const FormatException();
        }
        return date.toIso8601String().substring(0, 10);
      }
      final serial = int.tryParse(text);
      if (serial != null &&
          serial >= 0 &&
          serial <= 100000 &&
          (uses1904 || serial > 60)) {
        final epoch =
            uses1904 ? DateTime.utc(1904) : DateTime.utc(1899, 12, 30);
        return epoch
            .add(Duration(days: serial))
            .toIso8601String()
            .substring(0, 10);
      }
    } on Object {
      // خطای تاریخ‌های نامعتبر را با نام فیلد به کاربر نشان می‌دهیم.
    }
    throw FormatException(
      '$label معتبر نیست. تاریخ را به شکل سال/ماه/روز وارد کنید.',
    );
  }
}
