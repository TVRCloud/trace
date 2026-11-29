import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What this platform can do natively. The UI asks this instead of checking the operating system, so a new platform
/// (macOS, Windows) is one more constructor here, not a hunt through the screens.
///
/// Android is the full set. Every other platform starts with none of the native extras and gets one back only when its
/// native side exists.
@immutable
class PlatformCapabilities {
  const PlatformCapabilities({
    this.smsCapture = true,
    this.notificationCapture = true,
    this.apkUpdate = true,
    this.batteryHelp = true,
    this.quickWindow = true,
    this.secureWindow = true,
    this.widgets = true,
    this.phoneAlerts = true,
    this.screenOffLock = true,
  });

  /// Everything Android offers.
  /// Android has everything except phone alerts: Trace has no notifications feed yet, so the switch would do nothing.
  const PlatformCapabilities.android() : this(phoneAlerts: false);

  /// Manual add, CSV import and Bank sync only: no automatic capture, no native extras.
  const PlatformCapabilities.basic()
    : smsCapture = false,
      notificationCapture = false,
      apkUpdate = false,
      batteryHelp = false,
      quickWindow = false,
      secureWindow = false,
      widgets = false,
      phoneAlerts = false,
      screenOffLock = false;

  factory PlatformCapabilities.forPlatform(TargetPlatform platform) =>
      platform == TargetPlatform.android
      ? const PlatformCapabilities.android()
      : const PlatformCapabilities.basic();

  /// Bank SMS read on the phone.
  final bool smsCapture;

  /// Bank-app notifications read on the phone.
  final bool notificationCapture;

  /// The app can download and install its own update (a sideloaded APK).
  final bool apkUpdate;

  /// The phone's maker may stop background work, with a settings page to allow it.
  final bool batteryHelp;

  /// Munshi's floating window over the home screen.
  final bool quickWindow;

  /// The window can be marked private (no screenshots, a blank recent-apps picture).
  final bool secureWindow;

  /// Home screen widgets fed by the app.
  final bool widgets;

  /// Server alerts as phone notifications, checked in the background.
  final bool phoneAlerts;

  /// The app can hear the screen turning off, so the app lock can lock then.
  final bool screenOffLock;

  /// Any capture channel at all.
  bool get autoCapture => smsCapture || notificationCapture;
}

/// Overridden in `main()` from the running platform. The default is the full Android set, so tests and previews keep
/// every row.
final platformCapabilitiesProvider = Provider<PlatformCapabilities>(
  (ref) => const PlatformCapabilities.android(),
);
