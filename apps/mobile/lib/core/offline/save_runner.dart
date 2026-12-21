import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_error.dart';
import '../realtime/write_batch.dart';
import '../realtime/realtime_dispatcher.dart';
import '../realtime/write_resources.dart';
import 'write_recorder.dart';

/// How a save ended (ticket 56, ADR 0032).
sealed class SaveResult<T> {
  const SaveResult();
}

/// It went through. [value] is the server's answer, or null when it was settled another way: a repeated delete
/// answered "not found" (already gone), or a repeated edit answered 409 with exactly the values it sent.
final class Saved<T> extends SaveResult<T> {
  const Saved(this.value);
  final T? value;
}

/// The connection is gone or too weak: every try failed with a network error or a timeout. A timeout may have
/// reached the server, so this is never shown as "failed": the person can keep the entry here and send it later
/// ("Save when connection is back"), which settles it with the same id.
final class SaveOffline<T> extends SaveResult<T> {
  const SaveOffline(this.writes, this.error);

  /// What the last try sent, ready to queue as is.
  final List<RecordedWrite> writes;
  final ApiException error;

  /// True when at least one try timed out after it was sent (the server may already have it).
  bool get unknown => error.isTimeout;
}

/// The row changed on another device since the sheet was opened. [current] is the row as the server has it now.
final class SaveConflict<T> extends SaveResult<T> {
  const SaveConflict(this.current, this.error);
  final Map<String, Object?>? current;
  final ApiException error;
}

/// The server said no (a 4xx, a server error after the retries) or something else broke. [message] is fixed copy.
final class SaveFailed<T> extends SaveResult<T> {
  const SaveFailed(this.error);
  final Object error;

  String get message {
    final e = error;
    return e is ApiException
        ? e.plainMessage
        : 'Something went wrong. Try again.';
  }
}

