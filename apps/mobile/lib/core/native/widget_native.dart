import 'widget_api.g.dart';

export 'widget_api.g.dart'
    show
        WidgetTodayData,
        WidgetRecentData,
        WidgetRecentRow;

/// Seam over the Pigeon widget API so the app and its tests never touch the platform channel directly. Every call
/// is best effort: the widget is a convenience and must never break the app.
abstract class WidgetNative {
  /// Stores the Today widget's numbers (encrypted, native side) and redraws it; skipped there with none placed.
  Future<void> updateToday(WidgetTodayData data);

  /// Whether the launcher can pin the Today widget from inside the app (never throws; false when unsure).
  Future<bool> canPinToday();

  /// Asks the launcher to pin the Today widget; the person confirms in the system's own sheet. False when refused.
  Future<bool> requestPinToday();

  /// Stores the Recent activity rows (encrypted, native side); skipped there with no such widget placed.
  Future<void> updateRecent(WidgetRecentData data);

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
  Future<void> updateToday(WidgetTodayData data) => _api.updateToday(data);
  @override
  Future<bool> canPinToday() async {
    try {
      return await _api.canPinToday();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> requestPinToday() async {
    try {
      return await _api.requestPinToday();
    } catch (_) {
      return false;
    }
  }
  @override
  Future<void> updateRecent(WidgetRecentData data) => _api.updateRecent(data);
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
  Future<void> updateToday(WidgetTodayData data) async {}
  @override
  Future<bool> canPinToday() async => false;
  @override
  Future<bool> requestPinToday() async => false;
  @override
  Future<void> updateRecent(WidgetRecentData data) async {}
  @override
  Future<void> setFlags({required bool hidden}) async {}
  @override
  Future<void> clear() async {}
  @override
  Future<String?> takeLaunchAction() async => null;
}
