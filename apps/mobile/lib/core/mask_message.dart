/// Hides what must not leave the phone when the person shares the unmatched log: balances, long numbers (account,
/// card, phone, reference), the digits after a masked account ("XX1234") and one-time codes. The amount of the
/// payment and the wording stay, because the wording is what the parser has to learn. Pattern based, so the owner
/// reads a copy before sending it.
String maskMessage(String text) {
  var out = text;
  // Balances: "Avl Bal Rs 12,345.67", "balance of Rs 500", "balance in your account is INR 500".
  out = out.replaceAllMapped(
    RegExp(
      r'(avl\.?\s*bal(?:ance)?|available\s+bal(?:ance)?|a/c\s*bal(?:ance)?|bal(?:ance)?)'
      r'((?:\s+(?:in|of|your|the|a/c|account|is|now|as|on))*\s*[:\-]?\s*)'
      r'(?:rs\.?|inr|₹)?\s*-?[\d,]+(?:\.\d+)?',
      caseSensitive: false,
    ),
    (m) => '${m[1]}${m[2]}<hidden>',
  );
  // One-time codes and pins: "OTP for txn of INR 500 at X is 123456" first (the code follows "is"), then
  // "OTP 482913", "CVV 123", "PIN: 4455" (the digits right after the word).
  out = out.replaceAllMapped(
    RegExp(r'(otp|code|pin|cvv|password)\b([^\n]{0,80}?\b(?:is|are)\s+)\d{3,8}\b', caseSensitive: false),
    (m) => '${m[1]}${m[2]}<hidden>',
  );
  out = out.replaceAllMapped(
    RegExp(r'(otp|code|pin|cvv|password)\b([^\d]{0,12})\d{3,8}', caseSensitive: false),
    (m) => '${m[1]}${m[2]}<hidden>',
  );
  // Masked account or card tails: "XX1234", "x1234", "****1234", "ending 1234".
  out = out.replaceAllMapped(
    RegExp(r'(x{1,}|\*{2,}|•{2,}|ending(?:\s+with)?\s+|no\.?\s*)(\d{3,4})\b', caseSensitive: false),
    (m) => '${m[1]}••••',
  );
  // Long digit runs, also written with spaces or dashes: phone numbers, account and card numbers, references.
  out = out.replaceAll(RegExp(r'\d(?:[\s-]?\d){8,}'), '<number>');
  return out;
}
