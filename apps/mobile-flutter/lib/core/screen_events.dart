import 'package:flutter/services.dart';

/// "The screen turned off", pushed by ScreenOffChannel.kt. Silent where the
/// channel does not exist (tests, previews).
abstract final class ScreenEvents {
  static const _channel = MethodChannel('expense_companion/screen');

  static void listen(void Function() onScreenOff) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'screenOff') onScreenOff();
    });
  }

  static void stop() => _channel.setMethodCallHandler(null);
}
