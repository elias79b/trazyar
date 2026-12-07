// مبلغ تا دو رقم اعشار و با ارقام فارسی، عربی یا لاتین پذیرفته می‌شود.
double? parseAccountingAmount(String input) {
  final normalized =
      input
          .replaceAllMapped(
            RegExp('[۰-۹٠-٩]'),
            (match) => (match[0]!.codeUnitAt(0) % 16).toString(),
          )
          .replaceAll('٫', '.')
          .replaceAll('−', '-')
          .replaceAll('٬', ',')
          .trim();
  if (!RegExp(
    r'^-?(?:(?:\d+|\d{1,3}(?:,\d{3})+)(?:\.\d{0,2})?|\.\d{1,2})$',
  ).hasMatch(normalized)) {
    return null;
  }
  final amount = double.tryParse(normalized.replaceAll(',', ''));
  return amount != null && amount.isFinite && amount.abs() <= 45000000000000
      ? amount
      : null;
}

int accountingCents(num amount) => (amount * 100).round();

double bankDebitTotal(num opening, num debit) =>
    bankLedgerBalance(opening, debit, 0);

double bankLedgerBalance(num opening, num debit, num credit) =>
    (accountingCents(opening) +
        accountingCents(debit) -
        accountingCents(credit)) /
    100;

double bankDiscrepancy(num statementClosing, num ledger) =>
    (accountingCents(statementClosing) - accountingCents(ledger)) / 100;

String accountingAmountText(num amount) {
  final fixed = amount.toStringAsFixed(2);
  return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
}

String formatAccountingAmount(num amount) =>
    groupAccountingDigits(accountingAmountText(amount));

// بخش اعشار دست‌نخورده می‌ماند. این تابع در نمایش و تایپ مبلغ مشترک است.
String groupAccountingDigits(String number) {
  final sign = number.startsWith('-') ? '-' : '';
  final unsigned = number.substring(sign.length);
  final separator = unsigned.indexOf('.');
  final integral = separator < 0 ? unsigned : unsigned.substring(0, separator);
  final result = StringBuffer(sign);
  for (var index = 0; index < integral.length; index++) {
    if (index > 0 && (integral.length - index) % 3 == 0) result.write(',');
    result.write(integral[index]);
  }
  if (separator >= 0) result.write(unsigned.substring(separator));
  return result.toString();
}
