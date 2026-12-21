import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/notifications_api.dart';
import 'providers.dart';

final notificationsApiProvider = Provider<NotificationsApi>((ref) => NotificationsApi(ref.watch(reviewApiProvider)));

/// Whether anything is unread: the bell's dot on every tab root. Fed by Home's overview (every load, resume and
/// realtime refresh of Home), so a tab switch asks nothing; the inbox sets it after its own changes.
class HasUnread extends Notifier<bool> {
  @override
  bool build() => false;

  DateTime? _changedAt;

  /// A change the person made (read, read all, delete) or the inbox's own answer.
  void set(bool value) {
    _changedAt = DateTime.now();
    if (state != value) state = value;
  }

  /// What an overview said. [askedAt] is when its request started: an answer older than the last local change is
  /// dropped, so a Home fetch that began before "Mark all read" cannot turn the dot back on.
  void setFromOverview(bool value, {required DateTime askedAt}) {
    final at = _changedAt;
    if (at != null && askedAt.isBefore(at)) return;
    if (state != value) state = value;
  }
}

final hasUnreadProvider = NotifierProvider<HasUnread, bool>(HasUnread.new);

/// The inbox as the screen shows it.
class InboxState {
  const InboxState({required this.items, required this.nextCursor, this.loadingMore = false, this.moreError});
  final List<AppNotification> items;
  final String? nextCursor;
  final bool loadingMore;

  /// Why the next page failed; the list stays and offers Retry.
  final Object? moreError;

  bool get hasMore => nextCursor != null;

  InboxState copyWith({
    List<AppNotification>? items,
    Object? nextCursor = _keep,
    bool? loadingMore,
    Object? moreError = _keep,
  }) => InboxState(
    items: items ?? this.items,
    nextCursor: identical(nextCursor, _keep) ? this.nextCursor : nextCursor as String?,
    loadingMore: loadingMore ?? this.loadingMore,
    moreError: identical(moreError, _keep) ? this.moreError : moreError,
  );

  static const _keep = Object();
}

/// The inbox, newest first, one page at a time (keyset cursor). A refresh that fails keeps the list on screen. It is
/// kept in memory only: a row's `data` holds amounts, which this app never writes to disk in plain text.
class NotificationsNotifier extends AsyncNotifier<InboxState> {
  @override
  Future<InboxState> build() async {
    ref.watch(sessionProvider);
    final page = await ref.read(notificationsApiProvider).list();
    return InboxState(items: page.items, nextCursor: page.nextCursor);
  }

  /// Pull to refresh: the first page again. A rebuild keeps the old list while it loads and when it fails (the screen
  /// then says "Couldn't refresh. Showing what was loaded.").
  Future<void> refresh() async {
    ref.invalidateSelf();
    try {
      final dot = ref.read(hasUnreadProvider.notifier);
      final api = ref.read(notificationsApiProvider);
      await future;
      unawaited(_syncDot(dot, api));
    } catch (_) {
      // The screen shows it.
    }
  }

  Future<void> loadMore() async {
    final s = state.value;
    if (s == null || s.loadingMore || !s.hasMore) return;
    state = AsyncData(s.copyWith(loadingMore: true, moreError: null));
    try {
      final page = await ref.read(notificationsApiProvider).list(cursor: s.nextCursor);
      final now = state.value ?? s;
      final known = {for (final i in now.items) i.id};
      state = AsyncData(
        now.copyWith(
          items: [...now.items, for (final i in page.items) if (!known.contains(i.id)) i],
          nextCursor: page.nextCursor,
          loadingMore: false,
        ),
      );
    } catch (e) {
      state = AsyncData((state.value ?? s).copyWith(loadingMore: false, moreError: e));
    }
  }

  /// Marks one read: the row changes at once and the dot follows the server. A failure puts it back and throws.
  Future<void> markRead(String id) async {
    final s = state.value;
    if (s == null) return;
    final was = s.items.where((i) => i.id == id).firstOrNull;
    if (was == null || !was.unread) return;
    _replace(was.asRead(DateTime.now().millisecondsSinceEpoch));
    // Read before the await: a tap that opens another screen disposes the inbox, and the dot must still follow.
    final api = ref.read(notificationsApiProvider);
    final dot = ref.read(hasUnreadProvider.notifier);
    try {
      await api.markRead(id);
    } catch (_) {
      if (ref.mounted) _replace(was);
      rethrow;
    }
    unawaited(_syncDot(dot, api));
  }

  Future<void>? _markingAll;

  /// A second tap while the first is on its way shares it (one request, one answer).
  Future<void> markAllRead() => _markingAll ??= _markAllRead().whenComplete(() => _markingAll = null);

  Future<void> _markAllRead() async {
    final dot = ref.read(hasUnreadProvider.notifier);
    await ref.read(notificationsApiProvider).markAllRead();
    if (!ref.mounted) return dot.set(false);
    final s = state.value;
    if (s != null) {
      final now = DateTime.now().millisecondsSinceEpoch;
      state = AsyncData(s.copyWith(items: [for (final i in s.items) i.asRead(now)]));
    }
    dot.set(false);
  }

  /// Deletes one: gone from the list at once, back where it was when the server refuses (and the error thrown).
  Future<void> delete(String id) async {
    final s = state.value;
    if (s == null) return;
    final at = s.items.indexWhere((i) => i.id == id);
    if (at < 0) return;
    final was = s.items[at];
    state = AsyncData(s.copyWith(items: [...s.items]..removeAt(at)));
    final api = ref.read(notificationsApiProvider);
    final dot = ref.read(hasUnreadProvider.notifier);
    try {
      await api.delete(id);
    } catch (_) {
      if (!ref.mounted) rethrow;
      final now = state.value;
      if (now != null && !now.items.any((i) => i.id == id)) {
        final items = [...now.items]..insert(at.clamp(0, now.items.length), was);
        state = AsyncData(now.copyWith(items: items));
      }
      rethrow;
    }
    unawaited(_syncDot(dot, api));
  }

  void _replace(AppNotification n) {
    final s = state.value;
    if (s == null) return;
    state = AsyncData(s.copyWith(items: [for (final i in s.items) i.id == n.id ? n : i]));
  }

  /// The dot after a change: the server knows about pages this phone has not loaded. Takes the dot and the API as
  /// read before the call, so it still works when the screen is gone by the time the answer arrives.
  Future<void> _syncDot(HasUnread dot, NotificationsApi api) async {
    try {
      dot.set(await api.hasUnread());
    } catch (_) {
      if (ref.mounted && (state.value?.items.any((i) => i.unread) ?? false)) dot.set(true);
    }
  }
}

final notificationsProvider = AsyncNotifierProvider.autoDispose<NotificationsNotifier, InboxState>(
  NotificationsNotifier.new,
);

/// The switches, as the server has them.
final notificationSettingsProvider = FutureProvider.autoDispose<NotificationSettings>((ref) {
  ref.watch(sessionProvider);
  return ref.watch(notificationsApiProvider).settings();
});
