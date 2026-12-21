import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/error_text.dart';
import 'api/idempotency.dart';
import 'api/review_models.dart';
import 'kept_messages.dart';
import 'offline/save_runner.dart';
import 'providers.dart';
import 'realtime/realtime_dispatcher.dart';

enum ReviewAct { confirm, remove }

/// Where a confirm or remove is: [waiting] on the Undo snackbar, [sending] (the server call is out), or [sent] (done,
/// hidden until the inbox stops listing the row).
enum ReviewPhase { waiting, sending, sent }

class ReviewPendingEntry {
  const ReviewPendingEntry({required this.act, required this.phase, required this.swiped});
  final ReviewAct act;
  final ReviewPhase phase;

  /// Removed by a swipe: the row leaves the tree at once instead of collapsing.
  final bool swiped;

  ReviewPendingEntry withPhase(ReviewPhase p) => ReviewPendingEntry(act: act, phase: p, swiped: swiped);
}

class _Batch {
  _Batch(this.items, this.act, this.messenger, this.bar, this.generation);
  final int generation;
  final List<InboxItem> items;
  final ReviewAct act;
  final ScaffoldMessengerState messenger;
  final ScaffoldFeatureController<SnackBar, SnackBarClosedReason> bar;
  bool started = false;
  bool undone = false;
}

/// The confirms and removes of Review that are waiting for their Undo window or on their way to the server (audit D1).
/// App level and kept alive: they used to live in the Review screen's State, so leaving and coming back showed the rows
/// again and a second tap sent a second request (confirm after remove is a 404; remove after confirm deletes the
/// confirmed payment). The inbox is filtered through [state], leaving Review sends at once ([flushWaiting]), and a
/// repeat action on an id already tracked is ignored ([claim]).
class ReviewPending extends Notifier<Map<String, ReviewPendingEntry>> {
  final List<_Batch> _batches = [];

  /// One key per id and action, kept across Undo so a retry of the same action reuses it. The API does not read it
  /// (the header does nothing); a confirm or remove is repeat-safe by the route.
  final Map<String, String> _keys = {};
  bool _alive = true;

  /// Bumped by every build: a reset (another account) makes a running [_send] stop before it sends the next row.
  int _generation = 0;

  @override
  Map<String, ReviewPendingEntry> build() {
    _alive = true;
    _generation++;
    _batches.clear();
    _keys.clear();
    ref.onDispose(() {
      _alive = false;
      // A running send of the old account stops at once (before the provider is read again).
      _generation++;
    });
    return const {};
  }

  /// Starts tracking [items]; returns the ones that were not tracked yet (the rest are ignored).
  List<InboxItem> claim(List<InboxItem> items, ReviewAct act, {bool swiped = false}) {
    final fresh = items.where((t) => !state.containsKey(t.id)).toList();
    if (fresh.isEmpty) return fresh;
    state = {
      ...state,
      for (final t in fresh) t.id: ReviewPendingEntry(act: act, phase: ReviewPhase.waiting, swiped: swiped),
    };
    return fresh;
  }

  /// Ties the Undo snackbar [bar] to [items] (already claimed). Its closing sends them, or puts them back on Undo.
  void hold(List<InboxItem> items, ReviewAct act, ScaffoldMessengerState messenger, ScaffoldFeatureController<SnackBar, SnackBarClosedReason> bar) {
    final batch = _Batch(items, act, messenger, bar, _generation);
    _batches.add(batch);
    bar.closed.then((reason) {
      if (batch.started) return;
      if (reason == SnackBarClosedReason.action) {
        batch.undone = true;
        _batches.remove(batch);
        final ids = items.map((t) => t.id).toSet();
        if (_alive) state = {for (final e in state.entries) if (!(ids.contains(e.key) && e.value.phase == ReviewPhase.waiting)) e.key: e.value};
        return;
      }
      unawaited(_send(batch));
    });
  }

