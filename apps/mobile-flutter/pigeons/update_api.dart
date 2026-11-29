// Typed bridge for in-app updates. Regenerate with:
//   dart run pigeon --input pigeons/update_api.dart
//
// Dart downloads the APK into the folder native gives it and checks the
// SHA-256; native hands the file to Android's PackageInstaller. Kept apart
// from capture_api.dart so the capture pipeline never depends on updates.
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/core/native/update_api.g.dart',
    dartOptions: DartOptions(),
    kotlinOut:
        'android/app/src/main/kotlin/app/trace/money/update/UpdateApi.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'app.trace.money.update',
      errorClassName: 'UpdateFlutterError',
    ),
    dartPackageName: 'expense_companion',
  ),
)
@HostApi()
abstract class UpdateHostApi {
  /// Whether this app may install packages ("Install unknown apps").
  @async
  bool canInstallPackages();

  /// Opens the system screen where the person allows installs from this app.
  void openInstallPermissionSettings();

  /// A fresh, empty path for the downloaded APK inside the app's private
  /// cache. Anything left from an earlier download is removed first.
  @async
  String prepareUpdateFile();

  /// Hands the APK at [path] to the system installer. Returns once the
  /// install session is committed (Android then asks the person to confirm).
  /// The file is deleted as soon as the installer has its own copy.
  @async
  void installUpdate(String path);

  /// Deletes every leftover under the update folder. Returns how many files
  /// were removed.
  @async
  int clearUpdateFiles();

  /// The reason the last install attempt failed (already worded for the
  /// person), once, or null. Read after returning to the app.
  @async
  String? takeInstallError();
}
