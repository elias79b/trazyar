import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

class WorkbookRow {
  const WorkbookRow(this.number, this.cells);

  final int number;
  final Map<int, String> cells;
}

class WorkbookTable {
  const WorkbookTable(this.rows, {this.uses1904Dates = false});

  static const maxFileBytes = 2 * 1024 * 1024;
  static const maxRows = 200;
  static const _maxXmlBytes = 2 * 1024 * 1024;

  final List<WorkbookRow> rows;
  final bool uses1904Dates;

  factory WorkbookTable.read(Uint8List bytes) {
    if (bytes.length > maxFileBytes) {
      throw const FormatException('اندازه فایل باید حداکثر ۲ مگابایت باشد.');
    }
    try {
      return WorkbookTable._read(bytes);
    } on FormatException {
      rethrow;
    } on Object {
      throw const FormatException('ساختار فایل اکسل قابل خواندن نیست.');
    }
  }

  static WorkbookTable _read(Uint8List bytes) {
    final directory = ZipDirectory()..read(InputMemoryStream(bytes));
    if (directory.fileHeaders.length > 256 || directory.numberOfThisDisk != 0) {
      throw const FormatException('ساختار فایل اکسل پشتیبانی نمی‌شود.');
    }
    final files = <String, ZipFileHeader>{};
    for (final entry in directory.fileHeaders) {
      if (files.containsKey(entry.filename)) {
        throw const FormatException('مسیر تکراری در فایل اکسل وجود دارد.');
      }
      files[entry.filename] = entry;
    }

    XmlDocument readPart(String path, {bool optional = false}) {
      final entry = files[path];
      if (entry == null && optional) return XmlDocument();
      if (entry == null ||
          entry.file == null ||
          entry.uncompressedSize < 0 ||
          entry.uncompressedSize > _maxXmlBytes ||
          (entry.generalPurposeBitFlag & 1) != 0 ||
          (entry.compressionMethod != 0 && entry.compressionMethod != 8)) {
        throw const FormatException(
          'یک بخش فایل اکسل معتبر نیست یا حجم زیادی دارد.',
        );
      }
      final output = _LimitedOutput();
      final raw = entry.file!.getRawContent();
      if (entry.compressionMethod == 8) {
        Inflate.stream(InputMemoryStream(raw), output: output);
      } else {
        output.writeBytes(raw);
      }
      final contents = output.getBytes();
      if (contents.length != entry.uncompressedSize ||
          getCrc32(contents) != entry.crc32) {
        throw const FormatException('یک بخش فایل اکسل آسیب دیده است.');
      }
      final source = utf8.decode(contents);
      if (source.contains('<!DOCTYPE')) {
        throw const FormatException('ساختار XML اکسل پشتیبانی نمی‌شود.');
      }
      return XmlDocument.parse(source);
    }

    final workbook = readPart('xl/workbook.xml');
    final sheets = workbook.findAllElements('sheet').iterator;
    if (!sheets.moveNext()) {
      throw const FormatException('فایل اکسل شیت داده ندارد.');
    }
    final relationId = sheets.current.getAttribute(
      'id',
      namespace:
          'http://schemas.openxmlformats.org/officeDocument/2006/relationships',
    );
    if (relationId == null) {
      throw const FormatException('شناسه شیت اول اکسل معتبر نیست.');
    }
    final relationship = readPart('xl/_rels/workbook.xml.rels')
        .findAllElements('Relationship')
        .firstWhere((element) => element.getAttribute('Id') == relationId);
    final target = relationship.getAttribute('Target') ?? '';
    final path = target.startsWith('/') ? target.substring(1) : 'xl/$target';
    if (relationship.getAttribute('TargetMode') == 'External' ||
        !RegExp(r'^xl/worksheets/[a-zA-Z0-9_.-]+\.xml$').hasMatch(path)) {
      throw const FormatException('شیت اول اکسل پشتیبانی نمی‌شود.');
    }

    String readText(XmlElement cell) =>
        cell
            .findAllElements('t')
            .where((text) => text.parentElement?.name.local != 'rPh')
            .map((text) => text.innerText)
            .join();
    final shared =
        readPart(
          'xl/sharedStrings.xml',
          optional: true,
        ).findAllElements('si').map(readText).toList();
    final cellAddress = RegExp(r'^([A-Z]{1,3})([1-9]\d*)$');
    final rows = <WorkbookRow>[];
    var previousRow = 0;

    // فقط مقادیر شیت اول وارد می‌شوند. اجرای فرمول در زمان وارد کردن مجاز نیست.
    for (final row in readPart(path).findAllElements('row')) {
      final number =
          int.tryParse(row.getAttribute('r') ?? '') ?? (previousRow + 1);
      if (number <= previousRow) {
        throw const FormatException('ترتیب ردیف‌های شیت معتبر نیست.');
      }
      previousRow = number;
      final values = <int, String>{};
      for (final cell in row.findElements('c')) {
        final type = cell.getAttribute('t');
        if (cell.getElement('f') != null || type == 'e') {
          throw FormatException('ردیف $number شامل فرمول یا خطای اکسل است.');
        }
        final raw = cell.getElement('v')?.innerText ?? '';
        final value = switch (type) {
          's' => shared[int.parse(raw)],
          'inlineStr' => readText(cell),
          _ => raw,
        };
        if (value.trim().isEmpty) continue;
        if (value.length > 2000) {
          throw FormatException(
            'متن یک سلول در ردیف $number بیش از حد طولانی است.',
          );
        }
        final address = cellAddress.firstMatch(cell.getAttribute('r') ?? '');
        if (address == null || int.parse(address[2]!) != number) {
          throw FormatException('نشانی یک سلول در ردیف $number معتبر نیست.');
        }
        var index = 0;
        for (final letter in address[1]!.codeUnits) {
          index = index * 26 + letter - 64;
        }
        if (index > 60 || values.containsKey(index)) {
          throw FormatException('ستون‌های ردیف $number معتبر نیستند.');
        }
        values[index] = value.trim();
      }
      if (values.isNotEmpty) rows.add(WorkbookRow(number, values));
      if (rows.length > maxRows + 1) {
        throw const FormatException('هر فایل حداکثر ۲۰۰ ردیف داده دارد.');
      }
    }
    if (rows.length < 2) {
      throw const FormatException(
        'شیت اول باید عنوان ستون‌ها و دست‌کم یک ردیف داده داشته باشد.',
      );
    }
    final dateMode = workbook
        .findAllElements('workbookPr')
        .firstOrNull
        ?.getAttribute('date1904');
    return WorkbookTable(
      rows,
      uses1904Dates: dateMode == '1' || dateMode == 'true',
    );
  }
}

class _LimitedOutput extends OutputMemoryStream {
  void _check(int bytes) {
    if (length + bytes > WorkbookTable._maxXmlBytes) {
      throw const FormatException('حجم بخش بازشدهٔ اکسل بیش از سقف مجاز است.');
    }
  }

  @override
  void writeByte(int value) {
    _check(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _check(length ?? bytes.length);
    super.writeBytes(bytes, length: length);
  }

  @override
  void writeStream(InputStream stream) {
    _check(stream.length);
    super.writeStream(stream);
  }
}
