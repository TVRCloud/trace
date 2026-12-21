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
        'android/app/src/main/kotlin/com/trace/app/widget/WidgetApi.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.trace.app.widget',
      errorClassName: 'WidgetFlutterError',
    ),
    dartPackageName: 'expense_companion',
  ),
)
/// What the Today widget draws. Amounts are minor units of [currencyCode]. Raw figures only: the widget picks its words.
class WidgetTodayData {
  WidgetTodayData({
    this.leftTodayMinor,
    this.perDayMinor,
    required this.spentTodayMinor,
    required this.spentMonthMinor,
    required this.weekDates,
    required this.weekSpentMinor,
    required this.weekFuture,
    required this.todayKey,
    required this.currencyCode,
    required this.currencyExponent,
    required this.updatedAtMillis,
    required this.hidden,
  });

  /// Left to spend today (negative when past today's amount); null with no plan and no daily limit.
  int? leftTodayMinor;

  /// Today's amount (the daily limit when one is set, else the plan's per-day figure); null with leftTodayMinor.
  int? perDayMinor;
  int spentTodayMinor;
  int spentMonthMinor;

  /// This week's 7 days (yyyy-MM-dd), from the person's week start, with spend and whether each is after today.
  List<String> weekDates;
  List<int> weekSpentMinor;
  List<bool> weekFuture;
  String todayKey;
  String currencyCode;

  /// Digits after the point for [currencyCode] (0 for JPY, 3 for KWD, 2 for most).
  int currencyExponent;

  /// When these numbers came from the server (not from the saved copy).
  int updatedAtMillis;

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

@HostApi()
abstract class WidgetHostApi {
  /// Stores the Today widget's figures (encrypted) and redraws it. Skipped with no Today widget placed.
  void updateToday(WidgetTodayData data);

  /// True when the launcher can pin a widget from the app and no Today widget is placed yet.
  bool canPinToday();

  /// Asks the launcher to pin the Today widget. Returns whether the request was shown.
  bool requestPinToday();

  /// Stores the Recent activity rows (encrypted) and redraws that widget. Skipped with no such widget placed.
  void updateRecent(WidgetRecentData data);

  /// Changes only the privacy flag (Hide balance) of everything stored and redraws. Does nothing without stored numbers.
  void setFlags(bool hidden);

  /// Deletes every widget's numbers (Disconnect): the widgets then say "Not connected".
  void clear();

  /// The action the widget's button opened the app with ("add", "income", "transfer", "activity" or "budgets"),
  /// once, or null.
  String? takeLaunchAction();
}
