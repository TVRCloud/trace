import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'api/forecast_api.dart';
import 'providers.dart';

final forecastApiProvider = Provider<ForecastApi>(
  (ref) => ForecastApi(ref.watch(reviewApiProvider).call),
);

/// The windows the screen offers, in days. The server takes 1 to 60.
const forecastWindows = [7, 30, 60];

/// The window the Forecast screen shows (30 days to start with).
class ForecastWindow extends Notifier<int> {
  @override
  int build() => 30;

  void pick(int days) => state = days;
}

final forecastWindowProvider = NotifierProvider<ForecastWindow, int>(
  ForecastWindow.new,
);

/// The forecast for the next [days] days. Refreshed by the `transactions`,
/// `accounts`, `loans`, `repayments`, `statements` and `subscriptions`
/// realtime resources (`realtime_dispatcher.dart`): the balance, the recurring
/// payments, the card dues and the loans all feed it.
final forecastProvider = FutureProvider.autoDispose.family<ForecastData, int>(
  (ref, days) => ref.watch(forecastApiProvider).forecast(days),
);

// ---------------------------------------------------------------------------
// Chart maths. Pure, so it is tested without drawing anything.
// ---------------------------------------------------------------------------

/// Where balances sit between the top and the bottom of the chart. The range
/// is the lowest to the highest balance with a little air, and always takes in
/// zero once any day dips below it, so the "you are out of money" line is on
/// the chart.
class ChartScale {
  const ChartScale._(this.low, this.high);

  /// Paise at the bottom and at the top of the chart.
  final double low;
  final double high;

  factory ChartScale.of(Iterable<int> balances) {
    if (balances.isEmpty) return const ChartScale._(0, 1);
    var lo = balances.reduce(math.min).toDouble();
    var hi = balances.reduce(math.max).toDouble();
    if (lo < 0) hi = math.max(hi, 0);
    if (hi < 0) hi = 0;
    if (hi == lo) {
      // A flat line: give it some height around the value.
      final pad = math.max(100.0, hi.abs() * 0.1);
      lo -= pad;
      hi += pad;
    }
    final air = (hi - lo) * 0.08;
    return ChartScale._(lo - air, hi + air);
  }

  /// 0.0 at the top of the chart, 1.0 at the bottom.
  double fractionFromTop(num paise) =>
      ((high - paise) / (high - low)).clamp(0.0, 1.0);

  /// Whether zero is inside the chart (so the zero line should be drawn).
  bool get showsZero => low < 0 && high > 0;
}

/// Which day a horizontal position falls on. The first day sits on the left
/// edge and the last on the right edge. Null when there are no days.
int? dayIndexAt(double dx, double width, int count) {
  if (count <= 0 || width <= 0) return null;
  if (count == 1) return 0;
  return (dx / width * (count - 1)).round().clamp(0, count - 1);
}

/// Indexes of the days that get an axis label: the first, the last and a few
/// between, evenly spaced. [maxLabels] follows how much room there is.
List<int> axisLabelIndexes(int count, int maxLabels) {
  if (count <= 0) return const [];
  if (count == 1 || maxLabels <= 1) return const [0];
  final n = math.min(count, maxLabels);
  return {for (var i = 0; i < n; i++) (i * (count - 1) / (n - 1)).round()}
      .toList()
    ..sort();
}

/// The events that land on [day] (calendar day).
List<ForecastEvent> eventsOn(List<ForecastEvent> events, DateTime day) => [
  for (final e in events)
    if (e.date.year == day.year &&
        e.date.month == day.month &&
        e.date.day == day.day)
      e,
];

/// "14 Nov".
String shortDay(DateTime d) => DateFormat('d MMM').format(d);

/// "Fri 14 Nov".
String longDay(DateTime d) => DateFormat('EEE d MMM').format(d);

/// What a day is called on the chart axis: "Today" for the first one.
String axisDay(ForecastData data, int index) =>
    index == 0 ? 'Today' : shortDay(data.points[index].date);

/// The one sentence the hero and the screen reader lead with.
class ForecastHeadline {
  const ForecastHeadline({
    required this.label,
    required this.paise,
    required this.detail,
    required this.short,
  });

  /// What the big figure is: "Balance on 14 Dec" or "You may run short on 3 Dec".
  final String label;

  /// The big figure, paise (negative when short).
  final int paise;

  /// The line under it.
  final String detail;

  /// Whether the balance dips below zero in the window.
  final bool short;
}

/// The headline for [data]: a shortfall leads with the lowest point; otherwise
/// the balance at the end of the window, with the lowest point as the detail.
ForecastHeadline headlineOf(ForecastData d, String Function(int) money) {
  final end = d.points.isEmpty ? null : d.points.last.date;
  if (d.goesNegative) {
    final on = d.firstNegativeDate ?? d.lowest.date;
    return ForecastHeadline(
      label: 'You may run short on ${shortDay(on)}',
      paise: d.lowest.balance,
      detail:
          'Lowest point on ${shortDay(d.lowest.date)}, then ${money(d.endBalance)} by ${end == null ? 'the end' : shortDay(end)}',
      short: true,
    );
  }
  return ForecastHeadline(
    label: end == null ? 'Balance at the end' : 'Balance on ${shortDay(end)}',
    paise: d.endBalance,
    detail: 'Lowest ${money(d.lowest.balance)} on ${shortDay(d.lowest.date)}',
    short: false,
  );
}

/// What one tile on the Plan tab shows for a forecast.
class ForecastTile {
  const ForecastTile({
    required this.paise,
    required this.caption,
    required this.short,
  });
  final int paise;
  final String caption;
  final bool short;
}

/// Null when there is nothing to forecast from.
ForecastTile? tileOf(ForecastData d) {
  if (!d.hasAccounts || d.points.isEmpty) return null;
  if (d.goesNegative) {
    return ForecastTile(
      paise: d.lowest.balance.abs(),
      caption: 'short by ${shortDay(d.lowest.date)}',
      short: true,
    );
  }
  return ForecastTile(
    paise: d.endBalance,
    caption: 'in ${d.days} days',
    short: false,
  );
}
