import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_error.dart';
import '../api/uuid.dart';
import '../auth/session.dart';
import '../prefs.dart';
import '../providers.dart';
import '../realtime/realtime_dispatcher.dart';
import '../realtime/write_batch.dart';
import '../realtime/write_resources.dart';
import 'connectivity.dart';
import 'offline_native.dart';
import 'write_recorder.dart';

/// `waiting` ("Sending…") or `failed` ("Couldn't save, tap to fix").
enum PendingStatus { waiting, failed }

/// One save kept on the phone until the connection is back ("Save when connection is back"): the exact writes the
/// sheet sent (same id, same body, same headers), what to call it in a list, and the sheet's values so a
/// failed one can be reopened and fixed.
class PendingWrite {
  const PendingWrite({
    required this.id,
    required this.kind,
    required this.label,
    required this.writes,
    required this.createdAt,
    this.entityId,
    this.dependsOn = const [],
    this.sent = 0,
    this.status = PendingStatus.waiting,
    this.error,
    this.draft,
    this.current,
  });

  /// The list's own id for this entry.
  final String id;

  /// What it is, for reopening the right sheet: `transaction`, `account`, `budget`, `recurring`, `category`,
  /// `settings`, `review`.
  final String kind;

  /// "Expense ₹250 at Swiggy": shown with "Sending…".
  final String label;
  final List<RecordedWrite> writes;

  /// How many of [writes] already went through.
  final int sent;
  final int createdAt;

  /// The id of the row this write makes or changes (a create's app-made id). A later write that names it waits.
  final String? entityId;

  /// Rows this write needs that are still waiting here (a transaction on a new account): sent after them.
  final List<String> dependsOn;
  final PendingStatus status;

  /// Fixed copy for a failed one.
  final String? error;

  /// The sheet's values, to reopen it on "tap to fix".
  final Map<String, Object?>? draft;

  /// With a "Changed on another device" failure: the row as the server has it now.
  final Map<String, Object?>? current;

  bool get failed => status == PendingStatus.failed;

  PendingWrite copyWith({
    int? sent,
    PendingStatus? status,
    String? error,
    Map<String, Object?>? current,
    List<String>? dependsOn,
  }) => PendingWrite(
    id: id,
    kind: kind,
    label: label,
    writes: writes,
    createdAt: createdAt,
    entityId: entityId,
    dependsOn: dependsOn ?? this.dependsOn,
    sent: sent ?? this.sent,
    status: status ?? this.status,
    error: error ?? this.error,
    draft: draft,
    current: current ?? this.current,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind,
    'label': label,
    'writes': [for (final w in writes) w.toJson()],
    'sent': sent,
    'createdAt': createdAt,
    'entityId': entityId,
    'dependsOn': dependsOn,
    'status': status.name,
    'error': error,
    'draft': draft,
    'current': current,
  };

  static PendingWrite fromJson(Map<String, Object?> j) => PendingWrite(
    id: j['id']! as String,
    kind: j['kind'] as String? ?? 'other',
    label: j['label'] as String? ?? '',
    writes: [
      for (final w in (j['writes'] as List? ?? const []))
        if (w is Map) RecordedWrite.fromJson(w.cast<String, Object?>()),
    ],
    sent: (j['sent'] as num?)?.toInt() ?? 0,
    createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
    entityId: j['entityId'] as String?,
    dependsOn: [
      for (final d in (j['dependsOn'] as List? ?? const [])) d.toString(),
    ],
    status: j['status'] == 'failed'
        ? PendingStatus.failed
        : PendingStatus.waiting,
    error: j['error'] as String?,
    draft: (j['draft'] as Map?)?.cast<String, Object?>(),
    current: (j['current'] as Map?)?.cast<String, Object?>(),
  );
}

/// The id a write list makes or changes: a create's `id` in its body, else the last path segment of an edit.
String? entityIdOf(List<RecordedWrite> writes) {
  for (final w in writes) {
    final body = w.body;
    if (w.method == 'POST' && body is Map && body['id'] is String) {
      return body['id'] as String;
    }
  }
  for (final w in writes) {
    if (w.method == 'PATCH' || w.method == 'PUT' || w.method == 'DELETE') {
      final segs = Uri.parse(w.path).pathSegments;
      if (segs.isNotEmpty && uuidPattern.hasMatch(segs.last)) return segs.last;
    }
  }
  return null;
}

