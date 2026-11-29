import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'analytics.dart';
import 'api/weekly_review_api.dart';
import 'providers.dart';

final weeklyReviewApiProvider = Provider<WeeklyReviewApi>(
  (ref) => WeeklyReviewApi(ref.watch(reviewApiProvider)),
);

/// What "today" is for the week switcher. A seam: tests pin it.
final weeklyReviewTodayProvider = Provider<DateTime>((ref) => DateTime.now());

/// The review of one week, keyed by any `yyyy-mm-dd` day inside it; null is
/// the last completed week. Reloaded by `transactions` realtime events
/// (`realtime_dispatcher.dart`), because the numbers are read from spending.
final weeklyReviewProvider = FutureProvider.autoDispose
    .family<WeeklyReview, String?>(
      (ref, week) => ref.watch(weeklyReviewApiProvider).get(week: week),
    );

/// A `yyyy-mm-dd` day moved by [weeks] whole weeks.
String shiftWeek(String startDate, int weeks) {
  final d = parseDay(startDate);
  return dayString(DateTime(d.year, d.month, d.day + 7 * weeks));
}

/// Whether the week after [week] has started by [today]. The server answers
/// 400 for a week that has not begun, so the switcher never asks for one.
bool canGoNext(WeekInfo week, DateTime today) {
  final next = parseDay(shiftWeek(week.startDate, 1));
  final t = DateTime(today.year, today.month, today.day);
  return !next.isAfter(t);
}

final _d = DateFormat('d');
final _dm = DateFormat('d MMM');
final _dmy = DateFormat('d MMM yyyy');

/// "13 to 19 Oct", "29 Sep to 5 Oct", or with the year when the week is not in
/// the same year as [today].
String weekTitle(WeekInfo week, DateTime today) {
  final a = week.first;
  final b = week.last;
  if (a.year != today.year || b.year != today.year) {
    return '${_dmy.format(a)} to ${_dmy.format(b)}';
  }
  if (a.month == b.month) return '${_d.format(a)} to ${_dm.format(b)}';
  return '${_dm.format(a)} to ${_dm.format(b)}';
}

const _weekdayShort = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
final _longDay = DateFormat('EEE d MMM');

/// The seven days as bars for the shared spending chart. Days that have not
/// happened yet in a week in progress are marked, so they draw as nothing.
List<AnalyticsPoint> dayPoints(WeeklyReview r, DateTime today) {
  final t = DateTime(today.year, today.month, today.day);
  return [
    for (final (i, d) in r.days.indexed)
      AnalyticsPoint(
        label: _weekdayShort[i % 7],
        longLabel: _longDay.format(d.date),
        value: d.spent < 0 ? 0 : d.spent,
        future: !r.week.isComplete && d.date.isAfter(t),
      ),
  ];
}

/// The index of the biggest day, or null when nothing was spent.
int? peakDay(List<AnalyticsPoint> points) {
  int? best;
  var top = 0;
  for (final (i, p) in points.indexed) {
    if (!p.future && p.value > top) {
      top = p.value;
      best = i;
    }
  }
  return best;
}

/// How this week compares with the one before, in words. Spending less is the
/// good direction, but the sentence says which way it went, never just a colour.
enum Trend { down, up, same, none }

class WeekChange {
  const WeekChange({
    required this.trend,
    required this.amount,
    required this.percent,
  });
  final Trend trend;

  /// Absolute difference, paise.
  final int amount;

  /// Whole percent, absolute; null when there is nothing to compare with.
  final int? percent;

  factory WeekChange.of(WeekTotals t) {
    if (!t.hasPrevious) {
      return const WeekChange(trend: Trend.none, amount: 0, percent: null);
    }
    final diff = t.changeAmount;
    if (diff == 0) {
      return const WeekChange(trend: Trend.same, amount: 0, percent: 0);
    }
    final pct = (t.changePercent ?? diff * 100 / t.previousSpent).abs().round();
    return WeekChange(
      trend: diff < 0 ? Trend.down : Trend.up,
      amount: diff.abs(),
      percent: pct,
    );
  }
}

/// The weekdays the notification can arrive on, Monday first, with the value
/// the server stores (0 is Sunday).
const reviewDays = [
  (label: 'Mon', full: 'Monday', value: 1),
  (label: 'Tue', full: 'Tuesday', value: 2),
  (label: 'Wed', full: 'Wednesday', value: 3),
  (label: 'Thu', full: 'Thursday', value: 4),
  (label: 'Fri', full: 'Friday', value: 5),
  (label: 'Sat', full: 'Saturday', value: 6),
  (label: 'Sun', full: 'Sunday', value: 0),
];

String reviewDayName(int day) => reviewDays
    .firstWhere((d) => d.value == day, orElse: () => reviewDays.first)
    .full;
