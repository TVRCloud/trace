import 'api/overview_api.dart';
import 'money.dart' show currencyExponent;
import 'native/widget_native.dart';

/// What the Today widget shows, made from the Overview the app already loads. Pure. The field rule matches the
/// native parser (`TodaySnapshot`) and the "Left to spend today" figure on Home (`home_hero.dart`): a plan's own
/// per-day figure, unless a daily limit is set and the plan says it wins; with no plan, the daily limit alone;
/// otherwise no figure (the widget then shows "Spent today").
WidgetTodayData buildTodayData(
  Overview o, {
  required DateTime fetchedAt,
  required String currency,
  required bool hidden,
}) {
  int? left;
  int? perDay;
  final plan = o.plan;
  final daily = o.limits.daily;
  if (plan != null) {
    final own = plan.usesDailyLimit ? daily : null;
    left = own?.left ?? plan.leftToday;
    perDay = own?.limit ?? plan.perDay;
  } else if (daily != null) {
    left = daily.left;
    perDay = daily.limit;
  }
  final days = o.week.days;
  var spentToday = 0;
  if (left != null && perDay != null) {
    spentToday = perDay - left;
  } else {
    for (final d in days) {
      if (d.date == o.today) spentToday = d.spent;
    }
  }
  return WidgetTodayData(
    leftTodayMinor: left,
    perDayMinor: perDay,
    spentTodayMinor: spentToday,
    spentMonthMinor: o.month.spent,
    weekDates: [for (final d in days) d.date],
    weekSpentMinor: [for (final d in days) d.spent],
    weekFuture: [for (final d in days) d.future],
    todayKey: o.today,
    currencyCode: currency,
    currencyExponent: currencyExponent(currency),
    updatedAtMillis: fetchedAt.millisecondsSinceEpoch,
    hidden: hidden,
  );
}

/// A copy of [d] with the privacy flag changed.
WidgetTodayData withHidden(WidgetTodayData d, bool hidden) => WidgetTodayData(
  leftTodayMinor: d.leftTodayMinor,
  perDayMinor: d.perDayMinor,
  spentTodayMinor: d.spentTodayMinor,
  spentMonthMinor: d.spentMonthMinor,
  weekDates: d.weekDates,
  weekSpentMinor: d.weekSpentMinor,
  weekFuture: d.weekFuture,
  todayKey: d.todayKey,
  currencyCode: d.currencyCode,
  currencyExponent: d.currencyExponent,
  updatedAtMillis: d.updatedAtMillis,
  hidden: hidden,
);

/// Equal for two snapshots that would draw the same widget (the hide flag included).
String todayKey(WidgetTodayData d) => [
  d.leftTodayMinor,
  d.perDayMinor,
  d.spentTodayMinor,
  d.spentMonthMinor,
  d.weekDates.join(','),
  d.weekSpentMinor.join(','),
  d.weekFuture.join(','),
  d.todayKey,
  d.currencyCode,
  d.currencyExponent,
  d.updatedAtMillis,
  d.hidden,
].join('|');
