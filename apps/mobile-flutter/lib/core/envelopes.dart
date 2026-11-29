import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:convert';

import 'api/api_error.dart';
import 'api/envelopes_api.dart';
import 'api/idempotency.dart';
import 'providers.dart';

final envelopesApiProvider = Provider<EnvelopesApi>(
  (ref) => EnvelopesApi(ref.watch(reviewApiProvider)),
);

/// The month the Envelopes screen shows: the first day of that month.
class EnvelopesMonth extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  void shift(int months) => state = DateTime(state.year, state.month + months);
}

final envelopesMonthProvider = NotifierProvider<EnvelopesMonth, DateTime>(
  EnvelopesMonth.new,
);

/// One month's envelope plan (`YYYY-MM`). Invalidated by the `envelopes` and `transactions` realtime resources
/// (spending moves what is left) and after every write.
final envelopesProvider = FutureProvider.autoDispose
    .family<EnvelopePlan, String>((ref, month) {
      return ref.watch(envelopesApiProvider).plan(month);
    });

/// True when the server definitely refused the request, so its Idempotency-Key is finished with: a 4xx with an
/// error code that is not [IDEMPOTENCY_CONFLICT] (that one means the first try may have worked), not a rate
/// limit and not a rejected key. A timeout, a dropped connection or a 5xx is not a refusal: the write may have
/// been applied, so the same key must be sent again.
bool isDefiniteRefusal(Object e) {
  if (e is! ApiException) return false;
  final status = e.status ?? 0;
  if (status < 400 || status >= 500) return false;
  // A body that is not the API's own envelope (a proxy's page) says nothing about whether the server acted, and a
  // 408 or 425 came from something in between.
  if (e.code.isEmpty ||
      e.code == 'IDEMPOTENCY_CONFLICT' ||
      e.code == 'BAD_RESPONSE' ||
      status == 408 ||
      status == 425) {
    return false;
  }
  return !(e.isUnauthorized || e.isRateLimited || e.isNetwork);
}

/// True when a write ended without an answer that says whether it happened: no connection, a timeout, a server
/// error, or the conflict the server answers while an earlier try of the same key is unsettled.
bool isUncertainOutcome(Object e) {
  if (e is! ApiException) return false;
  final status = e.status ?? 0;
  return e.isNetwork ||
      status >= 500 ||
      status == 408 ||
      status == 425 ||
      // A 4xx whose body is not the API's own envelope (a proxy's page): nothing says whether the server acted.
      (status >= 400 && e.code == 'BAD_RESPONSE') ||
      e.code == 'IDEMPOTENCY_CONFLICT';
}

/// Another move is still being sent: only one runs at a time.
class MoveInFlight implements Exception {
  const MoveInFlight();
}

/// The Idempotency-Key of a MOVE, the one envelope write that adds rather than sets (sending it twice moves the
/// money twice). Assign, remove, income, settings and copy set a value outright or are guarded by the server, so
/// they send a fresh key every time and keep nothing here.
///
/// A move is found by its signature: the month, both categories, the amount and the overdraw flag, JSON encoded
/// (categories are free text, so joining with a separator could make two different moves look alike). The same
/// move retried after a dropped connection reuses its key. At most one move is in flight at a time, and a second
/// caller with the same signature (a sheet opened again, a repeat tap) gets the first call's own future instead of
/// sending a second request. The key is ended from the request's own future, never while that call is running:
/// by success or a definite 4xx refusal; a timeout, a dropped connection, a 5xx or a 409 conflict keeps it.
///
/// Keys live in memory for the session: after the app is killed mid-request the key is lost and the same move
/// would be sent with a new one (see the feature CLAUDE.md).
class MoveKeys {
  final _keys = <String, String>{};
  final _inflight = <String, Future<Object?>>{};

  static String signature({
    required String month,
    required String from,
    required String to,
    required int amount,
    required bool overdraw,
  }) => jsonEncode([month, from, to, amount, overdraw]);

  /// Signatures that still have a key, for tests.
  Iterable<String> get pending => _keys.keys;

  bool get moving => _inflight.isNotEmpty;

  /// The overdraw flag of a move for this month, pair and amount that was sent before and has not settled, or
  /// null when there is none. A move that is sent again must keep that flag (and so its key).
  bool? pendingOverdraw({
    required String month,
    required String from,
    required String to,
    required int amount,
  }) {
    for (final s in _keys.keys) {
      final p = jsonDecode(s) as List;
      if (p[0] == month && p[1] == from && p[2] == to && p[3] == amount) {
        return p[4] as bool;
      }
    }
    return null;
  }

  /// Sends [call] with the key for [signature], or joins the call already running for it. Throws [MoveInFlight]
  /// when a different move is running.
  Future<T> run<T>(String signature, Future<T> Function(String key) call) {
    final running = _inflight[signature];
    if (running != null) return running.then((v) => v as T);
    if (_inflight.isNotEmpty) return Future<T>.error(const MoveInFlight());
    final key = _keys.putIfAbsent(signature, newIdempotencyKey);
    final future = () async {
      // Let the entry below be recorded first, even if [call] throws before its first await.
      await null;
      try {
        final result = await call(key);
        _keys.remove(signature);
        return result as Object?;
      } catch (e) {
        if (isDefiniteRefusal(e)) _keys.remove(signature);
        rethrow;
      } finally {
        _inflight.remove(signature);
      }
    }();
    _inflight[signature] = future;
    return future.then((v) => v as T);
  }
}

/// Lives as long as the account (not the screen), so a retry after leaving and coming back keeps its key.
final moveKeysProvider = Provider<MoveKeys>((ref) => MoveKeys());

/// Months whose copy from the month before ended without an answer, for the session (cleared on Disconnect and a
/// new key). A retry that is told the month is not empty may mean that copy went through; the screen checks the
/// month has envelopes before it says so.
final uncertainCopiesProvider = Provider<Set<String>>((ref) => <String>{});
