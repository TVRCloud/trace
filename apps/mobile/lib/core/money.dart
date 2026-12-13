import 'package:intl/intl.dart';

/// All amounts on the wire are integer paise. These helpers never go
/// through floating point for the value itself.
final NumberFormat _inr = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);
final NumberFormat _group = NumberFormat.decimalPattern('en_IN');

/// The user's base currency, which every plain amount in the app is in. INR
/// until the server says otherwise (`GET /currencies`); the app remembers it
/// so the first frame is right on the next launch. Plain amounts are always
/// two-digit ("paise"), so a base of USD reads "$1,250.50".
String _baseCode = 'INR';

String get baseCurrencyCode => _baseCode;

void useBaseCurrency(String code) {
  final upper = code.trim().toUpperCase();
  if (upper.length == 3) _baseCode = upper;
}

/// A sentence with the base currency's sign read out for TalkBack: "₹5,000" becomes "rupees 5,000" (for
/// another base, "USD $5,000" style: the code, then the figure).
String speakBaseSign(String text) => text.replaceAll(
  currencySymbol(_baseCode),
  _baseCode == 'INR' ? 'rupees ' : '$_baseCode ',
);

/// The base currency in words for spoken text: "rupees", or the code ("USD") on another base.
String baseCurrencyWord() => _baseCode == 'INR' ? 'rupees' : _baseCode;

/// Digit grouping for a whole number in the base currency's style: lakhs (1,00,000) for rupees, thousands
/// (100,000) otherwise.
String groupWhole(num n) =>
    NumberFormat.decimalPattern(_baseCode == 'INR' ? 'en_IN' : 'en_US')
        .format(n);

/// Grouping for an amount being typed: "125050.5" shows as "1,25,050.5" in rupees and "125,050.5" in another
/// currency. The decimals and a trailing dot stay as typed.
String groupTypedAmount(String typed) {
  final dot = typed.indexOf('.');
  final whole = dot < 0 ? typed : typed.substring(0, dot);
  final rest = dot < 0 ? '' : typed.substring(dot);
  if (whole.length <= 3) return '$whole$rest';
  final head = whole.substring(0, whole.length - 3);
  final tail = whole.substring(whole.length - 3);
  final size = _baseCode == 'INR' ? 2 : 3;
  final parts = <String>[];
  for (var i = head.length; i > 0; i -= size) {
    parts.insert(0, head.substring(i - size < 0 ? 0 : i - size, i));
  }
  return '${parts.join(',')},$tail$rest';
}

/// 125050 -> "₹1,250.50"; -25000 -> "−₹250.00" (a true minus, U+2212, and no space: the web's `formatMoney`
/// gives the same string, checked by `test/money_golden_test.dart`). On another base currency the same figure reads
/// in that currency ("$1,250.50").
String formatPaise(int paise) => _baseCode == 'INR'
    ? _formatInr(paise)
    : formatMinor(paise, _baseCode, exponent: 2);

String _formatInr(int paise) {
  final negative = paise < 0;
  final abs = paise.abs();
  final rupees = abs ~/ 100;
  final rest = abs % 100;
  // Format rupees with Indian grouping, then append exact paise digits.
  final whole = _inr.format(rupees).split('.').first;
  final s = '$whole.${rest.toString().padLeft(2, '0')}';
  return negative ? '$minusSign$s' : s;
}

/// The minus every money figure uses: U+2212, never a hyphen (a hyphen at the tight tracking of a hero figure ran
/// into the ₹ and read as a broken glyph), the same as the web.
const minusSign = '\u2212';

/// [value] / [unit] rounded half away from zero (-250 paise / 100 is -3, 250 is 3), in integers only.
int roundHalfAway(int value, int unit) {
  final q = (value.abs() + unit ~/ 2) ~/ unit;
  return value < 0 ? -q : q;
}

/// Signed display with a leading + or − (U+2212), so direction never relies
/// on colour alone.
String formatSignedPaise(int paise, {required bool isCredit}) {
  final sign = isCredit ? '+' : '−';
  return '$sign${formatPaise(paise.abs())}';
}

/// Words for TalkBack: 25000 -> "250 rupees", 25050 -> "250 rupees 50 paise".
String spokenPaise(int paise) => _baseCode == 'INR'
    ? _spokenInr(paise)
    : spokenMinor(paise, _baseCode, exponent: 2);

String _spokenInr(int paise) {
  final abs = paise.abs();
  final rupees = abs ~/ 100;
  final rest = abs % 100;
  final r = '${_group.format(rupees)} ${rupees == 1 ? 'rupee' : 'rupees'}';
  final p = rest == 0 ? '' : ' $rest ${rest == 1 ? 'paisa' : 'paise'}';
  return '${paise < 0 ? 'minus ' : ''}$r$p';
}

