import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarazyar/shared/domain/workbook_import.dart';
import 'package:tarazyar/shared/domain/workbook_table.dart';

void main() {
  test('calculates ledger and discrepancy from decimal bank inputs', () {
    final workbook = _xlsx([
      WorkbookImport.bankHeaders,
      [
        'بانک آزمایشی',
        '۰۰۲۳',
        '۱۰٫۲۵',
        '100.50',
        '30.25',
        '60.75',
        '70',
        '-10',
      ],
    ]);
    final result = WorkbookImport.bank(
      WorkbookTable.read(workbook),
      accounts: const [(id: 'bank', label: 'بانک آزمایشی', code: '0023')],
    );
    expect(result.errors, isEmpty);
    expect(result.values.single['closing'], 60.75);
    expect(result.values.single['ledger'], 80.50);
    expect(result.values.single['discrepancy'], -19.75);
  });

  test(
    'reads XLSX text and validates finance values for the active period',
    () {
      final workbook = _xlsx([
        WorkbookImport.financeHeaders(true),
        ['۱۴۰۵', 'آذر', 'عملیاتی', 'OP-01', '۱٬۲۵۰٬۰۰۰', 'آزمایشی'],
      ]);

      final rows = _finance(WorkbookTable.read(workbook));
      expect(rows.errors, isEmpty);
      expect(rows.values.single, {
        'category_id': 'income-op',
        'amount': 1250000,
        'description': 'آزمایشی',
      });
    },
  );

  test('reports row positions for wrong periods and repeated categories', () {
    final workbook = _xlsx([
      WorkbookImport.financeHeaders(true),
      ['1405', '9', 'عملیاتی', 'مبيعات', '80'],
      ['1405', '8', 'عملیاتی', 'OP-01', '90'],
      ['1405', '9', 'عملیاتی', 'OP-01', '100'],
    ]);

    final result = _finance(WorkbookTable.read(workbook));
    expect(result.values.length, 1);
    expect(result.errors, [startsWith('ردیف 3'), startsWith('ردیف 4')]);
  });

  test('rejects formula cells even when a cached value is present', () {
    final workbook = _xlsx([
      ['عدد'],
      ['__FORMULA__'],
    ]);
    expect(() => WorkbookTable.read(workbook), throwsFormatException);
  });

  test(
    'keeps national ID zeros and converts personnel dates and cost center',
    () {
      final workbook = _xlsx([
        [
          'کد پرسنلی',
          'نام خانوادگی',
          'کد ملی',
          'نام',
          'تاریخ تولد',
          'مرکز هزینه',
          'وضعیت همکاری',
        ],
        [
          'TY1',
          'آزمایش',
          '۰۰۲۳۴۵۶۷۸۹',
          'نام',
          '۱۳۷۰/۰۱/۰۱',
          'C1',
          'پایان همکاری',
        ],
      ]);
      final result = WorkbookImport.personnel(
        WorkbookTable.read(workbook),
        registeredCodes: const [],
        registeredNationalIds: const [],
        costCenters: const [(id: 'center', label: 'مرکز آزمایشی', code: 'C1')],
      );
      expect(result.errors, isEmpty);
      expect(result.values.single['national_id'], '0023456789');
      expect(result.values.single['birth_date'], '1991-03-21');
      expect(result.values.single['cost_center_id'], 'center');
      expect(result.values.single['status'], 'terminated');
    },
  );
}

WorkbookImport _finance(WorkbookTable workbook) => WorkbookImport.finance(
  workbook,
  income: true,
  year: 1405,
  month: 9,
  categories: const [
    (
      item: (id: 'income-op', label: 'مبيعات', code: 'OP-01'),
      operational: true,
    ),
  ],
);

Uint8List _xlsx(List<List<String>> rows) {
  final workbook = Archive();
  void add(String path, String content) {
    final bytes = utf8.encode(content);
    workbook.addFile(ArchiveFile(path, bytes.length, bytes));
  }

  add(
    'xl/workbook.xml',
    '<workbook xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="Data" r:id="r1"/></sheets></workbook>',
  );
  add(
    'xl/_rels/workbook.xml.rels',
    '<Relationships><Relationship Id="r1" Target="worksheets/sheet1.xml"/></Relationships>',
  );
  final data = StringBuffer('<worksheet><sheetData>');
  for (final (row, cells) in rows.indexed) {
    data.write('<row r="${row + 1}">');
    for (final (column, value) in cells.indexed) {
      final address = '${String.fromCharCode(65 + column)}${row + 1}';
      if (value == '__FORMULA__') {
        data.write('<c r="$address"><f>1+1</f><v>2</v></c>');
      } else {
        data.write('<c r="$address" t="inlineStr"><is><t>$value</t></is></c>');
      }
    }
    data.write('</row>');
  }
  data.write('</sheetData></worksheet>');
  add('xl/worksheets/sheet1.xml', data.toString());
  return ZipEncoder().encodeBytes(workbook);
}
