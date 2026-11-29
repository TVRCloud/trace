import 'widget_api.g.dart';

export 'widget_api.g.dart'
    show
        WidgetData,
        WidgetMonthData,
        WidgetMonthRow,
        WidgetRecentData,
        WidgetRecentRow;

/// Seam over the Pigeon widget API so the app and its tests never touch the platform channel directly. Every call
/// is best effort: the widget is a convenience and must never break the app.
abstract class WidgetNative {
  /// Stores [data] (encrypted, native side) and redraws the widgets.
  Future<void> update(WidgetData data);

  /// Stores the Recent activity rows (encrypted, native side); skipped there with no such widget placed.
  Future<void> updateRecent(WidgetRecentData data);

  /// Stores the This month figures (encrypted, native side); skipped there with no such widget placed.
  Future<void> updateMonth(WidgetMonthData data);

  /// The biggest Spent layout placed (0 none, 1 to 4).
  Future<int> spentTier();

  /// Changes only the privacy flags of what is stored.
  Future<void> setFlags({required bool hidden});

  /// Deletes every widget's stored numbers (Disconnect).
  Future<void> clear();

  /// The action a widget opened the app with ("add", "income", "transfer", "activity" or "budgets"), once.
  Future<String?> takeLaunchAction();
}

class PigeonWidgetNative implements WidgetNative {
  PigeonWidgetNative([WidgetHostApi? api]) : _api = api ?? WidgetHostApi();
  final WidgetHostApi _api;

  @override
  Future<void> update(WidgetData data) => _api.update(data);
  @override
  Future<void> updateRecent(WidgetRecentData data) => _api.updateRecent(data);
  @override
  Future<void> updateMonth(WidgetMonthData data) => _api.updateMonth(data);
  @override
  Future<int> spentTier() => _api.spentTier();
  @override
  Future<void> setFlags({required bool hidden}) => _api.setFlags(hidden);
  @override
  Future<void> clear() => _api.clear();
  @override
  Future<String?> takeLaunchAction() => _api.takeLaunchAction();
}

/// Used where there is no widget: tests and previews.
class NoopWidgetNative implements WidgetNative {
  const NoopWidgetNative();
  @override
  Future<void> update(WidgetData data) async {}
  @override
  Future<void> updateRecent(WidgetRecentData data) async {}
  @override
  Future<void> updateMonth(WidgetMonthData data) async {}
  @override
  Future<int> spentTier() async => 0;
  @override
  Future<void> setFlags({required bool hidden}) async {}
  @override
  Future<void> clear() async {}
  @override
  Future<String?> takeLaunchAction() async => null;
}
