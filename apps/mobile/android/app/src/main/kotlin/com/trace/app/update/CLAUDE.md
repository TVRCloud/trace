# Update (Kotlin)
Purpose: hands a downloaded and verified APK to Android's PackageInstaller and manages the private update folder.

## Files
- UpdateHostApiImpl.kt: Pigeon host API for updates.
- UpdateInstaller.kt: install session, `InstallResultReceiver`, install-error note, update folder handling.
- UpdateApi.g.kt: generated; never edit.

## Talks to
- Flutter: Pigeon `UpdateHostApi` (`pigeons/update_api.dart`); Dart side is `lib/core/update.dart` and `lib/core/native/`.
- Android: `PackageInstaller`, the "Install unknown apps" permission (`REQUEST_INSTALL_PACKAGES` in the manifest).

## Rules and gotchas
- Dart downloads and checks SHA-256; Kotlin only installs. The installer accepts only files inside the app's private update folder.
- The APK is deleted as soon as the installer has its own copy and on every failure.
- Android asks the person to confirm; the APK must carry the same signing key.
- One task in Recents after an update: `MainActivity` is `singleTask` and keeps `taskAffinity=""`. The installer's Open button starts the app with its own intent and `FLAG_ACTIVITY_NEW_TASK`; with `singleTop` that made a second task, so Recents showed two Trace entries. `singleTask` finds the task whose root is `MainActivity` by component. The empty affinity stays against task hijacking (StrandHogg) on Android 9 and 10 (minSdk 26). `onNewIntent` already handles the widget and push intents. Not yet checked on a real phone (manual row in `docs/updates.md`).
- `REQUEST_INSTALL_PACKAGES` is why this app is sideload-only. Details: `docs/updates.md`, `docs/security.md`.

## Tests
- No Kotlin unit tests for this package. Dart side: `test/update_test.dart`. Manual rows U1 to U10 in `docs/updates.md`.

## Last changed
PR #17 (in-app update).
