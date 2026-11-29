import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'api/models.dart';
import 'api/stats_api.dart';
import 'providers.dart';

final statsApiProvider = Provider<StatsApi>((ref) => StatsApi(ref.watch(reviewApiProvider)));

/// What "today" is for Analytics. A seam: tests pin it.
final analyticsNowProvider = Provider<DateTime>((ref) => DateTime.now());

/// The windows Analytics can show. The multi-month ones are whole months that
/// have already ended, so a half-finished month never sits next to full ones.
enum AnalyticsRange {
  thisMonth('This month'),
  lastMonth('Last month'),
  threeMonths('3 months'),
  year('Year');

  const AnalyticsRange(this.label);
  final String label;

  bool get isMonthly => this == thisMonth || this == lastMonth;
}

class AnalyticsRangeNotifier extends Notifier<AnalyticsRange> {
  @override
  AnalyticsRange build() => AnalyticsRange.thisMonth;

  void pick(AnalyticsRange r) => state = r;
}

final analyticsRangeProvider = NotifierProvider<AnalyticsRangeNotifier, AnalyticsRange>(AnalyticsRangeNotifier.new);

/// The months a range covers and the ones it is compared with.
class RangePlan {
  const RangePlan({required this.current, required this.previous});
  final List<MonthRef> current;
  final List<MonthRef> previous;

  MonthRef get anchor => current.last;
}

RangePlan planFor(AnalyticsRange range, DateTime now) {
  final m = MonthRef(now.year, now.month);
  List<MonthRef> run(int from, int count) => [for (var i = 0; i < count; i++) m.shift(from + i)];
  return switch (range) {
    AnalyticsRange.thisMonth => RangePlan(current: [m], previous: [m.shift(-1)]),
    AnalyticsRange.lastMonth => RangePlan(current: [m.shift(-1)], previous: [m.shift(-2)]),
    AnalyticsRange.threeMonths => RangePlan(current: run(-3, 3), previous: run(-6, 3)),
    AnalyticsRange.year => RangePlan(current: run(-12, 12), previous: run(-24, 12)),
  };
}

/// One bar: a day of a month or a whole month.
class AnalyticsPoint {
  const AnalyticsPoint({required this.label, required this.longLabel, required this.value, this.future = false});

  /// Short, under the bar: "14" or "Oct".
  final String label;

  /// What the readout and TalkBack say: "Tue 14 Oct" or "October 2025".
  final String longLabel;
  final int value;

  /// A day that has not happened yet; drawn as nothing, left out of averages.
  final bool future;
}

/// Everything the Analytics screen shows for one range, worked out once.
class AnalyticsData {
  const AnalyticsData({
    required this.range,
    required this.period,
    required this.spent,
    required this.income,
    required this.previousSpent,
    required this.comparedWith,
    required this.points,
    required this.categories,
    required this.dayCount,
  });

  final AnalyticsRange range;

  /// "October 2026" or "Jul to Sep 2026".
  final String period;
  final int spent;
  final int income;

  /// Spend in the window it is compared with (same days of last month for
  /// "This month", the whole earlier window otherwise).
  final int previousSpent;

  /// "this time last month", "the month before", "the 3 months before".
  final String comparedWith;
  final List<AnalyticsPoint> points;

  /// Every category with spend, biggest first.
  final List<CategoryTotal> categories;

  /// Days the average is taken over (days so far for the current month).
  final int dayCount;

  int get net => income - spent;

  bool get isEmpty => spent <= 0 && income <= 0;

  /// Percent change in spend against [previousSpent], null with nothing to
  /// compare against.
  int? get deltaPercent => previousSpent <= 0 ? null : ((spent - previousSpent) * 100 / previousSpent).round();

  int get averagePerDay => dayCount <= 0 ? 0 : (spent / dayCount).round();

  /// Share of income kept, null without income. Can be negative.
  int? get savedPercent => income <= 0 ? null : (net * 100 / income).round();

  /// Index of the biggest bar, null when every bar is empty.
  int? get peakIndex {
    int? best;
    for (var i = 0; i < points.length; i++) {
      if (points[i].future || points[i].value <= 0) continue;
      if (best == null || points[i].value > points[best].value) best = i;
    }
    return best;
  }

  int get topCategoryShare => spent <= 0 || categories.isEmpty ? 0 : (categories.first.total * 100 / spent).round();
}

String _period(List<MonthRef> months) {
  final first = DateTime(months.first.year, months.first.month);
  final last = DateTime(months.last.year, months.last.month);
  if (months.length == 1) return DateFormat('MMMM yyyy').format(first);
  if (first.year == last.year) return '${DateFormat('MMM').format(first)} to ${DateFormat('MMM yyyy').format(last)}';
  return '${DateFormat('MMM yyyy').format(first)} to ${DateFormat('MMM yyyy').format(last)}';
}

List<CategoryTotal> _merge(Iterable<MonthStats> months) {
  final sums = <String, int>{};
  for (final s in months) {
    for (final c in s.byCategory) {
      sums[c.category] = (sums[c.category] ?? 0) + c.total;
    }
  }
  final out = [
    for (final e in sums.entries)
      if (e.value > 0) CategoryTotal(e.key, e.value),
  ];
  out.sort((a, b) => b.total.compareTo(a.total));
  return out;
}