  /// Leaving Review: send everything still waiting now, and close the Undo bars (their Undo would do nothing).
  void flushWaiting() {
    if (!_alive) return;
    for (final b in [..._batches]) {
      if (b.started || b.undone || b.generation != _generation) continue;
      final messenger = b.messenger;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (messenger.mounted) b.bar.close();
      });
      unawaited(_send(b));
    }
  }

  /// Forgets rows the server no longer lists (the inbox [listed] ids it just answered).
  void prune(Set<String> listed) {
    if (!state.values.any((e) => e.phase == ReviewPhase.sent)) return;
    state = {for (final e in state.entries) if (e.value.phase != ReviewPhase.sent || listed.contains(e.key)) e.key: e.value};
  }

  void _set(Iterable<String> ids, ReviewPhase? phase) {
    if (!_alive) return;
    final next = {...state};
    for (final id in ids) {
      if (!next.containsKey(id)) continue;
      phase == null ? next.remove(id) : next[id] = next[id]!.withPhase(phase);
    }
    state = next;
  }

  Future<void> _send(_Batch b) async {
    if (b.started || !_alive || b.generation != _generation) return;
    b.started = true;
    _batches.remove(b);
    final generation = _generation;
    final ids = b.items.map((t) => t.id);
    _set(ids, ReviewPhase.sending);
    final api = ref.read(reviewApiProvider);
    final native = ref.read(captureNativeProvider);
    final runner = ref.read(saveRunnerProvider);
    final dispatcher = ref.read(realtimeDispatcherProvider);
    var failed = 0;
    Object? lastError;
    // The whole send is one batch: its writes refresh once, when the last one is done.
    await dispatcher.batch(() async {
      for (final t in b.items) {
        if (generation != _generation) return;
        final keyName = '${b.act.name}:${t.id}';
        final key = _keys.putIfAbsent(keyName, newIdempotencyKey);
        try {
          // The shared save helper: a weak connection is retried, a remove that finds the row already gone counts as done,
          // and every error is caught.
          final outcome = await runner.run<void>(
            () => b.act == ReviewAct.confirm
                ? api.confirm(t.id, idempotencyKey: key)
                : api.removeCaptured(t.id, idempotencyKey: key),
            deleting: b.act != ReviewAct.confirm,
          );
          if (generation != _generation) return;
          switch (outcome) {
            case Saved<void>():
              break;
            case SaveFailed<void>(:final error):
              throw error;
            case SaveOffline<void>(:final error):
              throw error;
            case SaveConflict<void>(:final error):
              throw error;
          }
          _keys.remove(keyName);
          unawaited(forgetMessage(native, t.capture?.id));
          _set([t.id], ReviewPhase.sent);
        } catch (e) {
          if (generation != _generation) return;
          failed++;
          lastError = e;
          // Released, so the row returns and nothing is silently lost.
          _set([t.id], null);
        }
      }
    });
    if (generation != _generation) return;
    if (failed > 0 && b.messenger.mounted) {
      final what = failed == 1 ? '1 payment' : '$failed payments';
      final verbNow = b.act == ReviewAct.confirm ? 'confirm' : 'remove';
      b.messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              "Couldn't $verbNow $what. ${errorText(lastError, fallback: 'Try again.')} "
              "${failed == 1 ? "It's" : "They're"} back in Review.",
            ),
          ),
        );
    }
    // The API client refreshed what the sends changed (one round for the batch): wait for it. A failed row sent nothing
    // that was seen, so ask once more to bring it back from the server's list.
    if (failed > 0) {
      await dispatcher.afterWrite(const [Resource.transactions]);
    } else {
      await dispatcher.settled();
    }
    if (!_alive || generation != _generation) return;
    // The fresh inbox no longer lists what was confirmed; with no inbox loaded the next open reads it anew.
    if (!ref.read(reviewInboxProvider.exists)) {
      state = {for (final e in state.entries) if (e.value.phase != ReviewPhase.sent) e.key: e.value};
    } else {
      final v = ref.read(reviewInboxProvider);
      if (v is AsyncData<Inbox> && !v.isLoading) {
        prune({...v.value.needsReview.map((t) => t.id), ...v.value.couldntMatch.map((c) => c.id)});
      }
    }
  }
}

final reviewPendingProvider = NotifierProvider<ReviewPending, Map<String, ReviewPendingEntry>>(ReviewPending.new);
