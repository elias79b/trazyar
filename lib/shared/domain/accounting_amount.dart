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
  if (!RegExp(r'^-?(?:(?:\d+|\d{1,3}(?:,\d{3})+)(?:\.\d{0,2})?|\.\d{1,2})$')
      .hasMatch(normalized)) {
    return null;
  }
  final amount = double.tryParse(normalized.replaceAll(',', ''));
  return amount != null && amount.isFinite && amount.abs() <= 45000000000000
      ? amount
      : null;
}

int accountingCents(num amount) => (amount * 100).round();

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
