import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/error_text.dart';
import 'api/api_error.dart';
import 'api/idempotency.dart';
import 'api/review_models.dart';
import 'kept_messages.dart';
import 'offline/save_runner.dart';
import 'providers.dart';
import 'realtime/realtime_dispatcher.dart';

enum ReviewAct { confirm, remove }

/// Where a confirm or remove is: [sending] (the server call is out) or [sent] (done, hidden until the inbox stops
/// listing the row).
enum ReviewPhase { sending, sent }

class ReviewPendingEntry {
  const ReviewPendingEntry({required this.act, required this.phase, required this.swiped});
  final ReviewAct act;
  final ReviewPhase phase;

  /// Removed by a swipe: the row leaves the tree at once instead of collapsing.
  final bool swiped;

  ReviewPendingEntry withPhase(ReviewPhase p) => ReviewPendingEntry(act: act, phase: p, swiped: swiped);
}

class _Batch {
  _Batch(this.items, this.act, this.messenger, this.generation);
  final int generation;
  final List<InboxItem> items;
  final ReviewAct act;
  final ScaffoldMessengerState messenger;

  /// The rows the server took (what an Undo reverses).
  final List<InboxItem> done = [];
  bool undoStarted = false;

  /// The snackbar now showing for this batch; a bar that was replaced by a newer one of the batch settles nothing.
  Object? bar;

  /// Completes when the send has ended, so an Undo tapped while it was in flight can wait for it.
  final Completer<void> finished = Completer<void>();
}

/// The confirms and removes of Review (audit D1). A confirm or remove is sent at once (a delayed commit lost the
/// action when the app was killed, and left the server and the screen out of step); Undo reverses it on the server
/// (`unconfirm` for a confirm, `restoreCaptured` for a remove). App level and kept alive, so leaving and coming back
/// still hides the row and a repeat action on an id already tracked is ignored ([claim]): a second request would 404 or
/// delete a confirmed payment. The inbox is filtered through [state].
class ReviewPending extends Notifier<Map<String, ReviewPendingEntry>> {
  /// One key per id and action, kept across a failed try so a retry of the same action reuses it. The API does not read
  /// it (the header does nothing); a confirm or remove is repeat-safe by the route.
  final Map<String, String> _keys = {};
  bool _alive = true;

  /// How often each id was released (its row came back): the screen puts it in the swipe widget's key, so a row that
  /// returns is a new widget even when the failure came before the old one left the tree.
  final Map<String, int> _returns = {};
  int returnsOf(String id) => _returns[id] ?? 0;

  /// Bumped by every build: a reset (another account) makes a running [_send] stop before it sends the next row.
  int _generation = 0;

  /// The Undo bar of ours on screen (set by [_show], cleared when it closes), so a later message hides only a bar
  /// that is the batch's own and never another batch's Undo.
  Object? _currentBar;
  _Batch? _currentBatch;

  void _hideOwn(_Batch b) {
    if (b.bar != null && b.bar == _currentBar && b.messenger.mounted) b.messenger.hideCurrentSnackBar();
  }

  @override
  Map<String, ReviewPendingEntry> build() {
    _alive = true;
    _generation++;
    _keys.clear();
    _returns.clear();
    ref.onDispose(() {
      // The old account's Undo bar must not stay up over the new account.
      final cur = _currentBatch;
      if (cur != null && cur.bar == _currentBar && cur.messenger.mounted) cur.messenger.hideCurrentSnackBar();
      _currentBar = null;
      _currentBatch = null;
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
      for (final t in fresh) t.id: ReviewPendingEntry(act: act, phase: ReviewPhase.sending, swiped: swiped),
    };
    return fresh;
  }

  /// Confirms or removes [items] now. The rows hide at once, the Undo snackbar shows, the send is one batch. Returns
  /// false when every id was already tracked (nothing is sent).
  bool commit(
    List<InboxItem> items,
    ReviewAct act,
    ScaffoldMessengerState messenger, {
    bool swiped = false,
    bool accessible = false,
  }) {
    final fresh = claim(items, act, swiped: swiped);
    if (fresh.isEmpty) return false;
    final batch = _Batch(fresh, act, messenger, _generation);
    final verb = act == ReviewAct.confirm ? 'Confirmed' : 'Removed';
    final label = fresh.length == 1
        ? '$verb ${fresh.first.title.isNotEmpty ? fresh.first.title : 'payment'}'
        : '$verb ${fresh.length} payments';
    messenger.hideCurrentSnackBar();
    _show(
      batch,
      SnackBar(
        // An action normally keeps the snackbar up; this one times out like any other, except under TalkBack or
        // switch access, where a timed Undo is hard to reach.
        persist: accessible,
        content: Text(label),
        action: SnackBarAction(label: 'Undo', onPressed: () => unawaited(_undo(batch))),
      ),
    );
    unawaited(_send(batch).whenComplete(() {
      if (!batch.finished.isCompleted) batch.finished.complete();
    }));
    return true;
  }

  /// Shows [bar] for [b] (which has an Undo). The kept raw messages of what went through are wiped when it closes
  /// without Undo (the 30-day limit is the backstop if the app dies first), so an Undo leaves them on the phone.
  void _show(_Batch b, SnackBar bar) {
    final c = b.messenger.showSnackBar(bar);
    b.bar = c;
    _currentBar = c;
    _currentBatch = b;
    c.closed.then((reason) async {
      if (_currentBar == c) {
        _currentBar = null;
        _currentBatch = null;
      }
      if (reason == SnackBarClosedReason.action || b.bar != c) return;
      await b.finished.future;
      if (!_alive || b.undoStarted) return;
      final native = ref.read(captureNativeProvider);
      for (final t in b.done) {
        unawaited(forgetMessage(native, t.capture?.id));
      }
    });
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
      if (phase == null) {
        next.remove(id);
        _returns[id] = returnsOf(id) + 1;
      } else {
        next[id] = next[id]!.withPhase(phase);
      }
    }
    state = next;
  }