/// "Debit, 250 rupees, Swiggy"
String amountSemantics({
  required int paise,
  required bool isCredit,
  String? counterparty,
}) {
  final parts = [isCredit ? 'Credit' : 'Debit', spokenPaise(paise)];
  if (counterparty != null && counterparty.trim().isNotEmpty) {
    parts.add(counterparty.trim());
  }
  return parts.join(', ');
}

/// User input "1,250.5" -> 125050. Returns null for anything that is not a
/// positive amount with at most 2 decimals.
int? parseRupeesToPaise(String input) {
  final s = input.trim().replaceAll(',', '').replaceAll('₹', '').trim();
  final m = RegExp(r'^(\d{1,9})(?:\.(\d{1,2}))?$').firstMatch(s);
  if (m == null) return null;
  final rupees = int.parse(m.group(1)!);
  final frac = (m.group(2) ?? '').padRight(2, '0');
  final paise = rupees * 100 + int.parse(frac);
  return paise > 0 ? paise : null;
}

/// 25050 -> "250.50" for an edit field.
String paiseToInput(int paise) {
  final rupees = paise ~/ 100;
  final rest = paise % 100;
  return rest == 0 ? '$rupees' : '$rupees.${rest.toString().padLeft(2, '0')}';
}

/// What a hidden figure shows: the base currency's sign and dots, never the amount (Hide balance).
String hiddenMoney() => '${currencySymbol(baseCurrencyCode).trim()} ••••';

/// Whole rupees without paise, for tiles where the decimals are noise: 8500000 -> "₹85,000". Rounded half away
/// from zero first (12345050 -> "₹1,23,451", the web's `formatMoney(.., { whole: true })`), and a sign only when the
/// rounded figure is not zero: -4000000 -> "−₹40,000", -20 -> "₹0" (never "−₹0").
String formatRupees(int paise) {
  final rupees = roundHalfAway(paise, 100);
  final s = formatPaise(rupees.abs() * 100);
  final body = s.substring(0, s.length - 3);
  return rupees < 0 ? '$minusSign$body' : body;
}

/// A limit or a spend figure as people say it: whole rupees when there are no paise ("₹1,000"), otherwise with
/// them ("₹1,250.50"). Negative figures get the true minus of [formatPaise].
String formatLimit(int paise) => paise % 100 == 0 ? formatRupees(paise) : formatPaise(paise);

/// The ".50" part of [formatPaise], for a smaller trailing fragment.
String paiseFraction(int paise) =>
    '.${(paise.abs() % 100).toString().padLeft(2, '0')}';

// ---- Other currencies ------------------------------------------------------
// Rupees stay in paise above. A foreign amount is integer minor units of its
// own currency (cents, yen, fils) plus how many digits that currency has
// (`exponent`: 0 for JPY, 3 for KWD, 2 for most). Nothing here uses floating
// point for the stored value; only the live preview of a conversion does.

const _symbols = <String, String>{
  'INR': '₹',
  'USD': r'$',
  'EUR': '€',
  'GBP': '£',
  'JPY': '¥',
  'CNY': 'CN¥',
  'KRW': '₩',
  'AUD': r'A$',
  'CAD': r'C$',
  'NZD': r'NZ$',
  'SGD': r'S$',
  'HKD': r'HK$',
  'CHF': 'CHF ',
  'AED': 'AED ',
  'SAR': 'SAR ',
  'KWD': 'KWD ',
  'BHD': 'BHD ',
  'OMR': 'OMR ',
  'JOD': 'JOD ',
  'QAR': 'QAR ',
  'THB': '฿',
  'VND': '₫',
  'IDR': 'Rp ',
  'MYR': 'RM ',
  'PHP': '₱',
  'LKR': 'Rs ',
  'NPR': 'NRs ',
  'BDT': '৳',
  'PKR': 'PKR ',
  'ZAR': 'R ',
  'TRY': '₺',
  'RUB': '₽',
  'BRL': r'R$',
  'MXN': r'MX$',
  'SEK': 'SEK ',
  'NOK': 'NOK ',
  'DKK': 'DKK ',
  'PLN': 'zł ',
  'CZK': 'Kč ',
  'ILS': '₪',
};

/// The sign that goes in front of an amount: "$", "€", "₹"; "KWD " (with its
/// space) where there is no short sign. Unknown codes read "XYZ ".
String currencySymbol(String code) =>
    _symbols[code.toUpperCase()] ?? '${code.toUpperCase()} ';

