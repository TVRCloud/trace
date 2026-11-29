import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What Munshi needs from Android that has no plugin: this app's system settings page (to turn the microphone
/// back on), and, from the home screen's floating window, opening the full app or closing the window.
abstract class MunshiNative {
  /// Opens this app's page in the phone's Settings.
  Future<void> openAppSettings();

  /// Opens the full app (on [action]: "activity" or null for where it was) and closes the floating window.
  Future<void> openApp({String? action});

  /// Closes the floating window and returns to the home screen. Does nothing in the app itself.
  Future<void> closeQuick();
}

class ChannelMunshiNative implements MunshiNative {
  static const _channel = MethodChannel('expense_companion/munshi');

  Future<void> _call(String method, [Object? args]) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } catch (_) {
      // Best effort: nothing here may break the app.
    }
  }

  @override
  Future<void> openAppSettings() => _call('openAppSettings');

  @override
  Future<void> openApp({String? action}) => _call('openApp', {'action': action});

  @override
  Future<void> closeQuick() => _call('closeQuick');
}

final munshiNativeProvider = Provider<MunshiNative>((ref) => ChannelMunshiNative());
