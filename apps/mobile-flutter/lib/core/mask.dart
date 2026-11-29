/// Hides long digit runs (card, account and phone numbers) in a bank message,
/// keeping the last four so the person still knows which one it was. Amounts
/// are short or carry commas and a decimal point, so they stay readable.
///
/// "A/c 123456789012 debited Rs 12,500.00" becomes "A/c ••••9012 debited Rs 12,500.00".
String maskSensitiveDigits(String text) {
  // 9 or more digits in a row, not part of a decimal such as 1234567890.50.
  return text.replaceAllMapped(RegExp(r'(?<![\d.])\d{9,}(?![\d]|\.\d)'), (m) {
    final run = m[0]!;
    return '••••${run.substring(run.length - 4)}';
  });
}