/// Digits after the point for the codes the server supports (JPY, KRW, VND
/// and CLP have none; KWD, BHD, OMR and JOD have three; the rest two). The
/// server's own table wins whenever the app has it.
int currencyExponent(String code) => switch (code.toUpperCase()) {
  'JPY' || 'KRW' || 'VND' || 'CLP' => 0,
  'KWD' || 'BHD' || 'OMR' || 'JOD' => 3,
  _ => 2,
};

int _pow10(int e) {
  var v = 1;
  for (var i = 0; i < e; i++) {
    v *= 10;
  }
  return v;
}

/// 125050 USD cents -> "$1,250.50"; 1500 JPY -> "¥1,500"; -2500 -> "−$25.00".
/// Rupees use the Indian grouping of [formatPaise]; everything else groups
/// by thousands.
String formatMinor(int minor, String code, {int? exponent}) {
  final upper = code.toUpperCase();
  final exp = exponent ?? currencyExponent(upper);
  if (upper == 'INR' && exp == 2) return _formatInr(minor);
  final abs = minor.abs();
  final unit = _pow10(exp);
  final whole = NumberFormat.decimalPattern('en_US').format(abs ~/ unit);
  final body = exp == 0
      ? whole
      : '$whole.${(abs % unit).toString().padLeft(exp, '0')}';
  return '${minor < 0 ? minusSign : ''}${currencySymbol(upper)}$body';
}

/// Signed with a leading + or − (U+2212), like [formatSignedPaise].
String formatSignedMinor(
  int minor,
  String code, {
  required bool isCredit,
  int? exponent,
}) =>
    '${isCredit ? '+' : '−'}${formatMinor(minor.abs(), code, exponent: exponent)}';

/// "25 dollars"-style words are not worth a table: TalkBack reads the figure
/// and the code ("1,250.50 USD"), which is exact and unambiguous.
String spokenMinor(int minor, String code, {int? exponent}) {
  final upper = code.toUpperCase();
  final exp = exponent ?? currencyExponent(upper);
  if (upper == 'INR' && exp == 2) return _spokenInr(minor);
  final abs = minor.abs();
  final unit = _pow10(exp);
  final whole = NumberFormat.decimalPattern('en_US').format(abs ~/ unit);
  final body = exp == 0
      ? whole
      : '$whole.${(abs % unit).toString().padLeft(exp, '0')}';
  return '${minor < 0 ? 'minus ' : ''}$body $upper';
}

/// User input "1,250.5" -> 125050 for a 2-digit currency; "1500" -> 1500 for
/// yen. Null for anything that is not a positive amount with at most
/// [exponent] decimals (a yen amount with a decimal point is not accepted),
/// and not more than [maxMinorUnits] unless [capped] is false (to tell "too
/// large" from "not an amount").
/// The most the server accepts for one amount, in minor units.
const maxMinorUnits = 10000000000000;

int? parseToMinor(String input, int exponent, {bool capped = true}) {
  final s = input.trim().replaceAll(',', '');
  final m = exponent == 0
      ? RegExp(r'^(\d{1,14})$').firstMatch(s)
      : RegExp('^(\\d{1,14})(?:\\.(\\d{1,$exponent}))?\$').firstMatch(s);
  if (m == null) return null;
  final whole = int.parse(m.group(1)!);
  final frac = exponent == 0
      ? 0
      : int.parse((m.group(2) ?? '').padRight(exponent, '0'));
  final minor = whole * _pow10(exponent) + frac;
  if (capped && minor > maxMinorUnits) return null;
  return minor > 0 ? minor : null;
}

/// 2505 cents -> "25.05" for an edit field; 1500 yen -> "1500".
String minorToInput(int minor, int exponent) {
  if (exponent == 0) return '$minor';
  final unit = _pow10(exponent);
  final rest = minor % unit;
  return rest == 0
      ? '${minor ~/ unit}'
      : '${minor ~/ unit}.${rest.toString().padLeft(exponent, '0')}';
}

/// What an [originalMinor] amount comes to in base paise at [rate] (base
/// units per one unit of the foreign currency), half up. For the live preview
/// while typing only: the server converts again when the row is saved and its
/// answer is what is stored. Null when the rate is missing or not usable.
int? convertToPaise({
  required int originalMinor,
  required int exponent,
  required num? rate,
}) {
  if (rate == null || !rate.isFinite || rate <= 0 || originalMinor <= 0) {
    return null;
  }
  final paise = originalMinor / _pow10(exponent) * rate * 100;
  if (!paise.isFinite || paise > 1e13) return null;
  final rounded = paise.round();
  return rounded > 0 ? rounded : null;
}
