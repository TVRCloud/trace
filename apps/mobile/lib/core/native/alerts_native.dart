import 'alerts_api.g.dart';

/// Seam over the Pigeon alerts API so the app and its tests never touch the platform channel directly.
abstract class AlertsNative {
  /// The switch is on and the phone lets this app post notifications.
  Future<bool> isEnabled();

  /// On asks for the notification permission when needed, then starts the background check. Off stops it and
  /// forgets what it knew. Returns whether it ended up on.
  Future<bool> setEnabled(bool on);

  /// The action a tapped alert notification opened the app with ("alerts"), once.
  Future<String?> takeLaunchAction();
}

class PigeonAlertsNative implements AlertsNative {
  PigeonAlertsNative([AlertsHostApi? api]) : _api = api ?? AlertsHostApi();
  final AlertsHostApi _api;

  @override
  Future<bool> isEnabled() => _api.isEnabled();
  @override
  Future<bool> setEnabled(bool on) => _api.setEnabled(on);
  @override
  Future<String?> takeLaunchAction() => _api.takeLaunchAction();
}

/// Used where there are no phone notifications: tests and previews.
class NoopAlertsNative implements AlertsNative {
  const NoopAlertsNative();
  @override
  Future<bool> isEnabled() async => false;
  @override
  Future<bool> setEnabled(bool on) async => false;
  @override
  Future<String?> takeLaunchAction() async => null;
}
