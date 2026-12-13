import 'push_api.g.dart';

export 'push_api.g.dart' show PushOpened, PushPermission;

/// Seam over the Pigeon push API (Firebase on the native side) so the app and its tests never touch the platform channel.
abstract class PushNative {
  /// This build has Firebase values and Google Play services work.
  Future<bool> isAvailable();

  Future<PushPermission> permissionState();

  /// Native still holds a Firebase token.
  Future<bool> hasStoredToken();

  /// A short name for this phone (its model).
  Future<String> deviceLabel();

  /// The system prompt (Android 13+); answers the state after it. Only from a tap.
  Future<PushPermission> requestPermission();

  /// The Firebase token, or null when push is unavailable.
  Future<String?> getToken();

  /// Forgets the token (Firebase and the stored copy).
  Future<void> deleteToken();

  /// Whose pushes this phone may show (null forgets). Pushes marked for anyone else are dropped on the phone.
  Future<void> setUser(String? userId);

  /// Trace's page in Android's notification settings.
  Future<void> openSystemSettings();

  /// The notification a tap opened the app with, once.
  Future<PushOpened?> takeOpened();
}

class PigeonPushNative implements PushNative {
  PigeonPushNative([PushHostApi? api]) : _api = api ?? PushHostApi();
  final PushHostApi _api;

  @override
  Future<bool> isAvailable() async => _api.isAvailable();
  @override
  Future<PushPermission> permissionState() async => _api.permissionState();
  @override
  Future<bool> hasStoredToken() async => _api.hasStoredToken();
  @override
  Future<String> deviceLabel() async => _api.deviceLabel();
  @override
  Future<PushPermission> requestPermission() => _api.requestPermission();
  @override
  Future<String?> getToken() => _api.getToken();
  @override
  Future<void> deleteToken() => _api.deleteToken();
  @override
  Future<void> setUser(String? userId) => _api.setUser(userId);
  @override
  Future<void> openSystemSettings() async => _api.openSystemSettings();
  @override
  Future<PushOpened?> takeOpened() async => _api.takeOpened();
}

/// Where there is no push: other platforms, tests and previews. Always unavailable.
class NoopPushNative implements PushNative {
  const NoopPushNative();
  @override
  Future<bool> isAvailable() async => false;
  @override
  Future<PushPermission> permissionState() async => PushPermission.denied;
  @override
  Future<bool> hasStoredToken() async => false;
  @override
  Future<String> deviceLabel() async => 'Phone';
  @override
  Future<PushPermission> requestPermission() async => PushPermission.denied;
  @override
  Future<String?> getToken() async => null;
  @override
  Future<void> deleteToken() async {}
  @override
  Future<void> setUser(String? userId) async {}
  @override
  Future<void> openSystemSettings() async {}
  @override
  Future<PushOpened?> takeOpened() async => null;
}

/// Receives "a notification was tapped" from Kotlin while the app runs.
class PushEvents implements PushEventsApi {
  PushEvents(this._onOpened);
  final void Function() _onOpened;

  void register() => PushEventsApi.setUp(this);

  @override
  void onOpened() => _onOpened();
}
