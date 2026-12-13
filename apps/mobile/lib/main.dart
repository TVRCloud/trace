import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/auth/session.dart';
import 'core/currencies.dart';
import 'core/private_files.dart';
import 'core/home.dart';
import 'core/native/capture_native.dart';
import 'core/platform_capabilities.dart';
import 'core/prefs.dart';
import 'core/update.dart';
import 'core/update_models.dart';
import 'core/native/push_native.dart';
import 'core/native/widget_native.dart';
import 'core/push.dart';
import 'core/widget_sync.dart';
import 'core/telemetry/reporter.dart';
import 'core/version.dart';
import 'core/providers.dart';
import 'core/realtime/realtime_dispatcher.dart';
import 'features/onboarding/onboarding_store.dart';
import 'shared/screen_error.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // First, so an error while the app starts is reported too (release builds only).
  await initTelemetry();
  // A widget that throws while it builds shows the crash screen (Retry, Go home, a reference), not a red or grey box.
  installCrashBoundary();
  final caps = PlatformCapabilities.forPlatform(defaultTargetPlatform);
  final native = PigeonCaptureNative();
  // Read the saved home data now so the first frame can show it; runs
  // while the Keystore check below is in flight.
  final homeCache = PrefsHomeCache.load(native);
  final tourDone = loadOnboardingDone();
  // Nothing is drawn until runApp, so a slow or stuck native reply (Keystore /
  // encrypted prefs warm-up) would leave only the dark launch theme on
  // screen. Cap the wait; a late answer still updates the session below.
  final status = native.credentialStatus();
  var connected = false;
  var settled = false;
  try {
    connected = (await status.timeout(const Duration(seconds: 2))).connected;
    settled = true;
  } on TimeoutException {
    // Start at Connect; switched to Home if the reply says we're connected.
  } catch (_) {
    // Native side unavailable (should not happen on device): start at Connect.
    settled = true;
  }

  HomeCache cache;
  try {
    cache = await homeCache;
  } catch (_) {
    cache = MemoryHomeCache(); // storage unavailable: just no instant copy
  }

  final onboardingSeen = await tourDone;
  SharedPreferences? prefs;
  try {
    prefs = await SharedPreferences.getInstance();
  } catch (_) {
    // Preferences fall back to defaults for this run.
  }

  restoreBaseCurrency(prefs);
  unawaited(removeRetiredPrefs(prefs));

  // After an update: remove the downloaded APK and anything else it left.
  final updateNative = PigeonUpdateNative();
  if (prefs != null && caps.apkUpdate) {
    await runUpdateCleanup(
      prefs: prefs,
      native: updateNative,
      currentBuild: buildOf(appVersion),
      currentVersion: appVersion.split('+').first,
    );
  }

  final container = ProviderContainer(
    overrides: [
      captureNativeProvider.overrideWithValue(native),
      homeCacheProvider.overrideWithValue(cache),
      prefsProvider.overrideWithValue(prefs),
      platformCapabilitiesProvider.overrideWithValue(caps),
      // A bridge only where its native side exists; the others keep their no-op defaults.
      if (caps.apkUpdate) updateNativeProvider.overrideWithValue(updateNative),
      if (caps.widgets) widgetNativeProvider.overrideWithValue(PigeonWidgetNative()),
      if (caps.push) pushNativeProvider.overrideWithValue(PigeonPushNative()),
      sessionProvider.overrideWith(() => Session(connected)),
      sessionSettledProvider.overrideWith(() => SessionSettled(settled)),
      onboardingDoneProvider.overrideWith(() => OnboardingDone(onboardingSeen || connected)),
    ],
    // No automatic retries: a 401/429 must not be hammered.
    retry: (_, _) => null,
  );
  // Files made for sharing (CSV exports, backups, the share sheet's copies) are not kept: remove any a closed app left
  // in its cache.
  // Only what is a day old: a share still in flight when the app was closed is not destroyed. Disconnect wipes it all.
  unawaited(wipePrivateFiles(olderThan: const Duration(hours: 24)));
  // A tap on a push notification while the app runs: ask native what it opened.
  if (caps.push) PushEvents(() => unawaited(container.read(pushLaunchProvider.notifier).check())).register();
  OutboxEvents(() {
    container.read(outboxTickProvider.notifier).bump();
    // A delivered capture changes Home and the inbox on the server.
    if (container.read(sessionProvider)) {
      container.read(realtimeDispatcherProvider).request(
        const [Resource.transactions, Resource.captures],
        delay: const Duration(seconds: 1),
      );
    }
  }).register();
  if (!settled) {
    // The session first, then "settled": a listener waiting on the answer sees the final session.
    status.then((s) {
      if (s.connected) {
        container.read(sessionProvider.notifier).set(true);
        unawaited(validateStoredSession(container));
      }
      container.read(sessionSettledProvider.notifier).settle();
    }, onError: (_) {
      container.read(sessionSettledProvider.notifier).settle();
    }).ignore();
  }

  // Saves kept after a session ended expire after 72 hours.
  unawaited(expireKeptSaves(container));
  // A stored cookie is checked with the server in the background: never holds the first frame.
  if (connected) unawaited(validateStoredSession(container));
  runApp(UncontrolledProviderScope(container: container, child: const TraceApp(showSplash: true)));
}
