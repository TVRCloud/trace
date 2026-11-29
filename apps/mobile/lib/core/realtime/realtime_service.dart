import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_error.dart';
import '../providers.dart';
import 'realtime_dispatcher.dart';
import 'sse.dart';

/// The HTTP side of realtime, behind an interface so tests use fakes.
abstract class RealtimeTransport {
  /// Server-Sent Events. Completes when the server closes the stream, errors
  /// on failure (an [ApiException] where it is an HTTP problem); cancelling
  /// the subscription closes the connection.
  Stream<RealtimeEvent> events();

  /// Resources changed since [since] (epoch ms) and the server clock.
  Future<({int now, List<String> changed})> changes({int? since});
}

class ApiRealtimeTransport implements RealtimeTransport {
  ApiRealtimeTransport(this._read);
  final Ref _read;

  @override
  Stream<RealtimeEvent> events() =>
      SseParser.bind(_read.read(reviewApiProvider).eventStream())
          .map(RealtimeEvent.fromFrame)
          .where((e) => e != null)
          .cast<RealtimeEvent>();

  @override
  Future<({int now, List<String> changed})> changes({int? since}) =>
      _read.read(reviewApiProvider).changes(since: since);
}

/// Test seam, like transactionFetcherProvider.
final realtimeTransportProvider = Provider<RealtimeTransport>(
  (ref) => ApiRealtimeTransport(ref),
);

enum RealtimeStatus {
  /// Stream open and the server said ready.
  live,

  /// SSE is failing; checking /changes on a timer.
  polling,

  /// Not running (background, signed out, rejected key) or reconnecting.
  offline,
}

class RealtimeStatusNotifier extends Notifier<RealtimeStatus> {
  @override
  RealtimeStatus build() => RealtimeStatus.offline;
  void set(RealtimeStatus s) {
    if (state != s) state = s;
  }
}

final realtimeStatusProvider =
    NotifierProvider<RealtimeStatusNotifier, RealtimeStatus>(
      RealtimeStatusNotifier.new,
    );

class RealtimeTimings {
  const RealtimeTimings({
    this.backoffBase = const Duration(seconds: 1),
    this.backoffCap = const Duration(seconds: 30),
    this.readyTimeout = const Duration(seconds: 10),
    this.pollEvery = const Duration(seconds: 25),
    this.sseRetryWhilePolling = const Duration(minutes: 2),
    this.maxSseFailures = 3,
  });
  final Duration backoffBase;
  final Duration backoffCap;
  final Duration readyTimeout;
  final Duration pollEvery;
  final Duration sseRetryWhilePolling;
  final int maxSseFailures;
}

/// 1s, 2s, 4s ... capped (30s).
Duration backoffDelay(
  int failures, {
  Duration base = const Duration(seconds: 1),
  Duration cap = const Duration(seconds: 30),
}) {
  var d = base;
  for (var i = 1; i < failures && d < cap; i++) {
    d *= 2;
  }
  return d > cap ? cap : d;
}

/// Keeps the app in step with the server while it is in the foreground and
/// signed in: SSE first, polling /changes when SSE keeps failing. Never
/// throws; all outcomes are status changes and dispatcher requests.
class RealtimeService {
  RealtimeService({
    required this.transport,
    required this.dispatcher,
    required this.onStatus,
    this.timings = const RealtimeTimings(),
  });

  final RealtimeTransport transport;
  final RealtimeDispatcher dispatcher;
  final void Function(RealtimeStatus) onStatus;
  final RealtimeTimings timings;

  final _events = StreamController<RealtimeEvent>.broadcast();

  /// Every event the server sent while connected.
  Stream<RealtimeEvent> get events => _events.stream;

  bool _session = false;
  bool _foreground = true;
  int _gen = 0;
  bool _running = false;
  int? _lastNow;
  Timer? _sleepTimer;
  Completer<void>? _sleeping;
  void Function()? _abortConnection;

  bool get running => _running;

  /// Call whenever the session or foreground state changes.
  void update({required bool session, required bool foreground}) {
    _session = session;
    _foreground = foreground;
    final want = session && foreground;
    if (want && !_running) {
      _start();
    } else if (!want && _running) {
      _stop();
    }
  }

  /// Drops the open connection and starts a new one with whatever credentials are current (a different key was just
  /// stored): the old stream must not keep delivering the old account's events. Does nothing while signed out or in
  /// the background; the next sign-in or resume starts it as usual.
  void restart() {
    _stop();
    if (_session && _foreground) _start();
  }

  /// Back in the foreground: refresh now (and restart if it had stopped).
  void resumed() {
    if (!_session) return;
    dispatcher.requestFull();
    if (!_running) _start();
  }

  void dispose() {
    _stop();
    _events.close();
  }

  void _start() {
    _running = true;
    final gen = ++_gen;
    unawaited(_run(gen).catchError((Object _) {}));
  }

  void _stop() {
    _running = false;
    _gen++;
    _sleepTimer?.cancel();
    _abortConnection?.call();
    final s = _sleeping;
    if (s != null && !s.isCompleted) s.complete();
    onStatus(RealtimeStatus.offline);
  }

