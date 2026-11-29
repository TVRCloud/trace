import '../../core/api/rewards_api.dart';
import '../../core/category_style.dart';
import '../../core/money.dart';

/// 2 -> "2", 2.5 -> "2.5", 1.25 -> "1.25" (no trailing zeros).
String trimRate(double rate) {
  final s = rate.toStringAsFixed(2);
  return s.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// "2%" for cashback, "4 points per ₹100" for points.
String rateWords(RewardKind kind, double rate) => kind == RewardKind.cashback
    ? '${trimRate(rate)}%'
    : '${trimRate(rate)} ${rate == 1 ? 'point' : 'points'} per ${currencySymbol(baseCurrencyCode)}100';

/// 1240 -> "1,240 points" (singular for 1).
String pointsLabel(num points) {
  final n = points.round();
  return '${groupWhole(n)} ${n == 1 ? 'point' : 'points'}';
}

/// One line for a rule: "2% cashback", "2% cashback, 5% on dining and fuel"
/// or "4 points per ₹100".
String ruleSummary(RewardRule rule) {
  final base = rule.kind == RewardKind.cashback
      ? '${trimRate(rule.baseRate)}% cashback'
      : rateWords(rule.kind, rule.baseRate);
  if (rule.categoryRates.isEmpty) return base;
  // Group categories that share a rate: "5% on dining and fuel".
  final byRate = <double, List<String>>{};
  for (final r in rule.categoryRates) {
    byRate
        .putIfAbsent(r.rate, () => [])
        .add(categoryLabel(r.category).toLowerCase());
  }
  final parts = [
    for (final e in byRate.entries)
      '${rateWords(rule.kind, e.key)} on ${_and(e.value)}',
  ];
  return '$base, ${parts.join(', ')}';
}

String _and(List<String> items) => items.length <= 1
    ? items.join()
    : '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}';

/// What the person earned in a cycle, in the card's own unit: rupees for
/// cashback, points for points (with the rupee worth after it).
String earnedWords(RewardCycle c, {bool hidden = false}) {
  if (hidden) return '••••';
  return c.isPoints
      ? '${pointsLabel(c.earned)}, worth ${formatRupees(c.value)}'
      : formatPaise(c.value);
}

/// A cap in words: "₹500 a cycle" or "1,000 points a cycle".
String capWords(RewardRule rule) {
  final cap = rule.cap;
  if (cap == null) return '';
  return rule.isPoints
      ? '${pointsLabel(cap)} a cycle'
      : '${formatRupees(cap)} a cycle';
}

/// A rate typed by the person: up to two decimals, above 0, and not over the
/// server's limit (100 for cashback, 1000 for points). Null when invalid.
double? parseRate(String input, RewardKind kind) {
  final s = input.trim().replaceAll(',', '');
  if (!RegExp(r'^\d{1,4}(\.\d{1,2})?$').hasMatch(s)) return null;
  final v = double.parse(s);
  final max = kind == RewardKind.cashback ? 100 : 1000;
  return v > 0 && v <= max ? v : null;
}

/// A whole number of points (the cap for a points card): 1 or more.
int? parsePoints(String input) {
  final s = input.trim().replaceAll(',', '');
  if (!RegExp(r'^\d{1,9}$').hasMatch(s)) return null;
  final v = int.parse(s);
  return v > 0 ? v : null;
}

/// What spending [paise] earns at [rate]: paise for cashback, points for
/// points. Each purchase is rounded down on the server; a single sum is
/// close enough for the example line on the setup sheet.
num exampleEarned(RewardKind kind, double rate, int paise) =>
    kind == RewardKind.cashback
    ? (paise * rate / 100).floor()
    : (paise / 10000 * rate).floor();

/// Bar heights, 0 to 1, for [values]. A value above zero never gets a bar
/// thinner than a sliver, so every cycle with something is visible.
List<double> barFractions(List<num> values) {
  final max = values.fold<num>(0, (m, v) => v > m ? v : m);
  if (max <= 0) return [for (final _ in values) 0.0];
  return [
    for (final v in values)
      v <= 0 ? 0.0 : (v / max).clamp(0.06, 1.0).toDouble(),
  ];
}