  Future<void> _send(_Batch b) async {
    if (!_alive || b.generation != _generation) return;
    final generation = _generation;
    final api = ref.read(reviewApiProvider);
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
          b.done.add(t);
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
      final back = "${failed == 1 ? "It's" : "They're"} back in Review.";
      if (b.done.isEmpty || b.undoStarted) {
        // Nothing went through (or Undo is already asked for): a failed send has nothing to undo.
        _hideOwn(b);
        b.bar = null;
        b.messenger.showSnackBar(
          SnackBar(content: Text("Couldn't $verbNow $what. ${errorText(lastError, fallback: 'Try again.')} $back")),
        );
      } else {
        // Some went through: say so, and keep an Undo for those.
        final verbDone = b.act == ReviewAct.confirm ? 'Confirmed' : 'Removed';
        _hideOwn(b);
        _show(
          b,
          SnackBar(
            content: Text("$verbDone ${b.done.length}, couldn't $verbNow $failed. $back"),
            action: SnackBarAction(label: 'Undo', onPressed: () => unawaited(_undo(b))),
          ),
        );
      }
    }
    // The API client refreshed what the sends changed (one round for the batch): wait for it. A failed row sent nothing
    // that was seen, so ask once more to bring it back from the server's list.
    if (failed > 0) {
      await dispatcher.afterWrite(const [Resource.transactions]);
    } else {
      await dispatcher.settled();
    }
    _pruneFromInbox(generation);
  }

  void _pruneFromInbox(int generation) {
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

  /// Undo: reverses on the server what the batch sent (a confirm is `unconfirm`, a remove is `restore`). Tapped while the
  /// send is still in flight, it waits for the send to end, then reverses what went through. A row comes back only
  /// when the server took the undo and the inbox has been read again; a failed Undo leaves it hidden (the server still
  /// has it confirmed or removed) and says so.
  Future<void> _undo(_Batch b) async {
    if (b.undoStarted) return;
    b.undoStarted = true;
    await b.finished.future;
    if (!_alive || b.generation != _generation) return;
    final generation = _generation;
    final items = [...b.done];
    if (items.isEmpty) return;
    final api = ref.read(reviewApiProvider);
    final runner = ref.read(saveRunnerProvider);
    final dispatcher = ref.read(realtimeDispatcherProvider);
    final back = <String>[];
    var failed = 0;
    Object? lastError;
    await dispatcher.batch(() async {
      for (final t in items) {
        if (generation != _generation) return;
        final outcome = await runner.run<void>(
          () => b.act == ReviewAct.confirm ? api.unconfirm(t.id) : api.restoreCaptured(t.id),
        );
        if (generation != _generation) return;
        switch (outcome) {
          case Saved<void>():
            back.add(t.id);
          case SaveFailed<void>(:final error):
            failed++;
            lastError = error;
          case SaveOffline<void>(:final error):
            failed++;
            lastError = error;
          case SaveConflict<void>(:final error):
            failed++;
            lastError = error;
        }
      }
    });
    if (generation != _generation) return;
    if (failed > 0 && b.messenger.mounted) {
      _hideOwn(b);
      b.messenger.showSnackBar(SnackBar(content: Text("Couldn't undo. ${_undoReason(lastError)}")));
    }
    if (failed > 0) {
      // The rows the server still has confirmed or removed will not be undone: wipe their kept messages now, and read
      // the lists again (an Undo that timed out may have landed).
      final native = ref.read(captureNativeProvider);
      for (final t in items) {
        if (!back.contains(t.id)) unawaited(forgetMessage(native, t.capture?.id));
      }
      await dispatcher.afterWrite(const [Resource.transactions]);
      if (generation != _generation) return;
    }
    // The undo's write refreshed the lists (one round): once it has, the inbox lists the row again and it can show.
    await dispatcher.settled();
    if (generation != _generation) return;
    _set(back, null);
  }

  /// A 404 on an Undo is the row gone, or (the server before this change) no such route: say both.
  static String _undoReason(Object? e) {
    if (e is ApiException && e.code == 'NOT_FOUND') {
      return 'It may already be gone, or Trace needs an update.';
    }
    return errorText(e, fallback: 'Try again.');
  }
}

final reviewPendingProvider = NotifierProvider<ReviewPending, Map<String, ReviewPendingEntry>>(ReviewPending.new);
