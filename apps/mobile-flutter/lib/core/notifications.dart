import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/idempotency.dart';
import 'api/notifications_api.dart';
import 'providers.dart';

final notificationsApiProvider = Provider<NotificationsApi>(
  (ref) => NotificationsApi(ref.watch(reviewApiProvider).call),
);

/// The inbox. A change shows at once and the server call follows; if it
/// fails the row goes back and the error is thrown so the screen can say so.
/// The `notifications` realtime event refreshes it when something new arrives.
class NotificationsNotifier extends AsyncNotifier<NotificationsPage> {
  static const pageSize = 30;

  @override
  Future<NotificationsPage> build() =>
      ref.watch(notificationsApiProvider).list(limit: pageSize);

  NotificationsApi get _api => ref.read(notificationsApiProvider);

  /// Reloads the first page. A failed refresh keeps what is on screen.
  Future<void> refresh() async {
    final loaded = state.value?.items.length ?? pageSize;
    final next = await AsyncValue.guard(
      () => _api.list(limit: loaded < pageSize ? pageSize : loaded),
    );
    if (next.hasValue || !state.hasValue) state = next;
  }

  /// Adds the next page under the ones shown.
  Future<void> loadMore() async {
    final page = state.value;
    if (page == null || !page.hasMore) return;
    final more = await _api.list(skip: page.items.length, limit: pageSize);
    final have = {for (final n in page.items) n.id};
    state = AsyncData(
      page.copyWith(
        items: [
          ...page.items,
          for (final n in more.items)
            if (!have.contains(n.id)) n,
        ],
        total: more.total,
        unreadCount: more.unreadCount,
      ),
    );
  }

  Future<void> setRead(AppNotification n, bool read) async {
    final page = state.value;
    if (page == null || n.isRead == read) return;
    state = AsyncData(_with(page, n.id, read));
    try {
      await _api.setRead(n.id, read, idempotencyKey: newIdempotencyKey());
    } catch (_) {
      final now = state.value;
      if (now != null) state = AsyncData(_with(now, n.id, !read));
      rethrow;
    }
  }

  Future<void> markAllRead() async {
    final page = state.value;
    if (page == null || page.unreadCount == 0) return;
    state = AsyncData(
      page.copyWith(
        items: [for (final n in page.items) n.isRead ? n : n.withRead(true)],
        unreadCount: 0,
      ),
    );
    try {
      await _api.readAll(idempotencyKey: newIdempotencyKey());
    } catch (_) {
      state = AsyncData(page);
      rethrow;
    }
  }

  static NotificationsPage _with(NotificationsPage page, String id, bool read) {
    var unread = page.unreadCount;
    final items = [
      for (final n in page.items)
        if (n.id == id && n.isRead != read)
          () {
            unread += read ? -1 : 1;
            return n.withRead(read);
          }()
        else
          n,
    ];
    return page.copyWith(items: items, unreadCount: unread < 0 ? 0 : unread);
  }
}

/// autoDispose: `lib/app.dart` listens to the count while signed in, so this lives exactly that long; signing out
/// drops the inbox (and the previous account's unread count) with it.
final notificationsProvider =
    AsyncNotifierProvider.autoDispose<NotificationsNotifier, NotificationsPage>(
      NotificationsNotifier.new,
    );

/// How many are unread, for the bell. 0 when signed out, until the inbox has loaded, and while it loads or when the last load
/// failed (an older server, offline, or a new account's first load failing): a count that cannot be confirmed is
/// never shown, so the previous account's number cannot linger.
final unreadNotificationsProvider = Provider.autoDispose<int>((ref) {
  if (!ref.watch(sessionProvider)) return 0;
  final inbox = ref.watch(notificationsProvider);
  // Also 0 while it reloads: after a new key or account the old page is kept during the load, and must not show.
  if (inbox.hasError || inbox.isLoading) return 0;
  return inbox.value?.unreadCount ?? 0;
});
