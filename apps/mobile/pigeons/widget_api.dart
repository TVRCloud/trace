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

@HostApi()
abstract class WidgetHostApi {
  /// Stores [data] (encrypted) and redraws the widgets.
  void update(WidgetData data);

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
