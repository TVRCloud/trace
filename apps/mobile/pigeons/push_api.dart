// Typed bridge for push notifications (ADR 0038, release 2). Regenerate with:
//   dart run pigeon --input pigeons/push_api.dart
//
// Firebase is started by hand in Kotlin (no Flutter plugin): the token and the system permission come through here.
// Dart owns "is push on" and registers the token with the server; native only hands it over and, when Firebase
// rotates it, registers it in the background with the stored session. Kept apart from the other APIs so none of them
// depends on Firebase.
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/core/native/push_api.g.dart',
    dartOptions: DartOptions(),
    kotlinOut: 'android/app/src/main/kotlin/com/trace/app/push/PushApi.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.trace.app.push',
      errorClassName: 'PushFlutterError',
    ),
    dartPackageName: 'expense_companion',
  ),
)
/// Where the Android notification permission stands.
enum PushPermission {
  /// Notifications can be shown.
  granted,

  /// Switched off for Trace in Android settings (or refused for good): only system settings can change it.
  denied,

  /// Android 13+, and the app may still show the system prompt.
  notAsked,

  /// Android 12 and older: no prompt exists and notifications are on. (Off there reads as [denied].)
  belowAndroid13,
}

/// The notification a tap opened the app with: its id (to mark it read) and its link (an app route such as `/plan`).
class PushOpened {
  PushOpened({required this.id, required this.link});
  String id;
  String link;
}

@HostApi()
abstract class PushHostApi {
  /// True when this build has Firebase values (`android/firebase.properties`) and Google Play services work.
  bool isAvailable();

  PushPermission permissionState();

  /// True while native holds a Firebase token (push was set up and not torn down).
  bool hasStoredToken();

  /// A short name for this phone (its model, 60 characters at most) for the server's list of endpoints.
  String deviceLabel();

  /// Shows the system prompt (Android 13+) and answers the state after it. Call only from a tap.
  @async
  PushPermission requestPermission();

  /// The Firebase token, or null when push is unavailable. Switches token creation on.
  @async
  String? getToken();

  /// Forgets the token (Firebase and the stored copy) and switches token creation off.
  @async
  void deleteToken();

  /// Tells native whose pushes this phone may show: it keeps a short one-way mark of [userId] (null forgets it) and drops
  /// any push that carries another person's mark (or none).
  void setUser(String? userId);

  /// Opens Trace's page in Android's notification settings (also where channels are muted).
  void openSystemSettings();

  /// The notification a tap opened the app with, once.
  PushOpened? takeOpened();
}

@FlutterApi()
abstract class PushEventsApi {
  /// A notification was tapped while the app was running.
  void onOpened();
}