/// Every string anywhere in a write (path segments and body values), to find which waiting rows it names.
Set<String> _mentions(List<RecordedWrite> writes) {
  final out = <String>{};
  void walk(Object? v) {
    if (v is String) {
      out.add(v);
    } else if (v is Map) {
      v.values.forEach(walk);
    } else if (v is List) {
      v.forEach(walk);
    }
  }

  for (final w in writes) {
    out.addAll(Uri.parse(w.path).pathSegments);
    walk(w.body);
  }
  return out;
}

/// The rows in [others] that [writes] names and that are still waiting to be made.
List<String> _dependsOn(List<RecordedWrite> writes, Iterable<PendingWrite> others) {
  final named = _mentions(writes);
  return [
    for (final other in others)
      if (other.entityId != null && named.contains(other.entityId))
        other.entityId!,
  ];
}

/// The id of the person whose saves are in the pending list (written with the first save, removed when the list is
/// wiped). Only an id, never a value.
const listOwnerKey = 'pref.listOwner.v1';

/// What sending one entry came to.
enum _Sent { done, failed, stop }

/// The pending list. Kept in the Keystore-encrypted native file (`OfflineNative`), so it survives an app kill and the
/// WorkManager job can send it while the app is closed. Sent, oldest first and dependencies first, when the
/// connection comes back, when the app returns to the foreground, and in the background by the job. Wiped on
/// sign-out and account deletion.
class PendingWrites extends Notifier<List<PendingWrite>> {
  bool _flushing = false;
  Future<void>? _loading;

  /// True once the stored list was read (or found missing, or wiped) in this run. Until then the file on the phone
  /// may hold saves this run has not seen, so nothing here ever writes or clears it.
  bool _loaded = false;

  /// Ids of entries added while the stored list could not be read: kept in memory only, merged behind the stored
  /// ones (and written) once a read succeeds.
  final Set<String> _unsaved = {};
  Timer? _probe;
  int _probeStep = 0;

  /// Waits between sends while offline (the list itself is the probe): 15 s, 30 s, 60 s, then every 2 minutes.
  static const probeSteps = [
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(seconds: 60),
    Duration(seconds: 120),
  ];

  @override
  List<PendingWrite> build() {
    ref.onDispose(() => _probe?.cancel());
    // Back online: send what waits.
    ref.listen<bool>(connectivityProvider, (was, offline) {
      if (was == true && !offline) unawaited(flush());
    });
    Future.microtask(load);
    return const [];
  }

  OfflineNative get _native => ref.read(offlineNativeProvider);

  /// False while a save made in this run is only in memory: the stored list could not be read yet, so it was not
  /// written (a read is tried again before every add, send and probe). An app kill now loses that save.
  bool get keptOnPhone => _loaded && _unsaved.isEmpty;

  /// True once the stored list was read in this run (or wiped). While false, whether saves wait on the phone is
  /// unknown: never treat the list as empty.
  bool get isLoaded => _loaded;

  /// Reads the list from the phone (once per app run; [force] reads again, after the background job ran). A read
  /// that fails is tried again by the next call.
  Future<void> load({bool force = false}) {
    if (force || _loading == null) _loading = _load(force);
    return _loading!;
  }

  Future<void> _load(bool force) async {
    final String? raw;
    try {
      raw = await _native.loadPending();
    } on Object {
      // Not readable right now (a channel or Keystore hiccup, an IO error): the file is kept as it is, and never
      // overwritten until a read succeeds (`_persist`). The next load() tries again.
      _loading = null;
      return;
    }
    if (!ref.mounted) return;
    var stored = const <PendingWrite>[];
    if (raw != null && raw.isNotEmpty) {
      try {
        final j = jsonDecode(raw);
        final items = j is Map ? j['items'] : null;
        stored = [
          for (final i in (items as List? ?? const []))
            if (i is Map) PendingWrite.fromJson(i.cast<String, Object?>()),
        ];
      } on Object {
        // Decrypted but not a list this app can read: nothing to send. Native already removes a file it cannot
        // decrypt for good (`PendingStore.load`).
      }
    }
    final wasLoaded = _loaded;
    _loaded = true;
    if (!wasLoaded && _unsaved.isNotEmpty) {
      // Saves added while the read failed go behind the stored ones (oldest first), with their dependencies
      // worked out again against the stored rows.
      final storedIds = {for (final i in stored) i.id};
      final merged = [...stored];
      for (final i in state) {
        if (!_unsaved.contains(i.id) || storedIds.contains(i.id)) continue;
        merged.add(i.copyWith(dependsOn: {...i.dependsOn, ..._dependsOn(i.writes, merged)}.toList()));
      }
      state = merged;
      await _persist();
      return;
    }
    if (stored.isNotEmpty || force) state = stored;
  }

