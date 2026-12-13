import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import 'prefs.dart';

/// How an unlock attempt ended.
enum AuthOutcome {
  /// Fingerprint, face or PIN accepted.
  success,

  /// The person dismissed the prompt or it timed out. Try again is offered.
  cancelled,

  /// The phone has no screen lock set, so there is nothing to ask.
  notSet,

  /// Anything else (hardware busy, too many tries). Try again later.
  failed,
}

/// The device screen lock, behind a seam so tests and previews can fake it.
abstract class AppAuth {
  /// Whether the phone can authenticate at all (a screen lock is set).
  Future<bool> available();

  Future<AuthOutcome> authenticate(String reason);
}

class LocalAuthAppAuth implements AppAuth {
  final _auth = LocalAuthentication();

  @override
  Future<bool> available() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<AuthOutcome> authenticate(String reason) async {
    try {
      // Biometrics first, the device PIN / pattern as the fallback.
      final ok = await _auth.authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
      return ok ? AuthOutcome.success : AuthOutcome.cancelled;
    } on LocalAuthException catch (e) {
      return switch (e.code) {
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.timeout ||
        LocalAuthExceptionCode.systemCanceled => AuthOutcome.cancelled,
        LocalAuthExceptionCode.noCredentialsSet ||
        LocalAuthExceptionCode.noBiometricsEnrolled ||
        LocalAuthExceptionCode.noBiometricHardware => AuthOutcome.notSet,
        _ => AuthOutcome.failed,
      };
    } catch (_) {
      return AuthOutcome.failed;
    }
  }
}

/// Overridden in tests.
final appAuthProvider = Provider<AppAuth>((ref) => LocalAuthAppAuth());

/// [appLockDelayProvider] value for "lock when the screen turns off": leaving
/// the app for another one never locks, only the screen going dark does.
const lockOnScreenOff = -1;

/// True while the app is locked. Starts locked when the lock is on. Goes
/// back to locked when the app returns from the background after at least
/// the chosen delay.
class AppLockController extends Notifier<bool> {
  DateTime? _away;

  @override
  bool build() => ref.read(appLockEnabledProvider);

  void onLifecycle(AppLifecycleState s, {DateTime? now}) {
    final at = now ?? DateTime.now();
    if (!ref.read(appLockEnabledProvider)) {
      _away = null;
      if (state) state = false;
      return;
    }
    switch (s) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        // Count from the first moment out of sight.
        _away ??= at;
      case AppLifecycleState.resumed:
        final since = _away;
        _away = null;
        final delay = ref.read(appLockDelayProvider);
        if (since != null &&
            delay != lockOnScreenOff &&
            at.difference(since) >= Duration(minutes: delay)) {
          state = true;
        }
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  /// True when the app is out of sight for at least the chosen delay but has not yet been told it came back: the lock
  /// is due and will show on resume. A push tap or widget button reaches Dart (`onNewIntent`) before that resume is
  /// handled, so it must not open its screen while this is true (the lock comes first). False when the lock is off,
  /// already showing (use the locked state), or not yet due.
  bool isLockDue({DateTime? now}) {
    final since = _away;
    if (since == null || !ref.read(appLockEnabledProvider)) return false;
    final delay = ref.read(appLockDelayProvider);
    if (delay == lockOnScreenOff) return false;
    return (now ?? DateTime.now()).difference(since) >= Duration(minutes: delay);
  }

  /// The screen went dark. Only matters for the "screen turns off" choice;
  /// the other choices count time spent out of the app.
  void onScreenOff() {
    if (ref.read(appLockEnabledProvider) &&
        ref.read(appLockDelayProvider) == lockOnScreenOff) {
      state = true;
    }
  }

  void unlock() => state = false;
  void lock() => state = true;
}

final appLockedProvider = NotifierProvider<AppLockController, bool>(
  AppLockController.new,
);
