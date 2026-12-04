import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';

/// نمایش مبلغ با جداکننده، همراه با حفظ مکان نشانگر در هنگام تایپ یا جای‌گذاری.
class RialInputFormatter extends TextInputFormatter {
  const RialInputFormatter({this.decimalDigits = 2, this.signed = false});

  final int decimalDigits;
  final bool signed;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!newValue.composing.isCollapsed) return newValue;

    final normalized = _normalize(newValue.text);
    final sign = signed ? '-?' : '';
    final fraction = decimalDigits == 0 ? '' : '(?:\\.\\d{0,$decimalDigits})?';
    if (!RegExp('^$sign\\d*$fraction\$').hasMatch(normalized)) {
      return oldValue;
    }

    final formatted = groupAccountingDigits(normalized);
    int cursor(int offset) {
      if (offset < 0) return formatted.length;
      final digits = _normalize(newValue.text.substring(0, offset)).length;
      if (offset == newValue.text.length) return formatted.length;
      var consumed = 0;
      for (var index = 0; index < formatted.length; index++) {
        if (consumed == digits) return index;
        if (formatted[index] != ',') consumed++;
      }
      return formatted.length;
    }

    return newValue.copyWith(
      text: formatted,
      selection: TextSelection(
        baseOffset: cursor(newValue.selection.baseOffset),
        extentOffset: cursor(newValue.selection.extentOffset),
      ),
      composing: TextRange.empty,
    );
  }
}

class RialEditingController extends TextEditingController {
  RialEditingController({String? text})
    : super(text: text == null ? null : groupRialInput(text));

  @override
  set text(String value) => super.text = groupRialInput(value);
}

String groupRialInput(String text) {
  final normalized = _normalize(text);
  return RegExp(r'^-?\d*(?:\.\d+)?$').hasMatch(normalized)
      ? groupAccountingDigits(normalized)
      : text;
}

String _normalize(String value) => value
    .replaceAllMapped(
      RegExp('[۰-۹٠-٩]'),
      (match) => (match[0]!.codeUnitAt(0) % 16).toString(),
    )
    .replaceAll(RegExp(r'[,٬\s\u200e\u200f]'), '')
    .replaceAll('٫', '.')
    .replaceAll('−', '-');