/// The one save helper every write sheet uses (ticket 56):
/// - retries network errors, timeouts, 429 (after Retry-After) and 5xx up to [delays].length times (1, 2, 4 s plus
///   jitter) with the SAME request. The API does not read `Idempotency-Key` (the header is harmless and does nothing): a
///   retry is safe only where the route makes it so (a client-made id on create, `alreadyApplied` on an update with
///   `X-Base-Updated-At`, a repeated delete is a success, `X-Occurrence` on recurring post and skip);
/// - stops after about [budget] in all (each try is cut at what is left of it);
/// - calls `onSlow` after [slowAfter] so the button can say "Weak connection, still saving…";
/// - catches every error (not only [ApiException]), so the sheet's busy flag is always reset;
/// - a repeated delete that answers NOT_FOUND counts as done, and a repeated edit that answers 409 with the values it
///   sent counts as done too.
class SaveRunner {
  SaveRunner({
    this.delays = const [
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 4),
    ],
    this.budget = const Duration(seconds: 25),
    this.slowAfter = const Duration(seconds: 3),
    this.maxJitter = const Duration(milliseconds: 400),
    Future<void> Function(Duration)? sleep,
    Random? random,
    this.batcher,
    this.afterWrite,
  }) : _sleep = sleep ?? Future<void>.delayed,
       _random = random ?? Random();

  final List<Duration> delays;
  final Duration budget;
  final Duration slowAfter;
  final Duration maxJitter;
  final Future<void> Function(Duration) _sleep;
  final Random _random;

  /// Holds the writes' refreshes back until the save ends, so a save of several writes refreshes once (the app's
  /// `RealtimeDispatcher.batch`). Null in tests that do not look at refreshes.
  final Future<R> Function<R>(Future<R> Function() body)? batcher;

  /// Refreshes at once what a write changed, for a write counted by hand when no batch is open (the dispatcher's
  /// `afterWrite`). Null in tests that do not look at refreshes.
  final Future<void> Function(Iterable<String> resources)? afterWrite;

  /// A write that ended as done through an error answer (a repeated delete that says not found, a repeated edit that
  /// says 409 with the values it sent) made no 2xx for the API client to see: say what it changed.
  void _countAsWritten(Iterable<RecordedWrite> writes) {
    final batch = WriteBatch.current;
    for (final w in writes) {
      final changed = resourcesForWrite(w.method, w.path);
      if (batch != null) {
        batch.add(changed);
      } else if (changed.isNotEmpty) {
        final f = afterWrite;
        if (f != null) unawaited(f(changed));
      }
    }
  }

  /// Runs [attempt] (the sheet's API call, or calls) until it settles. [deleting] makes NOT_FOUND a success.
  Future<SaveResult<T>> run<T>(
    Future<T> Function() attempt, {
    void Function()? onSlow,
    bool deleting = false,
  }) {
    final b = batcher;
    if (b == null) return _run<T>(attempt, onSlow: onSlow, deleting: deleting);
    return b<SaveResult<T>>(() => _run<T>(attempt, onSlow: onSlow, deleting: deleting));
  }

  Future<SaveResult<T>> _run<T>(
    Future<T> Function() attempt, {
    void Function()? onSlow,
    bool deleting = false,
  }) async {
    final recorder = WriteRecorder();
    final clock = Stopwatch()..start();
    final slow = onSlow == null ? null : Timer(slowAfter, onSlow);
    try {
      ApiException? last;
      for (var i = 0; ; i++) {
        final left = budget - clock.elapsed;
        try {
          final value = await recorder
              .run(attempt)
              .timeout(
                left > Duration.zero ? left : const Duration(milliseconds: 1),
              );
          return Saved<T>(value);
        } on TimeoutException {
          last = const ApiException(code: 'TIMEOUT', message: '');
        } on ApiException catch (e) {
          if (deleting && e.code == 'NOT_FOUND') {
            _countAsWritten(recorder.writes);
            return Saved<T>(null);
          }
          // A stale edit (409 with `current`). A 409 without it is a rule the server enforces (a name already used,
          // a budget that exists): a plain refusal with the server's words.
          if (e.isConflict && e.current != null) {
            // A try before this one may have gone through with its answer lost: the server now has what was sent.
            if (i > 0 &&
                recorder.writes.isNotEmpty &&
                recorder.writes.every(
                  (w) => sentMatchesCurrent(w.body, e.current),
                )) {
              _countAsWritten(recorder.writes);
              return Saved<T>(null);
            }
            return SaveConflict<T>(e.current, e);
          }
          if (!_retryable(e)) return SaveFailed<T>(e);
          last = e;
        } catch (e) {
          return SaveFailed<T>(e);
        }
        if (i >= delays.length) break;
        var wait =
            delays[i] +
            Duration(
              milliseconds: _random.nextInt(maxJitter.inMilliseconds + 1),
            );
        final retryAfter = last.retryAfterSeconds;
        if (last.isRateLimited && retryAfter != null) {
          wait = Duration(seconds: retryAfter);
        }
        if (clock.elapsed + wait >= budget) break;
        await _sleep(wait);
      }
      if (last.isNetwork) return SaveOffline<T>(recorder.writes, last);
      return SaveFailed<T>(last);
    } finally {
      slow?.cancel();
    }
  }

  static bool _retryable(ApiException e) =>
      e.isNetwork || e.isRateLimited || (e.status ?? 0) >= 500;
}

/// Test seam: tests use short or zero waits.
final saveRunnerProvider = Provider<SaveRunner>(
  (ref) => SaveRunner(
    batcher: ref.read(realtimeDispatcherProvider).batch,
    afterWrite: ref.read(realtimeDispatcherProvider).afterWrite,
  ),
);

/// For a call site that keeps its own try/catch: runs [attempt] through [SaveRunner.run] and throws the error that
/// ended it (an [ApiException] for offline, conflict and refusals), or returns the value.
extension SaveRunnerOrThrow on SaveRunner {
  Future<T?> orThrow<T>(
    Future<T> Function() attempt, {
    bool deleting = false,
    void Function()? onSlow,
  }) async {
    final r = await run<T>(attempt, deleting: deleting, onSlow: onSlow);
    return switch (r) {
      Saved<T>(:final value) => value,
      SaveOffline<T>(:final error) => throw error,
      SaveConflict<T>(:final error) => throw error,
      SaveFailed<T>(:final error) => throw error,
    };
  }
}
