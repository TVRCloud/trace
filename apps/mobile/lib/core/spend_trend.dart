import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/overview_api.dart';
import 'home.dart';
import 'prefs.dart';

/// The Overview hero shows this week (false) or this month (true). Remembered.
final overviewMonthProvider = NotifierProvider<BoolPref, bool>(() => BoolPref('pref.overviewMonth.v1', false));

/// One day of the hero's bars.
class TrendDay {
  const TrendDay({required this.day, required this.spent, required this.future});
  final DateTime day;
  final int spent;

  /// After today: drawn as an empty stub, never as zero spend.
  final bool future;
}

/// What the Overview hero draws: this week and this month, day by day, with the totals beside them. Comes straight
/// from `GET /api/overview` (the server works the periods out in the person's time zone and week start).
class SpendTrend {
  const SpendTrend({
    required this.week,
    required this.month,
    required this.weekSpent,
    required this.weekIncome,
    required this.monthSpent,
    required this.monthIncome,
    required this.lastWeekSpent,
    required this.lastMonthSpent,
    required this.usualDay,
    required this.today,
  });

  /// The trend of an overview. The month's bars run to the last day of the month: days after today are stubs.
  factory SpendTrend.fromOverview(Overview o) {
    DateTime parse(String d) {
      final p = d.split('-');
      return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
    }

    final today = parse(o.today);
    final week = [for (final d in o.week.days) TrendDay(day: parse(d.date), spent: d.spent, future: d.future)];
    final spentOn = {for (final d in o.month.days) parse(d.date).day: d.spent};
    final daysIn = DateTime(today.year, today.month + 1, 0).day;
    final month = [
      for (var i = 1; i <= daysIn; i++)
        TrendDay(day: DateTime(today.year, today.month, i), spent: spentOn[i] ?? 0, future: i > today.day),
    ];
    final spent = o.month.spent;
    return SpendTrend(
      week: week,
      month: month,
      weekSpent: o.week.spent,
      weekIncome: o.week.income,
      monthSpent: spent,
      monthIncome: o.month.income,
      lastWeekSpent: o.week.previousSpent,
      lastMonthSpent: o.month.previousSpent,
      // Nothing to go on yet on the first day of the month with nothing spent.
      usualDay: spent == 0 && today.day <= 1 ? null : o.month.usualDay,
      today: today,
    );
  }

  final List<TrendDay> week;
  final List<TrendDay> month;
  final int weekSpent;
  final int weekIncome;
  final int monthSpent;
  final int monthIncome;

  /// Spent over the same days of last week, for "less than last week".
  final int lastWeekSpent;

  /// Spent over the same days of last month, for "more than last month".
  final int lastMonthSpent;

  /// A usual day this month: what was spent so far over the days so far; null when there is nothing to go on yet.
  final int? usualDay;
  final DateTime today;
}

/// The hero's bars, from Home's data: they change together, so the bars and the figures above them never disagree.
final spendTrendProvider = FutureProvider.autoDispose<SpendTrend>((ref) async {
  final home = await ref.watch(homeProvider.future);
  return SpendTrend.fromOverview(home.overview);
});
