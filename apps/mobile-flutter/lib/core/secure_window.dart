import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Keeps the window out of screenshots, screen recordings and the recent apps picture while a screen that shows
/// secrets is open (Android's `FLAG_SECURE`, set by `SecureWindowChannel.kt`).
abstract class SecureWindow {
  Future<void> set(bool on);
}

class DeviceSecureWindow implements SecureWindow {
  static const _channel = MethodChannel('expense_companion/secure_window');

  @override
  Future<void> set(bool on) async {
    try {
      await _channel.invokeMethod<void>('set', on);
    } on PlatformException {
      // No window to protect right now.
    } on MissingPluginException {
      // A test, or a platform without the native side.
    }
  }
}

final secureWindowProvider = Provider<SecureWindow>(
  (ref) => DeviceSecureWindow(),
);
