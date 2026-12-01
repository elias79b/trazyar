import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import '../domain/workbook_table.dart';

Future<Uint8List?> pickWorkbook() async {
  final selection = Completer<web.File?>();
  final input =
      web.HTMLInputElement()
        ..type = 'file'
        ..accept = '.xlsx'
        ..style.display = 'none';
  input.addEventListener(
    'change',
    ((web.Event _) => selection.complete(input.files?.item(0))).toJS,
  );
  input.addEventListener(
    'cancel',
    ((web.Event _) => selection.complete(null)).toJS,
  );
  web.document.body?.append(input);
  try {
    input.click();
    final file = await selection.future;
    if (file == null) return null;
    if (file.size > WorkbookTable.maxFileBytes) {
      throw const FormatException('اندازه فایل باید حداکثر ۲ مگابایت باشد.');
    }
    return (await file.arrayBuffer().toDart).toDart.asUint8List();
  } finally {
    input.remove();
  }
}
