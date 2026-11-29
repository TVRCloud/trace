import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'accounts.dart';
import 'api/models.dart';
import 'api/transactions_api.dart' show localDateOf;

/// How far back the hero's trend goes (Trace `NET_WORTH_RANGES`): days, or null for all of it.
enum TrendRange {
  m1('1M', 'in 30 days', 30),
  m3('3M', 'in 3 months', 91),
  y1('1Y', 'in a year', 365),
  all('All', 'since the start', null);

  const TrendRange(this.label, this.since, this.days);
  final String label;

  /// Names the window a change is measured over ("in 30 days").
  final String since;
  final int? days;
}

class TrendRangeNotifier extends Notifier<TrendRange> {
  @override
  TrendRange build() => TrendRange.m3;
  void pick(TrendRange r) => state = r;
}

final trendRangeProvider = NotifierProvider<TrendRangeNotifier, TrendRange>(TrendRangeNotifier.new);

/// Net worth per day over a range, oldest first, ending today.
class NetWorthTrend {
  const NetWorthTrend({required this.dates, required this.values});
  final List<DateTime> dates;
  final List<int> values;

  bool get hasLine => values.length > 1;

  /// Net worth now minus net worth at the start of the range.
  int get change => values.isEmpty ? 0 : values.last - values.first;

  /// The change as a share of where it started; null when it started at or below zero (nothing sensible to divide by).
  double? get percent {
    if (values.length < 2 || values.first <= 0 || values.last < 0) return null;
    return change / values.first * 100;
  }

  /// The day the change is measured from; null when only today exists.
  DateTime? get since => values.length > 1 ? dates.first : null;
}

/// Adds days to a `YYYY-MM-DD` date in UTC, so it never shifts by a time zone.
String addDaysTo(String date, int days) {
  final d = DateTime.parse('${date}T00:00:00Z').add(Duration(days: days));
  return d.toIso8601String().substring(0, 10);
}

/// Net worth per day from [current] backwards, using each day's net change (the API returns only days with
/// changes). [from] and [to] are local dates.
NetWorthTrend buildTrend(int current, List<({String date, int delta})> deltas, String from, String to) {
  final byDate = {for (final d in deltas) d.date: d.delta};
  final dates = <DateTime>[];
  final values = <int>[];
  var value = current;
  for (var date = to; date.compareTo(from) >= 0; date = addDaysTo(date, -1)) {
    dates.add(DateTime.parse(date));
    values.add(value);
    value -= byDate[date] ?? 0;
  }
  return NetWorthTrend(dates: dates.reversed.toList(), values: values.reversed.toList());
}

/// The trend of the live accounts' total over the picked range, built from `GET /api/accounts/net-worth` and
/// today's balances. Reloads when the range changes (the old line stays until the new one lands).
final accountsTrendProvider = FutureProvider.autoDispose<NetWorthTrend>((ref) async {
  final range = ref.watch(trendRangeProvider);
  final accounts = await ref.watch(managedAccountsProvider.future);
  final current = accounts.where((a) => !a.isArchived).fold<int>(0, (s, a) => s + a.balance);
  final today = localDateOf(DateTime.now());
  final days = range.days;
  final fromParam = days == null ? null : addDaysTo(today, -days);
  final res = await ref.watch(accountsApiProvider).netWorth(from: fromParam);
  final from = fromParam ?? res.firstDate;
  if (from == null || from.compareTo(today) > 0) return const NetWorthTrend(dates: [], values: []);
  // A long history is capped so the series stays small.
  final capped = days == null && DateTime.parse(today).difference(DateTime.parse(from)).inDays > 3650
      ? addDaysTo(today, -3650)
      : from;
  return buildTrend(current, res.deltas, capped, today);
});

/// Chart helpers for the sparkline: the value range with room, and where each day sits across it (0 to 1).
({int min, int max}) trendBounds(List<int> values) {
  if (values.isEmpty) return (min: 0, max: 1);
  final lo = values.reduce(math.min);
  final hi = values.reduce(math.max);
  if (lo == hi) {
    final pad = math.max(hi.abs() ~/ 10, 10000);
    return (min: lo - pad, max: hi + pad);
  }
  final pad = ((hi - lo) * 0.08).round();
  return (min: lo - pad, max: hi + pad);
}

List<double> trendXs(List<DateTime> dates) {
  final n = dates.length;
  if (n == 0) return const [];
  if (n == 1) return const [0.5];
  final span = dates.last.difference(dates.first).inDays;
  if (span <= 0) return [for (var i = 0; i < n; i++) i / (n - 1)];
  return [for (final d in dates) (d.difference(dates.first).inDays / span).clamp(0.0, 1.0)];
}
