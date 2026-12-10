import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth/app_config.dart';
import 'prefs.dart';
import 'secure_window.dart';

/// Whether screenshots and screen recording are allowed in the app. The admin sets it on the web (app control
/// `screenshots_allowed`, ADR 0020) and the app reads it from the public `GET /api/config`. When it is off the whole
/// window is private (`FLAG_SECURE`): no screenshots, no recording, a blank picture in the recent apps.
const _kScreenshotsAllowed = 'pref.screenshotsAllowed.v1';

/// Test seam: how the app asks the server. Null means "could not tell" (offline, slow, bad answer).
typedef ScreenshotPolicyFetcher = Future<bool?> Function();

final screenshotPolicyFetcherProvider = Provider<ScreenshotPolicyFetcher>(
  (ref) => () async {
    // One shared `GET /api/config` with the sign-in look, kept a few minutes (audit H4).
    final config = await ref.read(appConfigProvider).get();
    final value = config?['screenshots_allowed'];
    return value is bool ? value : null;
  },
);

/// The policy in force. Starts from the last value saved on the phone (allowed the very first time, the admin default),
/// so a block applies from the first frame of the next launch without waiting for the network; a refresh from the
/// server updates it. A failed refresh keeps what it has: it never loosens a block because the network is down.
class ScreenshotPolicy extends Notifier<bool> {
  @override
  bool build() => ref.read(prefsProvider)?.getBool(_kScreenshotsAllowed) ?? true;

  /// Puts the current value on the window. Called at start-up and after every refresh.
  Future<void> apply() => ref.read(secureWindowProvider).set(!state);

  Future<void> refresh() async {
    final fetched = await ref.read(screenshotPolicyFetcherProvider)();
    if (fetched == null) return;
    state = fetched;
    unawaited(ref.read(prefsProvider)?.setBool(_kScreenshotsAllowed, fetched));
    await apply();
  }
}

final screenshotPolicyProvider = NotifierProvider<ScreenshotPolicy, bool>(ScreenshotPolicy.new);
