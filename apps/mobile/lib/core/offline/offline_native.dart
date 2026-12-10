import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The native side of offline saves and the session cache cookie (`OfflineChannel.kt`):
/// - the pending writes list, kept in a Keystore-encrypted file the WorkManager job reads too (never plain prefs);
/// - the unique, network-constrained WorkManager job that sends it while the app is closed;
/// - a short lease so the app and the job never send the list at the same moment;
/// - Better Auth's `session_data` cookie, kept beside the session token in encrypted native storage.
abstract class OfflineNative {
  /// The pending list as JSON text, or null when there is none.
  Future<String?> loadPending();
  Future<void> savePending(String json);
  Future<void> clearPending();

  /// Asks for the background send (unique work, needs a network, exponential backoff). Cancelled when the list empties.
  Future<void> schedulePending();
  Future<void> cancelPending();

  /// True when this caller may send the list now (no one else holds a fresh lease). [release] gives it back.
  Future<bool> lease();
  Future<void> release();

  /// Stores the `session_data` cookie pair (`name=value`), or removes it with null. Cleared with the session.
  Future<void> setSessionData(String? pair);
}

/// In memory: tests, and any platform without the native side (the list then lives as long as the app).
class MemoryOfflineNative implements OfflineNative {
  String? pending;
  String? sessionData;
  int schedules = 0;
  int cancels = 0;
  bool leased = false;

  @override
  Future<String?> loadPending() async => pending;
  @override
  Future<void> savePending(String json) async => pending = json;
  @override
  Future<void> clearPending() async => pending = null;
  @override
  Future<void> schedulePending() async => schedules++;
  @override
  Future<void> cancelPending() async => cancels++;
  @override
  Future<bool> lease() async {
    if (leased) return false;
    return leased = true;
  }

  @override
  Future<void> release() async => leased = false;
  @override
  Future<void> setSessionData(String? pair) async => sessionData = pair;
}

/// The Android bridge. Without the native side (a widget test, another platform) it falls back to memory.
class ChannelOfflineNative implements OfflineNative {
  static const _channel = MethodChannel('trace/offline');
  final _memory = MemoryOfflineNative();
  bool _native = true;

  Future<T?> _call<T>(
    String method,
    Object? args, {
    Future<T?> Function()? fallback,
  }) async {
    if (_native) {
      try {
        return await _channel.invokeMethod<T>(method, args);
      } on MissingPluginException {
        _native = false;
      }
    }
    return fallback == null ? null : fallback();
  }

  @override
  Future<String?> loadPending() =>
      _call<String>('loadPending', null, fallback: _memory.loadPending);
  @override
  Future<void> savePending(String json) => _call<void>(
    'savePending',
    json,
    fallback: () => _memory.savePending(json),
  );
  @override
  Future<void> clearPending() =>
      _call<void>('clearPending', null, fallback: _memory.clearPending);
  @override
  Future<void> schedulePending() =>
      _call<void>('schedulePending', null, fallback: _memory.schedulePending);
  @override
  Future<void> cancelPending() =>
      _call<void>('cancelPending', null, fallback: _memory.cancelPending);
  @override
  Future<bool> lease() async =>
      await _call<bool>('lease', 'app', fallback: _memory.lease) ?? false;
  @override
  Future<void> release() =>
      _call<void>('release', 'app', fallback: _memory.release);
  @override
  Future<void> setSessionData(String? pair) => _call<void>(
    'setSessionData',
    pair,
    fallback: () => _memory.setSessionData(pair),
  );
}

/// The native bridge in the app. Under `flutter test` there is no native side, and a channel call with no answer
/// would wait forever inside a widget test's fake clock, so tests get memory (and can override it).
final offlineNativeProvider = Provider<OfflineNative>(
  (ref) => Platform.environment.containsKey('FLUTTER_TEST') ? MemoryOfflineNative() : ChannelOfflineNative(),
);
