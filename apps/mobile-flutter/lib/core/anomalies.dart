import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/anomalies_api.dart';
import 'api/api_error.dart';
import 'api/idempotency.dart';
import 'api/models.dart';
import 'providers.dart';

final anomaliesApiProvider = Provider<AnomaliesApi>(
  (ref) => AnomaliesApi(ref.watch(reviewApiProvider).call),
);

/// What one answer came to: [tagged] says whether a report left its tag on the expense (null when the server does not
/// say; false for this_was_me and dismiss).
class AnomalyOutcome {
  const AnomalyOutcome({this.tagged, required this.answer});
  final bool? tagged;
  final AnomalyAnswer answer;
}

/// Thrown by [AnomaliesNotifier.answer] when the alert's last answer has not been saved yet.
class AnomalyBusyException implements Exception {
  const AnomalyBusyException();
  static const message =
      'Still saving your last answer. Try again in a moment.';
}

/// The inbox: open alerts first, then the answered ones. An answer shows at once and is sent at once; if the send
/// fails the row goes back to what it was and the error is thrown. The last answer wins on the server, so an answered
/// alert can be answered again. Reloaded by the `anomalies` realtime event.
class AnomaliesNotifier extends AsyncNotifier<AnomalyPage> {
  static const pageSize = 30;

  /// The server never returns more than this in one answer (a bigger limit is a 400).
  static const serverMaxLimit = 50;

  /// Alerts whose answer is on its way, with the status shown for it meanwhile. A reload overlays these so the row
  /// does not flicker back to open.
  final Map<String, AnomalyStatus> _saving = {};

  /// The key of an answer that failed for lack of a network, so tapping the same answer again is the same request and
  /// the server applies it once. Dropped as soon as the server has answered, either way.
  final Map<String, ({AnomalyAnswer answer, String key})> _retry = {};

  /// Bumped when an answer finishes, so a reload that began earlier knows its page is out of date.
  int _gen = 0;
  bool _loadingMore = false;

  /// Counts rebuilds. An answer started before one (Disconnect, a different key) must not touch what came after.
  int _epoch = 0;

  @override
  Future<AnomalyPage> build() {
    // A rebuild (Disconnect, a different key) starts clean: nothing of the old account's answers is kept.
    _epoch++;
    // Also when the state is dropped, a moment before the rebuild runs: whatever is in flight is the old account's.
    ref.onDispose(() => _epoch++);
    _saving.clear();
    _retry.clear();
    _loadingMore = false;
    return ref.watch(anomaliesApiProvider).list(limit: pageSize);
  }

  AnomaliesApi get _api => ref.read(anomaliesApiProvider);

  /// The page with the answers still on their way laid over it, so a row does not flip back to open under a reload.
  AnomalyPage _overlay(AnomalyPage page) {
    var out = page;
    for (final e in _saving.entries) {
      out = _set(out, e.key, e.value);
    }
    return out;
  }

  /// Reloads what is on screen (at least the first page), in pieces the server accepts. A failure throws and leaves
  /// what is on screen; with nothing on screen it becomes the error state.
  Future<void> refresh({bool again = true}) async {
    final gen = _gen;
    final epoch = _epoch;
    final want = state.value?.items.length ?? pageSize;
    try {
      final target = want < pageSize ? pageSize : want;
      final items = <Anomaly>[];
      final seen = <String>{};
      AnomalyPage? last;
      // Never more pieces than the target needs (plus slack for rows seen twice), so a misbehaving server cannot loop it.
      var pieces = 0;
      while (items.length < target && pieces++ < target ~/ serverMaxLimit + 3) {
        // The client is read again for every piece: after Disconnect or a new key nothing more goes out for the old one.
        if (!ref.mounted || epoch != _epoch) return;
        final take = (target - items.length) < serverMaxLimit
            ? target - items.length
            : serverMaxLimit;
        last = await ref
            .read(anomaliesApiProvider)
            .list(skip: items.length, limit: take);
        if (!ref.mounted || epoch != _epoch) return;
        if (last.items.isEmpty) break;
        // Skip paging can see a row twice when one moves between pieces.
        var added = 0;
        for (final a in last.items) {
          if (seen.add(a.id)) {
            items.add(a);
            added++;
          }
        }
        if (added == 0 || !last.hasMoreAfter(items.length)) break;
      }
      // An answer finished while this loaded, so the page may show it still open: load once more.
      if (gen != _gen) {
        if (again) await refresh(again: false);
        return;
      }
      state = AsyncData(
        _overlay(
          AnomalyPage(
            items: items,
            total: last?.total ?? items.length,
            openCount: last?.openCount ?? 0,
          ),
        ),
      );
    } catch (e, st) {
      if (ref.mounted && epoch == _epoch && !state.hasValue) {
        state = AsyncError(e, st);
      }
      rethrow;
    }
  }