  /// Writes the list to the phone. Never while the stored list is unread: that would replace saves still waiting
  /// in the file with only what this run holds.
  Future<void> _persist() async {
    if (!_loaded) return;
    try {
      if (state.isEmpty) {
        await _native.clearPending();
        await _native.cancelPending();
        await ref.read(prefsProvider)?.remove(listOwnerKey);
      } else {
        await _native.savePending(
          jsonEncode({
            'v': 1,
            'items': [for (final i in state) i.toJson()],
          }),
        );
        if (state.any((i) => !i.failed)) await _native.schedulePending();
      }
      _unsaved.clear();
    } on Object {
      // Storage unavailable: the list still lives in memory for this run.
    }
  }

  /// Keeps [writes] to send later. Returns the entry.
  Future<PendingWrite> add({
    required String kind,
    required String label,
    required List<RecordedWrite> writes,
    Map<String, Object?>? draft,
  }) async {
    await load();
    // One more try: a failed start-up read must not decide where this save goes.
    if (!_loaded) await load();
    final entity = entityIdOf(writes);
    final item = PendingWrite(
      id: newUuidV7(),
      kind: kind,
      label: label,
      writes: writes,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      entityId: entity,
      dependsOn: _dependsOn(writes, state),
      draft: draft,
    );
    state = [...state, item];
    // Still unread: kept in memory only (never written over the stored list) and merged in by the next good read.
    if (!_loaded) _unsaved.add(item.id);
    await _persist();
    await _stampOwner();
    _scheduleProbe();
    return item;
  }

  /// Remembers whose saves the list holds (an id only), so a later sign-in can tell the same person from another one
  /// even when the remembered user is gone. Set once; cleared with the list.
  Future<void> _stampOwner() async {
    final prefs = ref.read(prefsProvider);
    if (prefs == null || prefs.getString(listOwnerKey) != null) return;
    final id = ref.read(signedInUserProvider)?.id;
    if (id != null && id.isNotEmpty) await prefs.setString(listOwnerKey, id);
  }

  /// Drops one entry (the person fixed it in the sheet, or discarded it).
  Future<void> remove(String id) async {
    state = [
      for (final i in state)
        if (i.id != id) i,
    ];
    await _persist();
  }

  /// Sends a failed entry again as it is (the person chose Try again).
  Future<void> retry(String id) async {
    state = [
      for (final i in state)
        i.id == id ? i.copyWith(status: PendingStatus.waiting) : i,
    ];
    await _persist();
    await flush();
  }

  /// Sends again after the session is good again (a sign-in, the re-auth sheet, a start-up check that found the session
  /// fine): the background job stops quietly on a 401 and is only enqueued again here, so what waited for it goes now.
  Future<void> resume() async {
    await load();
    if (!ref.mounted || state.isEmpty) return;
    try {
      if (state.any((i) => !i.failed)) await _native.schedulePending();
    } on Object {
      // The job is a backup; the app sends below.
    }
    _probeStep = 0;
    await flush();
  }

  /// Sign-out, account deletion, another account: nothing of the old account is kept or sent.
  Future<void> wipe() async {
    _probe?.cancel();
    state = const [];
    _unsaved.clear();
    // The old account's stored list is never read back into this run, and the next save may replace it.
    _loaded = true;
    _loading = Future.value();
    try {
      await ref.read(prefsProvider)?.remove(listOwnerKey);
    } on Object {
      // Nothing stored.
    }
    try {
      await _native.clearPending();
      await _native.cancelPending();
    } on Object {
      // Nothing stored.
    }
  }

  void _scheduleProbe() {
    _probe?.cancel();
    if (!ref.mounted || state.every((i) => i.failed)) return;
    final wait = probeSteps[_probeStep.clamp(0, probeSteps.length - 1)];
    _probeStep++;
    _probe = Timer(wait, () => unawaited(flush()));
  }

  /// Sends what waits, in order. A row another waiting row makes is sent first; a write behind a failed one waits.
  /// Stops at the first network error, 401, 429 or server error (tried again later); a 4xx marks that entry failed.
  Future<void> flush() async {
    await load();
    if (_flushing || state.isEmpty || !ref.read(sessionProvider)) return;
    // The whole flush refreshes once, and quietly: a background send is not a person's save (no "may be old" line).
    return ref.read(realtimeDispatcherProvider).batch(_flush, markStale: false);
  }

