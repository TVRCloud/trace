import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_error.dart';
import '../api/uuid.dart';
import '../categories.dart';
import '../providers.dart';
import '../realtime/realtime_dispatcher.dart';
import 'connectivity.dart';
import 'offline_native.dart';
import 'write_recorder.dart';

/// `waiting` ("Sending…") or `failed` ("Couldn't save, tap to fix").
enum PendingStatus { waiting, failed }

/// One save kept on the phone until the connection is back ("Save when connection is back"): the exact writes the
/// sheet sent (same id, same body, same Idempotency-Key), what to call it in a list, and the sheet's values so a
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
  }) => PendingWrite(
    id: id,
    kind: kind,
    label: label,
    writes: writes,
    createdAt: createdAt,
    entityId: entityId,
    dependsOn: dependsOn,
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

/// What sending one entry came to.
enum _Sent { done, failed, stop }

/// The pending list. Kept in the Keystore-encrypted native file (`OfflineNative`), so it survives an app kill and the
/// WorkManager job can send it while the app is closed. Sent, oldest first and dependencies first, when the
/// connection comes back, when the app returns to the foreground, and in the background by the job. Wiped on
/// sign-out and account deletion.
class PendingWrites extends Notifier<List<PendingWrite>> {
  bool _flushing = false;
  Future<void>? _loading;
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

  /// Reads the list from the phone (once per app run; [force] reads again, after the background job ran).
  Future<void> load({bool force = false}) {
    if (force || _loading == null) _loading = _load(force);
    return _loading!;
  }

  Future<void> _load(bool force) async {
    try {
      final raw = await _native.loadPending();
      if (!ref.mounted) return;
      if (raw == null || raw.isEmpty) {
        if (force) state = const [];
        return;
      }
      final j = jsonDecode(raw);
      final items = j is Map ? j['items'] : null;
      state = [
        for (final i in (items as List? ?? const []))
          if (i is Map) PendingWrite.fromJson(i.cast<String, Object?>()),
      ];
    } on Object {
      // Damaged or unreadable (key gone): nothing to send.
    }
  }

  Future<void> _persist() async {
    try {
      if (state.isEmpty) {
        await _native.clearPending();
        await _native.cancelPending();
      } else {
        await _native.savePending(
          jsonEncode({
            'v': 1,
            'items': [for (final i in state) i.toJson()],
          }),
        );
        if (state.any((i) => !i.failed)) await _native.schedulePending();
      }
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
    final named = _mentions(writes);
    final entity = entityIdOf(writes);
    final item = PendingWrite(
      id: newUuidV7(),
      kind: kind,
      label: label,
      writes: writes,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      entityId: entity,
      dependsOn: [
        for (final other in state)
          if (other.entityId != null && named.contains(other.entityId))
            other.entityId!,
      ],
      draft: draft,
    );
    state = [...state, item];
    await _persist();
    _scheduleProbe();
    return item;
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

  /// Sign-out, account deletion, another account: nothing of the old account is kept or sent.
  Future<void> wipe() async {
    _probe?.cancel();
    state = const [];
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
    _flushing = true;
    final native = _native;
    var leased = false;
    var progressed = false;
    var stopped = false;
    try {
      leased = await native.lease();
      if (!leased) return;
      for (final item in [...state]) {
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
          progressed = true;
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
        if (progressed) _refreshAfterSend();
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
        } else if (e.isConflict && sentMatchesCurrent(w.body, e.current)) {
          // An earlier send went through; only its answer was lost.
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

  void _replace(PendingWrite next) {
    state = [for (final i in state) i.id == next.id ? next : i];
  }

  void _refreshAfterSend() {
    ref.invalidate(categoriesProvider);
    ref
        .read(realtimeDispatcherProvider)
        .requestFull(delay: const Duration(milliseconds: 300));
  }
}

final pendingWritesProvider =
    NotifierProvider<PendingWrites, List<PendingWrite>>(PendingWrites.new);