  Future<void> loadMore() async {
    final first = state.value;
    if (first == null || !first.hasMore || _loadingMore) return;
    _loadingMore = true;
    final epoch = _epoch;
    final AnomalyPage more;
    try {
      more = await _api.list(skip: first.items.length, limit: pageSize);
    } finally {
      if (epoch == _epoch) _loadingMore = false;
    }
    if (!ref.mounted || epoch != _epoch) return;
    // Merge into what is on screen now: an answer may have landed during the fetch.
    final page = state.value ?? first;
    final have = {for (final a in page.items) a.id};
    state = AsyncData(
      _overlay(
        page.copyWith(
          items: [
            ...page.items,
            for (final a in more.items)
              if (!have.contains(a.id)) a,
          ],
          total: more.total,
          openCount: more.openCount,
        ),
      ),
    );
  }

  /// Shows the answer now and sends it now. Throws [AnomalyBusyException] while the alert's last answer is still on its
  /// way, and the server's error if the send fails (the row is put back first).
  Future<AnomalyOutcome> answer(Anomaly a, AnomalyAnswer answer) async {
    final page = state.value;
    if (page == null) throw const AnomalyBusyException();
    if (_saving.containsKey(a.id)) throw const AnomalyBusyException();
    final api = _api;
    final container = ref.container;
    final epoch = _epoch;
    final kept = _retry[a.id];
    final key = kept != null && kept.answer == answer
        ? kept.key
        : newIdempotencyKey();
    _saving[a.id] = answer.status;
    state = AsyncData(_set(page, a.id, answer.status));
    try {
      final reply = await api.answer(a.id, answer, idempotencyKey: key);
      if (epoch != _epoch) {
        // The screen was left, or the account changed: leave this notifier's state alone, but the Plan tile's count
        // still needs to read the server again.
        container.invalidate(anomalyOpenCountProvider);
        return AnomalyOutcome(tagged: reply.tagged, answer: answer);
      }
      _saving.remove(a.id);
      _retry.remove(a.id);
      _gen++;
      if (ref.mounted) {
        // Keep the server's row (its resolved time) in place of the guess.
        final now = state.value;
        if (now != null) {
          state = AsyncData(
            now.copyWith(
              items: [
                for (final x in now.items) x.id == a.id ? reply.anomaly : x,
              ],
            ),
          );
        }
      }
      // The Plan tile's count, even if this screen has been left meanwhile.
      container.invalidate(anomalyOpenCountProvider);
      return AnomalyOutcome(tagged: reply.tagged, answer: answer);
    } catch (e) {
      if (epoch == _epoch) {
        _saving.remove(a.id);
        _gen++;
        // Only a failure to reach the server may be retried with the same key; any answer from it ends the request.
        final network = e is ApiException && e.isNetwork;
        if (network) {
          _retry[a.id] = (answer: answer, key: key);
        } else {
          _retry.remove(a.id);
        }
        if (ref.mounted) {
          // Put the original row back, unless something has changed it since.
          final now = state.value;
          if (now != null) {
            state = AsyncData(_restore(now, a, answer.status));
          }
          // The request may have reached the server before the connection dropped: read the truth again.
          if (network) {
            unawaited(refresh().then<void>((_) {}, onError: (Object _) {}));
          }
        }
      }
      rethrow;
    }
  }