  Future<void> _flush() async {
    if (_flushing || state.isEmpty || !ref.read(sessionProvider)) return;
    _flushing = true;
    final native = _native;
    var leased = false;
    var stopped = false;
    // Ids this round went through: a save queued while it ran is not among them and waits for the round after.
    final seen = <String>{};
    try {
      leased = await native.lease();
      if (!leased) return;
      for (final item in [...state]) {
        seen.add(item.id);
        if (!ref.mounted) return;
        if (item.failed) continue;
        final waitsOn = [
          for (final d in item.dependsOn)
            for (final o in state)
              if (o.entityId == d && o.id != item.id) o,
        ];
        // A write that needs a row which could not be saved fails with it (ADR 0032), so they are fixed together.
        final broken = waitsOn.where((o) => o.failed).firstOrNull;
        if (broken != null) {
          _replace(
            item.copyWith(
              status: PendingStatus.failed,
              error: "Couldn't save: it needs \"${broken.label}\", which couldn't be saved.",
            ),
          );
          continue;
        }
        if (waitsOn.isNotEmpty) continue;
        final outcome = await _send(item);
        if (!ref.mounted) return;
        if (outcome == _Sent.done) {
          state = [
            for (final i in state)
              if (i.id != item.id) i,
          ];
        } else if (outcome == _Sent.stop) {
          stopped = true;
          break;
        }
      }
    } finally {
      if (leased) {
        try {
          await native.release();
        } on Object {
          // The lease runs out by itself.
        }
      }
      _flushing = false;
      if (ref.mounted) {
        await _persist();
        if (stopped) {
          _scheduleProbe();
        } else {
          _probeStep = 0;
          _probe?.cancel();
        }
        // A save queued during this flush found it busy and returned: send it now, not at the next trigger (D27).
        if (leased && !stopped && state.any((i) => !i.failed && !seen.contains(i.id))) unawaited(flush());
      }
    }
  }

  Future<_Sent> _send(PendingWrite item) async {
    final api = ref.read(reviewApiProvider);
    var sent = item.sent;
    for (final w in item.writes.skip(item.sent)) {
      try {
        await api.request(
          w.method,
          w.path,
          body: w.body,
          idempotencyKey: w.idempotencyKey,
          headers: w.headers,
        );
      } on ApiException catch (e) {
        if (w.method == 'DELETE' && e.code == 'NOT_FOUND') {
          // Already gone: a repeated delete counts as done.
          _countAsWritten(w);
        } else if (e.isConflict && sentMatchesCurrent(w.body, e.current)) {
          // An earlier send went through; only its answer was lost.
          _countAsWritten(w);
        } else if (e.isConflict) {
          _replace(
            item.copyWith(
              sent: sent,
              status: PendingStatus.failed,
              error: 'Changed on another device. Tap to see the latest values.',
              current: e.current,
            ),
          );
          return _Sent.failed;
        } else if (e.isNetwork ||
            e.isRateLimited ||
            e.isUnauthorized ||
            e.isSessionNotFresh ||
            e.code == 'NOT_CONNECTED' ||
            (e.status ?? 0) >= 500) {
          _replace(item.copyWith(sent: sent));
          return _Sent.stop;
        } else {
          _replace(
            item.copyWith(
              sent: sent,
              status: PendingStatus.failed,
              error: "Couldn't save, tap to fix.",
            ),
          );
          return _Sent.failed;
        }
      } on Object {
        _replace(
          item.copyWith(
            sent: sent,
            status: PendingStatus.failed,
            error: "Couldn't save, tap to fix.",
          ),
        );
        return _Sent.failed;
      }
      sent++;
    }
    return _Sent.done;
  }

  /// No 2xx came back for the API client to see, but the write is done: say what it changed.
  void _countAsWritten(RecordedWrite w) {
    final changed = resourcesForWrite(w.method, w.path);
    final batch = WriteBatch.current;
    if (batch != null) {
      batch.add(changed);
    } else if (changed.isNotEmpty) {
      unawaited(ref.read(realtimeDispatcherProvider).afterWrite(changed, markStale: false));
    }
  }

  void _replace(PendingWrite next) {
    state = [for (final i in state) i.id == next.id ? next : i];
  }
}

final pendingWritesProvider =
    NotifierProvider<PendingWrites, List<PendingWrite>>(PendingWrites.new);
