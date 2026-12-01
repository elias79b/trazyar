import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

Future<Uint8List?> pickWorkbook() async {
  if (defaultTargetPlatform != TargetPlatform.android) {
    throw const FormatException(
      'انتخاب فایل اکسل در این نسخه پشتیبانی نمی‌شود.',
    );
  }
  try {
    return await const MethodChannel(
      'tarazyar/workbook',
    ).invokeMethod<Uint8List>('pick');
  } on PlatformException catch (error) {
    throw FormatException(
      error.code == 'size'
          ? 'اندازه فایل باید حداکثر ۲ مگابایت باشد.'
          : 'باز کردن فایل اکسل ممکن نبود.',
    );
  }
}