  /// Puts [original] back where the optimistic [shown] status still is.
  static AnomalyPage _restore(
    AnomalyPage page,
    Anomaly original,
    AnomalyStatus shown,
  ) {
    var open = page.openCount;
    final items = [
      for (final x in page.items)
        if (x.id == original.id && x.status == shown)
          () {
            if (x.isOpen) open--;
            if (original.isOpen) open++;
            return original;
          }()
        else
          x,
    ];
    return page.copyWith(items: items, openCount: open < 0 ? 0 : open);
  }

  bool isSaving(String id) => _saving.containsKey(id);

  static AnomalyPage _set(AnomalyPage page, String id, AnomalyStatus status) {
    var open = page.openCount;
    final items = [
      for (final a in page.items)
        if (a.id == id && a.status != status)
          () {
            if (a.isOpen) open--;
            if (status == AnomalyStatus.open) open++;
            return a.withStatus(status, resolvedAt: DateTime.now());
          }()
        else
          a,
    ];
    return page.copyWith(items: items, openCount: open < 0 ? 0 : open);
  }
}

final anomaliesProvider =
    AsyncNotifierProvider.autoDispose<AnomaliesNotifier, AnomalyPage>(
      AnomaliesNotifier.new,
    );

/// How many alerts wait, for the Plan tile. Loads when Plan opens; refreshed by the `anomalies` realtime event.
final anomalyOpenCountProvider = FutureProvider.autoDispose<int>((ref) async {
  final page = await ref
      .watch(anomaliesApiProvider)
      .list(status: 'open', limit: 1);
  return page.openCount;
});

/// The alerts switch and the muted categories.
class AnomalySettingsNotifier extends AsyncNotifier<AnomalySettings> {
  @override
  Future<AnomalySettings> build() => ref.watch(anomaliesApiProvider).settings();

  /// Sends only what moved. [key] is one idempotency key per user action, kept across a retry.
  Future<AnomalySettings> save({
    bool? enabled,
    List<String> add = const [],
    List<String> remove = const [],
    String? key,
  }) async {
    final saved = await ref
        .read(anomaliesApiProvider)
        .changeSettings(
          enabled: enabled,
          add: add,
          remove: remove,
          idempotencyKey: key ?? newIdempotencyKey(),
        );
    if (ref.mounted) state = AsyncData(saved);
    return saved;
  }
}

final anomalySettingsProvider =
    AsyncNotifierProvider.autoDispose<AnomalySettingsNotifier, AnomalySettings>(
      AnomalySettingsNotifier.new,
    );

/// How far back [findAnomalyTransaction] looks, in days, and how many pages of 100 it reads per window.
const anomalyLookupDays = 60;
const _lookupPages = 5;

/// Finds the expense an alert is about. The server has no read by id, so this lists the alert's category around the
/// day it was raised (3 days, then [anomalyLookupDays]) a few pages deep and matches the id. Null when it is not in
/// the last [anomalyLookupDays] days: older, dated in the future (the list hides those) or deleted.
Future<LedgerTransaction?> findAnomalyTransaction(
  TransactionFetcher Function() fetcher,
  Anomaly a, {
  bool Function()? isCurrent,
}) async {
  final id = a.transactionId;
  if (id == null) return null;
  final to = a.createdAt.add(const Duration(days: 1));
  for (final back in const [3, anomalyLookupDays]) {
    for (var pageNo = 0; pageNo < _lookupPages; pageNo++) {
      if (isCurrent != null && !isCurrent()) return null;
      final page = await fetcher()(
        skip: pageNo * 100,
        limit: 100,
        category: a.category,
        dateFrom: a.createdAt.subtract(Duration(days: back)),
        dateTo: to,
      );
      for (final t in page.data) {
        if (t.id == id) return t;
      }
      if (page.data.length < 100 || (pageNo + 1) * 100 >= page.total) break;
    }
  }
  return null;
}
