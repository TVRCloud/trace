import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'trace_config.dart';

/// Test seam: one `GET /api/config` (public), answering its `config` map or null when it could not tell.
typedef AppConfigLoader = Future<Map<String, Object?>?> Function();

final appConfigLoaderProvider = Provider<AppConfigLoader>(
  (ref) => () async {
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
          responseType: ResponseType.json,
          validateStatus: (s) => s != null && s >= 200 && s < 300,
        ),
      );
      final res = await dio.get<Object?>('$apiUrl/api/config');
      final body = res.data;
      final config = body is Map ? body['config'] : null;
      return config is Map ? config.cast<String, Object?>() : null;
    } on Object {
      return null;
    }
  },
);

/// The admin's app controls (ADR 0020), shared by the sign-in look and the screenshot policy (audit H4): one request
/// for both, kept for [ttl], and callers that ask at the same time share the request in flight. A failure is not
/// kept, so the next ask tries again.
class AppConfigCache {
  AppConfigCache(this._load, {this.ttl = const Duration(minutes: 5), DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppConfigLoader _load;
  final Duration ttl;
  final DateTime Function() _clock;

  Map<String, Object?>? _value;
  DateTime? _at;
  Future<Map<String, Object?>?>? _inFlight;

  /// How many requests actually went out (tests read this).
  int requests = 0;

  Future<Map<String, Object?>?> get() {
    final at = _at;
    if (_value != null && at != null && _clock().difference(at) < ttl) return Future.value(_value);
    return _inFlight ??= () async {
      try {
        requests++;
        final v = await _load();
        if (v != null) {
          _value = v;
          _at = _clock();
        }
        return v;
      } finally {
        _inFlight = null;
      }
    }();
  }
}

final appConfigProvider = Provider<AppConfigCache>((ref) => AppConfigCache(ref.watch(appConfigLoaderProvider)));
