// Typed bridge for phone notifications of server alerts. Regenerate with:
//   dart run pigeon --input pigeons/alerts_api.dart
//
// Native polls the alerts list in the background and posts the system notifications; Dart only switches it on or
// off and learns what a tap on a notification asked for. Kept apart from the other bridges so none depends on it.
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/core/native/alerts_api.g.dart',
    dartOptions: DartOptions(),
    kotlinOut:
        'android/app/src/main/kotlin/app/trace/money/alerts/AlertsApi.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'app.trace.money.alerts',
      errorClassName: 'AlertsFlutterError',
    ),
    dartPackageName: 'expense_companion',
  ),
)
@HostApi()
abstract class AlertsHostApi {
  /// True when the switch is on AND the phone lets this app post notifications.
  bool isEnabled();

  /// On: asks for the notification permission if it is needed (Android 13 and later), then starts the background
  /// check. Off: stops it and forgets what it knew. Returns whether it ended up on.
  @async
  bool setEnabled(bool on);

  /// The action a tapped alert notification opened the app with ("alerts"), once, or null.
  String? takeLaunchAction();
}
