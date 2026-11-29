import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'analytics.dart' show statsApiProvider;
import 'api/stats_api.dart';
import 'home.dart';
import 'prefs.dart';

/// The Overview hero shows this week (false) or this month (true). Remembered.
final overviewMonthProvider = NotifierProvider<BoolPref, bool>(() => BoolPref('pref.overviewMonth.v1', false));

/// Clock for the trend. Tests move it; the app never does.
final spendTrendClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// One day of the hero's bars.
class TrendDay {
  const TrendDay({required this.day, required this.spent, required this.income, required this.future});
  final DateTime day;
  final int spent;
  final int income;

  /// After today: drawn as an empty stub, never as zero spend.
  final bool future;
}

/// What the Overview hero draws: this week (Monday to Sunday) and this month, day by day, with the totals beside
/// them. Worked out from the stats of this month and the one before (a week, and last week, can start in it).
class SpendTrend {
  const SpendTrend({
    required this.week,
    required this.month,
    required this.lastWeekSpent,
    required this.lastMonthSpent,
    required this.today,
  });
  final List<TrendDay> week;
  final List<TrendDay> month;

  /// Spent over the same days of last week (Monday up to the same weekday), for "less than last week".
  final int lastWeekSpent;

  /// Spent over the same days of last month (the 1st up to today's date), for "more than last month".
  final int lastMonthSpent;
  final DateTime today;

  int get weekSpent => week.fold(0, (s, d) => s + d.spent);
  int get weekIncome => week.fold(0, (s, d) => s + d.income);
  int get monthSpent => month.fold(0, (s, d) => s + d.spent);
  int get monthIncome => month.fold(0, (s, d) => s + d.income);

  /// A usual day this month: what was spent so far over the days so far. Null on the first day of the month with
  /// nothing spent, when there is nothing to go on yet.
  int? get usualDay {
    final days = today.day;
    final spent = monthSpent;
    if (spent == 0 && days <= 1) return null;
    return spent ~/ days;
  }
}

/// Builds the trend from the two months' daily totals. Pure, so it is tested without a server.
SpendTrend buildSpendTrend({required DateTime now, required List<DayTotal> thisMonth, required List<DayTotal> lastMonth}) {
  final today = DateTime(now.year, now.month, now.day);
  final prev = DateTime(now.year, now.month - 1);
  ({int spent, int income}) on(DateTime d) {
    final List<DayTotal> src;
    if (d.year == now.year && d.month == now.month) {
      src = thisMonth;
    } else if (d.year == prev.year && d.month == prev.month) {
      src = lastMonth;
    } else {
      return (spent: 0, income: 0);
    }
    var spent = 0;
    var income = 0;
    for (final x in src) {
      if (x.day == d.day) {
        spent += x.expense;
        income += x.income;
      }
    }
    return (spent: spent, income: income);
  }

  TrendDay day(DateTime d) {
    final v = on(d);
    return TrendDay(day: d, spent: v.spent, income: v.income, future: d.isAfter(today));
  }

  final monday = today.subtract(Duration(days: today.weekday - DateTime.monday));
  final week = [for (var i = 0; i < 7; i++) day(DateTime(monday.year, monday.month, monday.day + i))];
  final daysIn = DateTime(now.year, now.month + 1, 0).day;
  final month = [for (var i = 1; i <= daysIn; i++) day(DateTime(now.year, now.month, i))];
  var lastWeek = 0;
  for (var i = 0; i <= today.weekday - DateTime.monday; i++) {
    lastWeek += on(DateTime(monday.year, monday.month, monday.day - 7 + i)).spent;
  }
  final lastMonthSoFar = lastMonth.where((d) => d.day <= today.day).fold<int>(0, (s, d) => s + d.expense);
  return SpendTrend(week: week, month: month, lastWeekSpent: lastWeek, lastMonthSpent: lastMonthSoFar, today: today);
}

/// The hero's bars. Reloads whenever Home's month figures change (a new transaction, a realtime refresh), so the
/// bars and the figures above them never disagree for long.
final spendTrendProvider = FutureProvider.autoDispose<SpendTrend>((ref) async {
  ref.watch(homeProvider.select((h) => h.value?.summary.stats));
  final api = ref.watch(statsApiProvider);
  final now = ref.watch(spendTrendClockProvider)();
  final results = await Future.wait([
    api.fetch(anchor: MonthRef(now.year, now.month)),
    api.fetch(anchor: MonthRef(DateTime(now.year, now.month - 1).year, DateTime(now.year, now.month - 1).month)),
  ]);
  return buildSpendTrend(now: now, thisMonth: results[0].daily, lastMonth: results[1].daily);
});