/// Works out the screen's numbers. Pure: [main] is the answer for the plan's
/// anchor month, with `history` for the months of [range] that need it, and
/// [previousMonth] the answer for the month before the anchor (only for "This
/// month", which compares the same days).
AnalyticsData buildAnalytics({
  required AnalyticsRange range,
  required DateTime now,
  required StatsResult main,
  StatsResult? previousMonth,
}) {
  final plan = planFor(range, now);
  // The history entry when there is one; the anchor month's own answer otherwise.
  MonthStats stats(MonthRef m) => main.history[m] ?? (m == main.anchor ? main.stats : MonthStats.empty);
  final current = [for (final m in plan.current) stats(m)];
  final spent = current.fold<int>(0, (s, m) => s + m.expense);
  final income = current.fold<int>(0, (s, m) => s + m.income);

  int previousSpent;
  String comparedWith;
  List<AnalyticsPoint> points;
  int dayCount;

  if (range.isMonthly) {
    final anchor = plan.anchor;
    final today = range == AnalyticsRange.thisMonth ? now.day : anchor.daysIn;
    points = [
      for (final d in main.daily)
        AnalyticsPoint(
          label: '${d.day}',
          longLabel: DateFormat('EEE d MMM').format(DateTime(anchor.year, anchor.month, d.day)),
          value: d.expense,
          future: d.day > today,
        ),
    ];
    dayCount = today;
    if (range == AnalyticsRange.thisMonth) {
      final days = previousMonth?.daily ?? const <DayTotal>[];
      previousSpent = days.where((d) => d.day <= today).fold<int>(0, (s, d) => s + d.expense);
      comparedWith = 'last month so far';
    } else {
      previousSpent = (main.history[plan.previous.first] ?? MonthStats.empty).expense;
      comparedWith = 'the month before';
    }
  } else {
    points = [
      for (final (i, m) in plan.current.indexed)
        AnalyticsPoint(
          label: DateFormat('MMM').format(DateTime(m.year, m.month)),
          longLabel: DateFormat('MMMM yyyy').format(DateTime(m.year, m.month)),
          value: current[i].expense,
        ),
    ];
    dayCount = plan.current.fold<int>(0, (s, m) => s + m.daysIn);
    previousSpent = plan.previous.fold<int>(0, (s, m) => s + (main.history[m] ?? MonthStats.empty).expense);
    comparedWith = range == AnalyticsRange.year ? 'the 12 months before' : 'the 3 months before';
  }

  return AnalyticsData(
    range: range,
    period: _period(plan.current),
    spent: spent,
    income: income,
    previousSpent: previousSpent,
    comparedWith: comparedWith,
    points: points,
    categories: _merge(current),
    dayCount: dayCount,
  );
}

/// Stats for a range. Invalidated by the `transactions` realtime resource.
final analyticsProvider = FutureProvider.autoDispose.family<AnalyticsData, AnalyticsRange>((ref, range) async {
  final api = ref.watch(statsApiProvider);
  final now = ref.watch(analyticsNowProvider);
  final plan = planFor(range, now);
  if (range == AnalyticsRange.thisMonth) {
    final results = await Future.wait([api.fetch(anchor: plan.anchor), api.fetch(anchor: plan.previous.first)]);
    return buildAnalytics(range: range, now: now, main: results[0], previousMonth: results[1]);
  }
  final main = await api.fetch(anchor: plan.anchor, months: [...plan.previous, ...plan.current]);
  return buildAnalytics(range: range, now: now, main: main);
});

/// A merchant's spend inside a window, in paise.
class MerchantTotal {
  const MerchantTotal({required this.name, required this.total, required this.count});
  final String name;
  final int total;
  final int count;
}

/// The biggest spend by merchant: expenses grouped by their description
/// ignoring case and spacing, biggest first. Rows with no description are
/// skipped.
List<MerchantTotal> topMerchants(Iterable<LedgerTransaction> rows, {int take = 5}) {
  final totals = <String, int>{};
  final counts = <String, int>{};
  final names = <String, String>{};
  for (final r in rows) {
    if (r.type != 'expense') continue;
    final name = r.description.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty) continue;
    final key = name.toLowerCase();
    totals[key] = (totals[key] ?? 0) + r.amount;
    counts[key] = (counts[key] ?? 0) + 1;
    names.putIfAbsent(key, () => name);
  }
  final out = [for (final k in totals.keys) MerchantTotal(name: names[k]!, total: totals[k]!, count: counts[k]!)];
  out.sort((a, b) => b.total.compareTo(a.total));
  return out.take(take).toList();
}

/// The merchants list and whether it was cut short (a long window is read
/// from the newest expenses only).
class MerchantsResult {
  const MerchantsResult(this.items, {required this.capped});
  final List<MerchantTotal> items;
  final bool capped;
}

/// Pages of 100; five pages is as far as a screen of five merchants is worth
/// reading.
const merchantPages = 5;

final merchantsProvider = FutureProvider.autoDispose.family<MerchantsResult, AnalyticsRange>((ref, range) async {
  final fetch = ref.watch(transactionFetcherProvider);
  final now = ref.watch(analyticsNowProvider);
  final plan = planFor(range, now);
  final first = plan.current.first;
  final last = plan.current.last;
  final from = DateTime(first.year, first.month, 1);
  final to = range == AnalyticsRange.thisMonth
      ? DateTime(now.year, now.month, now.day)
      : DateTime(last.year, last.month, last.daysIn);
  final rows = <LedgerTransaction>[];
  var total = 0;
  for (var page = 0; page < merchantPages; page++) {
    final p = await fetch(skip: page * 100, limit: 100, type: 'expense', dateFrom: from, dateTo: to);
    rows.addAll(p.data);
    total = p.total;
    if (p.data.length < 100 || rows.length >= total) break;
  }
  return MerchantsResult(topMerchants(rows), capped: total > rows.length);
});