  bool _alive(int gen) => gen == _gen && _running;

  Future<void> _sleep(Duration d) {
    final c = _sleeping = Completer<void>();
    _sleepTimer = Timer(d, () {
      if (!c.isCompleted) c.complete();
    });
    return c.future;
  }

  void _pauseUnauthorized(int gen) {
    if (gen != _gen) return;
    // The key was rejected: stop quietly. The screens' own requests surface
    // the error; the next resume or sign-in tries again.
    _running = false;
    _gen++;
    onStatus(RealtimeStatus.offline);
  }

  Future<void> _run(int gen) async {
    var failures = 0;
    while (_alive(gen)) {
      final result = await _connectOnce(gen);
      if (!_alive(gen)) return;
      if (result == _Outcome.unauthorized) return _pauseUnauthorized(gen);
      if (result == _Outcome.ended) {
        failures = 0;
        onStatus(RealtimeStatus.offline);
        continue; // server closes about every minute: reconnect at once
      }
      failures++;
      if (failures >= timings.maxSseFailures) {
        final unauthorized = await _pollUntilRetry(gen);
        if (unauthorized) return _pauseUnauthorized(gen);
        failures = 0;
        continue;
      }
      onStatus(RealtimeStatus.offline);
      await _sleep(
        backoffDelay(
          failures,
          base: timings.backoffBase,
          cap: timings.backoffCap,
        ),
      );
    }
  }

  /// One SSE connection. [_Outcome.ended]: it reached `ready` and later
  /// closed. [_Outcome.failed]: error or never ready.
  Future<_Outcome> _connectOnce(int gen) async {
    var ready = false;
    final done = Completer<_Outcome>();
    StreamSubscription<RealtimeEvent>? sub;
    Timer? readyTimer;
    void finish(_Outcome o) {
      if (!done.isCompleted) done.complete(o);
    }

    _abortConnection = () => finish(_Outcome.failed);
    try {
      sub = transport.events().listen(
        (e) {
          if (!_alive(gen)) return finish(_Outcome.failed);
          _events.add(e);
          switch (e) {
            case RealtimeReady(:final now):
              ready = true;
              readyTimer?.cancel();
              onStatus(RealtimeStatus.live);
              unawaited(_catchUp(gen, now));
            case RealtimeDataChanged(:final resource):
              dispatcher.request([resource]);
            case RealtimePing():
              break;
          }
        },
        onError: (Object err) => finish(
          err is ApiException && err.isUnauthorized
              ? _Outcome.unauthorized
              : _Outcome.failed,
        ),
        onDone: () => finish(ready ? _Outcome.ended : _Outcome.failed),
        cancelOnError: true,
      );
      readyTimer = Timer(timings.readyTimeout, () => finish(_Outcome.failed));
      return await done.future;
    } catch (_) {
      return _Outcome.failed;
    } finally {
      readyTimer?.cancel();
      try {
        await sub?.cancel();
      } catch (_) {}
    }
  }

  /// After a (re)connect: refresh everything, and ask /changes what moved
  /// since the last clock we saw.
  Future<void> _catchUp(int gen, int? readyNow) async {
    final since = _lastNow;
    if (readyNow != null) _lastNow = readyNow;
    dispatcher.requestFull();
    if (since == null) return;
    try {
      final r = await transport.changes(since: since);
      if (!_alive(gen)) return;
      _lastNow = r.now;
      if (r.changed.isNotEmpty) dispatcher.request(r.changed);
    } catch (_) {
      // Covered by the full refresh above.
    }
  }

  /// Polls /changes until it is time to try SSE again. Returns true when the
  /// key was rejected.
  Future<bool> _pollUntilRetry(int gen) async {
    onStatus(RealtimeStatus.polling);
    dispatcher.requestFull();
    final started = DateTime.now();
    while (_alive(gen) &&
        DateTime.now().difference(started) < timings.sseRetryWhilePolling) {
      try {
        final since = _lastNow;
        final r = await transport.changes(since: since);
        if (!_alive(gen)) return false;
        _lastNow = r.now;
        if (since != null && r.changed.isNotEmpty) {
          dispatcher.request(r.changed);
        }
      } on ApiException catch (e) {
        if (e.isUnauthorized) return true;
      } catch (_) {
        // Offline: try again next tick.
      }
      if (!_alive(gen)) return false;
      await _sleep(timings.pollEvery);
    }
    return false;
  }
}

enum _Outcome { ended, failed, unauthorized }

final realtimeServiceProvider = Provider<RealtimeService>((ref) {
  final service = RealtimeService(
    transport: ref.watch(realtimeTransportProvider),
    dispatcher: ref.watch(realtimeDispatcherProvider),
    onStatus: (s) => Future.microtask(() {
      try {
        ref.read(realtimeStatusProvider.notifier).set(s);
      } catch (_) {} // disposed
    }),
  );
  ref.onDispose(service.dispose);
  return service;
});
