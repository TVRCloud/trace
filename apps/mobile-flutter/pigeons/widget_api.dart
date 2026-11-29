// Typed bridge for the home screen widget. Regenerate with:
//   dart run pigeon --input pigeons/widget_api.dart
//
// Dart owns the numbers and the privacy choices; native keeps them encrypted and draws the widget. Kept apart
// from capture_api.dart and update_api.dart so neither depends on the widget.
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/core/native/widget_api.g.dart',
    dartOptions: DartOptions(),
    kotlinOut:
        'android/app/src/main/kotlin/app/trace/money/widget/WidgetApi.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'app.trace.money.widget',
      errorClassName: 'WidgetFlutterError',
    ),
    dartPackageName: 'expense_companion',
  ),
)
/// What the widget draws. Amounts are minor units (paise, cents, yen) of [currencyCode], with [currencyExponent] digits after the point.
class WidgetData {
  WidgetData({
    this.leftTodayMinor,
    this.dailyLimitMinor,
    required this.spentMonthMinor,
    required this.currencyCode,
    required this.currencyExponent,
    required this.alertAtPercent,
    required this.updatedAtMillis,
    required this.dayKey,
    required this.hidden,
  });

  /// Left to spend today under the daily limit, null with no daily limit (or a paused one).
  int? leftTodayMinor;
  int? dailyLimitMinor;
  int spentMonthMinor;
  String currencyCode;

  /// Digits after the point for [currencyCode] (0 for JPY, 3 for KWD, 2 for most).
  int currencyExponent;

  /// Percent of the limit at which the bar turns amber.
  int alertAtPercent;

  /// When these numbers came from the server (not from the saved copy).
  int updatedAtMillis;

  /// The phone's local day the numbers were written on (yyyy-MM-dd).
  String dayKey;

  /// Hide balance is on: the widget shows no amounts. The app lock does not hide them.
  bool hidden;
}

/// One transaction on the Recent activity widget. [amountMinor] is positive; [kind] is expense, income or transfer.
class WidgetRecentRow {
  WidgetRecentRow({
    required this.title,
    required this.category,
    required this.dayKey,
    required this.amountMinor,
    required this.kind,
  });

  String title;
  String category;

  /// The phone's local day of the transaction (yyyy-MM-dd).
  String dayKey;
  int amountMinor;
  String kind;
}

/// What the Recent activity widget draws: the newest transactions, newest first (at most 8).
class WidgetRecentData {
  WidgetRecentData({
    required this.rows,
    required this.currencyCode,
    required this.currencyExponent,
    required this.updatedAtMillis,
    required this.hidden,
  });

  List<WidgetRecentRow> rows;
  String currencyCode;
  int currencyExponent;
  int updatedAtMillis;
  bool hidden;
}

/// One of today's expenses on the Spent widget. [amountMinor] is positive.
class WidgetMonthRow {
  WidgetMonthRow({required this.title, required this.category, required this.amountMinor});

  String title;
  String category;
  int amountMinor;
}

/// What the Spent widget (the `Month*` classes keep their names) draws: today's spending, big, and this month's under
/// it. [spentTodayMinor] is `spendLimit.today.spent` of `GET /home` (what Left today counts: this local day's expenses,
/// recurring payments and the limit's excluded categories left out, transfers never in); null when the server sends no
/// `spendLimit`, then the widget shows the month alone.
class WidgetMonthData {
  WidgetMonthData({
    this.spentTodayMinor,
    required this.spentMonthMinor,
    required this.currencyCode,
    required this.currencyExponent,
    required this.updatedAtMillis,
    required this.dayKey,
    required this.monthKey,
    required this.hidden,
    this.leftTodayMinor,
    this.dailyLimitMinor,
    required this.alertAtPercent,
    required this.rows,
    required this.rowsComplete,
    required this.week,
  });

  int? spentTodayMinor;
  int spentMonthMinor;
  String currencyCode;
  int currencyExponent;
  int updatedAtMillis;

  /// The phone's local day the numbers were written on (yyyy-MM-dd): on a later day "spent today" reads as zero.
  String dayKey;

  /// The phone's local month the numbers were written in (yyyy-MM): in a later month "spent this month" reads as zero.
  String monthKey;
  bool hidden;

  /// What Left today holds: null with no daily limit (or while it is paused), so no bar.
  int? leftTodayMinor;
  int? dailyLimitMinor;
  int alertAtPercent;

  /// Today's expenses (at most 20, from the 20 newest transactions the app asks Home for) and whether they are all of
  /// today's (then biggest first, "Biggest today"; else newest first, "Latest today").
  List<WidgetMonthRow> rows;
  bool rowsComplete;

  /// The expense of each of the last days of this month up to today, oldest first, at most 7; empty when not asked for.
  List<int> week;
}

@HostApi()
abstract class WidgetHostApi {
  /// Stores [data] (encrypted) and redraws the widgets.
  void update(WidgetData data);

  /// Stores the Recent activity rows (encrypted) and redraws that widget. Skipped with no such widget placed.
  void updateRecent(WidgetRecentData data);

  /// Stores the Spent figures (today and this month) (encrypted) and redraws that widget. Skipped with no such widget placed.
  void updateMonth(WidgetMonthData data);

  /// The biggest Spent layout placed (0 none, 1 to 4). From tier 3 the app also fetches the last days, so the strip is
  /// filled; the background job reads the same value.
  int spentTier();

  /// Changes only the privacy flag (Hide balance) of everything stored and redraws. Does nothing without stored numbers.
  void setFlags(bool hidden);

  /// Deletes every widget's numbers (Disconnect): the widgets then say "Not connected".
  void clear();

  /// The action the widget's button opened the app with ("add", "income", "transfer", "activity" or "budgets"),
  /// once, or null.
  String? takeLaunchAction();
}
