import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarazyar/shared/domain/accounting_amount.dart';
import 'package:tarazyar/shared/presentation/widgets/rial_input.dart';

TextEditingValue _value(String text, [int? caret]) => TextEditingValue(
  text: text,
  selection: TextSelection.collapsed(offset: caret ?? text.length),
);

void main() {
  test('groups Persian and Arabic input while preserving decimals', () {
    const formatter = RialInputFormatter();
    final value = formatter.formatEditUpdate(_value(''), _value('۱۲٣۴۵٦٫۷۵'));
    expect(value.text, '123,456.75');
    expect(value.selection.baseOffset, value.text.length);
    expect(parseAccountingAmount(value.text), 123456.75);
    expect(formatAccountingAmount(-123456.75), '-123,456.75');
  });

  test('keeps the cursor near the edit after regrouping', () {
    const formatter = RialInputFormatter();
    final value = formatter.formatEditUpdate(
      _value('12,345', 2),
      _value('129,345', 3),
    );
    expect(value.text, '129,345');
    expect(value.selection.baseOffset, 3);
  });

  test(
    'supports decimal input and rejects excess precision in integer fields',
    () {
      const decimal = RialInputFormatter(signed: true);
      const integer = RialInputFormatter(decimalDigits: 0);
      expect(
        decimal.formatEditUpdate(_value(''), _value('−1234.')).text,
        '-1,234.',
      );
      expect(
        integer.formatEditUpdate(_value('1,234'), _value('1,234.5')).text,
        '1,234',
      );
      expect(RialEditingController(text: '4500000.25').text, '4,500,000.25');
    },
  );
}
