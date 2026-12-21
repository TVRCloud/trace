import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'accounts.dart';
import 'api/api_error.dart';
import 'api/models.dart';
import 'api/review_api.dart';
import 'api/transactions_api.dart';
import 'api/review_models.dart';
import 'native/capture_native.dart';
import 'auth/auth_api.dart';
import 'home.dart';
import 'auth/reauth.dart';
import 'offline/connectivity.dart';
import 'offline/offline_native.dart';
import 'prefs.dart';
import 'realtime/realtime_dispatcher.dart';
import 'realtime/write_batch.dart';
import 'realtime/write_resources.dart';

/// Overridden in main() (real Pigeon bridge) and in tests (fake).
final captureNativeProvider = Provider<CaptureNative>(
  (ref) => throw UnimplementedError('override captureNativeProvider'),
);

class NativeAuth implements AuthSource {
  NativeAuth(this._native, {bool Function()? isDisconnecting, this._offline})
    : _isDisconnecting = isDisconnecting ?? (() => false);
  final CaptureNative _native;
  final bool Function() _isDisconnecting;
  final OfflineNative? _offline;

  // The header is read from encrypted native storage; keep it once found
  // instead of a Pigeon call plus a decrypt on every request. A new key
  // (connect / replace) or a disconnect invalidates authSourceProvider
  // (and so reviewApiProvider), which drops this.
  ({String baseUrl, String authorization})? _cached;

  bool _retired = false;

  /// Reads the cookie from native storage again on the next call (after a re-auth stored a new one in place).
  void reload() => _cached = null;

  /// Keeps Better Auth's `session_data` cookie (from a response's Set-Cookie) beside the session token: in native
  /// encrypted storage (cleared with the token) and in the header handed out from now on, so the API answers from the
  /// signed cookie instead of the database (ADR 0014, audit H3). [pair] empty or null removes it.
  Future<void> setSessionData(String? pair) async {
    if (_retired || _isDisconnecting()) return;
    final c = _cached;
    if (c != null) {
      final next = AuthApi.withSessionData(c.authorization, pair);
      if (next == c.authorization) return;
      _cached = (baseUrl: c.baseUrl, authorization: next);
    }
    try {
      await _offline?.setSessionData(pair == null || pair.isEmpty ? null : pair);
    } on Object {
      // Not kept: the next answer sets it again.
    }
  }

  /// Called when `authSourceProvider` drops this instance (Disconnect, a new key). From then on the instance has no key:
  /// a client captured before (a sheet finishing an `await` after Disconnect) must not send the old key.
  void retire() {
    _retired = true;
    _cached = null;
  }

  @override
  Future<({String baseUrl, String authorization})?> header() async {
    if (_retired) return null;
    // From the moment Disconnect starts there is no key as far as the app is concerned, even though the phone still
    // holds it for a few awaits: no request goes out with the old key.
    if (_isDisconnecting()) return null;
    if (_cached != null) return _cached;
    final h = await _native.authHeader();
    if (h == null) return null; // not connected yet: ask again next time
    return _cached = (baseUrl: h.baseUrl, authorization: h.authorization);
  }
}

/// True while Disconnect is running (from its first step until the key is gone from the phone, or it failed). Kept in
/// a provider of its own, not in [NativeAuth], so it survives `authSourceProvider` being rebuilt.
class Disconnecting extends Notifier<bool> {
  @override
  bool build() => false;
  void set(bool v) => state = v;
}

final disconnectingProvider = NotifierProvider<Disconnecting, bool>(
  Disconnecting.new,
);

/// The credentials source shared by every API client (REST and realtime).
final authSourceProvider = Provider<AuthSource>((ref) {
  final auth = NativeAuth(
    ref.watch(captureNativeProvider),
    isDisconnecting: () => ref.read(disconnectingProvider),
    offline: ref.watch(offlineNativeProvider),
  );
  ref.onDispose(auth.retire);
  return auth;
});

/// Every API call goes through this client. Its interceptor:
/// - keeps the `session_data` cookie a response sets ([NativeAuth.setSessionData]);
/// - tells [connectivityProvider] the server was reached, or could not be (network error, timeout);
/// - after a write that went through, drops the kept accounts answer and asks the dispatcher to refresh what shows it
///   ([resourcesForWrite]), so no save has to remember to.
/// A 401 or 403 `SESSION_NOT_FRESH` opens the re-auth sheet over the current screen ([ReauthCoordinator]) and the
/// call is sent again after sign-in; the phone is not wiped.
/// Test seam: makes the transport under [reviewApiProvider] (a new one each time the client is rebuilt; its
/// interceptors are added on top).
final reviewDioProvider = Provider<Dio Function()>((ref) => Dio.new);

final Provider<ReviewApi> reviewApiProvider = Provider<ReviewApi>((ref) {
  final auth = ref.watch(authSourceProvider);
  final dio = ref.watch(reviewDioProvider)();
  dio.interceptors.add(
    InterceptorsWrapper(
      onResponse: (res, handler) {
        if (ref.mounted) {
          ref.read(connectivityProvider.notifier).reached();
          final data = AuthApi.sessionDataCookie(res.headers);
          if (data != null && auth is NativeAuth) auth.setSessionData(data).ignore();
          final status = res.statusCode ?? 0;
          if (res.requestOptions.method != 'GET' && status >= 200 && status < 300) {
            if (ref.read(accountsLoaderProvider.exists)) ref.read(accountsLoaderProvider).clear();
            // Every write refreshes what shows it, from the one table (`write_resources.dart`).
            final changed = resourcesForWrite(res.requestOptions.method, res.requestOptions.uri.path);
            if (changed.isNotEmpty) {
              final batch = res.requestOptions.extra[WriteBatch.extraKey] as WriteBatch?;
              // Inside a save or a flush the writes are only collected; the scope refreshes once when it ends.
              if (batch != null && batch.isOpen) {
                batch.add(changed);
              } else {
                unawaited(ref.read(realtimeDispatcherProvider).afterWrite(changed));
              }
            }
          }
        }
        handler.next(res);
      },
      onError: (e, handler) {
        if (ref.mounted) {
          switch (e.type) {
            case DioExceptionType.connectionError:
            case DioExceptionType.connectionTimeout:
            case DioExceptionType.sendTimeout:
            case DioExceptionType.receiveTimeout:
              ref.read(connectivityProvider.notifier).failed();
            case DioExceptionType.unknown when e.response == null:
              ref.read(connectivityProvider.notifier).failed();
            default:
              if (e.response != null) ref.read(connectivityProvider.notifier).reached();
          }
        }
        handler.next(e);
      },
    ),
  );
  return ReviewApi(
    auth: auth,
    dio: dio,
    onAuthFailure: (e) => ref.mounted ? ref.read(reauthCoordinatorProvider).handle(e) : Future.value(false),
  );
});

/// Bumped whenever Kotlin reports an outbox change or the app resumes.
class OutboxTick extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final outboxTickProvider = NotifierProvider<OutboxTick, int>(OutboxTick.new);

final credentialStatusProvider = FutureProvider<CredentialStatus>((ref) async {
  ref.watch(outboxTickProvider);
  return ref.watch(captureNativeProvider).credentialStatus();
});

final captureStatusProvider = FutureProvider<CaptureStatus>((ref) async {
  ref.watch(outboxTickProvider);
  return ref.watch(captureNativeProvider).captureStatus();
});

final outboxLogProvider = FutureProvider<List<OutboxEntry>>((ref) async {
  ref.watch(outboxTickProvider);
  return ref.watch(captureNativeProvider).outboxLog(30);
});

/// The live (not archived) accounts in the person's order, for pickers and Home. The Accounts manager reads the
/// full list (`managedAccountsProvider`).
final accountsProvider = FutureProvider<List<Account>>((ref) async {
  final all = await ref.watch(accountsLoaderProvider).load();
  return [
    for (final a in all)
      if (!a.isArchived) a,
  ];
});

final reviewInboxProvider = FutureProvider<Inbox>(
  (ref) => ref.watch(reviewApiProvider).inbox(),
);

/// Whether the person is signed in; drives the router's redirect to the sign-in screen.
class Session extends Notifier<bool> {
  Session([this._initial = false]);
  final bool _initial;
  @override
  bool build() => _initial;
  void set(bool connected) => state = connected;
}

final sessionProvider = NotifierProvider<Session, bool>(Session.new);

/// False while the start-up check of the stored key is still unanswered (the launch waits for it at most 2s), so
/// "signed out" may only mean "not known yet". Anything that must tell the two apart (the widget's Add) waits for
/// this. True from the start in tests.
class SessionSettled extends Notifier<bool> {
  SessionSettled([this._initial = true]);
  final bool _initial;
  @override
  bool build() => _initial;
  void settle() => state = true;
}

final sessionSettledProvider = NotifierProvider<SessionSettled, bool>(
  SessionSettled.new,
);

/// Whether the welcome tour has been seen (or skipped). main() overrides
/// it with the saved value; the default is "seen" so tests and screens
/// built without it are never intercepted by the tour.
class OnboardingDone extends Notifier<bool> {
  OnboardingDone([this._initial = true]);
  final bool _initial;
  @override
  bool build() => _initial;
  void set(bool done) => state = done;
}

final onboardingDoneProvider = NotifierProvider<OnboardingDone, bool>(
  OnboardingDone.new,
);

/// Test seam for the Activity feed's page loads (keyset paging: [cursor] is the previous page's `nextCursor`).
typedef TransactionFetcher = Future<TransactionPage> Function({
  String? cursor,
  required int limit,
  String? type,
  String? accountId,
  String? search,
  String? categoryId,
  DateTime? dateFrom,
  DateTime? dateTo,
});

final transactionFetcherProvider = Provider<TransactionFetcher>((ref) {
  final api = TransactionsApi(ref.watch(reviewApiProvider));
  return ({
    cursor,
    required limit,
    type,
    accountId,
    search,
    categoryId,
    dateFrom,
    dateTo,
  }) => api.list(
    cursor: cursor,
    limit: limit,
    type: type,
    accountId: accountId,
    q: search,
    categoryId: categoryId,
    from: dateFrom,
    to: dateTo,
  );
});

/// Which slice of the ledger Activity shows.
class ActivityFilter {
  const ActivityFilter({
    this.type,
    this.accountId,
    this.search = '',
    this.categoryId,
    this.dateFrom,
    this.dateTo,
  });
  final String? type;
  final String? accountId;
  final String search;
  final String? categoryId;

  /// Inclusive local days.
  final DateTime? dateFrom;
  final DateTime? dateTo;

  /// Filters set from the filter sheet (not type, account or search, which
  /// have their own controls).
  bool get hasSheetFilters =>
      categoryId != null || dateFrom != null || dateTo != null;

  ActivityFilter copyWith({
    String? Function()? type,
    String? Function()? accountId,
    String? search,
    String? Function()? categoryId,
    DateTime? Function()? dateFrom,
    DateTime? Function()? dateTo,
  }) => ActivityFilter(
    type: type == null ? this.type : type(),
    accountId: accountId == null ? this.accountId : accountId(),
    search: search ?? this.search,
    categoryId: categoryId == null ? this.categoryId : categoryId(),
    dateFrom: dateFrom == null ? this.dateFrom : dateFrom(),
    dateTo: dateTo == null ? this.dateTo : dateTo(),
  );
}

class ActivityState {
  const ActivityState({
    this.filter = const ActivityFilter(),
    this.items = const [],
    this.nextCursor,
    this.loading = true,
    this.loadingMore = false,
    this.error,
    this.loadMoreError,
    this.switching = false,
  });
  final ActivityFilter filter;
  final List<LedgerTransaction> items;

  /// A filter change is loading: [items] are the previous filter's rows, kept (dimmed, not tappable) until the new
  /// first page arrives, so the list never flashes a skeleton or jumps.
  final bool switching;

  /// Where the next page starts; null on the last page.
  final String? nextCursor;
  final bool loading;
  final bool loadingMore;
  final Object? error;

  /// Set (with [error]) when the next page failed, so [ActivityFeed.loadMore] may run again (the screen's Retry under
  /// the list); null when the error came from a refresh.
  final Object? loadMoreError;

  bool get hasMore => nextCursor != null;
}

/// Paginated, filterable ledger feed (read-only), newest first with a keyset cursor. A filter change restarts
/// from page one; stale responses from an older filter are dropped.
class ActivityFeed extends Notifier<ActivityState> {
  static const pageSize = 30;
  int _generation = 0;

  @override
  ActivityState build() {
    // The first page saved by the last answer shows at once (a cold start offline still has rows); the server's
    // answer replaces it quietly.
    final saved = _savedFirstPage();
    if (saved != null) {
      Future.microtask(() => refresh(quiet: true));
      return ActivityState(items: saved.items, nextCursor: saved.nextCursor, loading: false);
    }
    Future.microtask(refresh);
    return const ActivityState();
  }

  TransactionPage? _savedFirstPage() {
    final raw = ref.read(homeCacheProvider).readSection(activitySection);
    if (raw is! Map) return null;
    try {
      return TransactionPage.fromJson(Map<String, dynamic>.from(raw));
    } on Object {
      return null;
    }
  }

  static bool _isFirstPageUnfiltered(ActivityFilter f) =>
      f.type == null &&
      f.accountId == null &&
      f.search.isEmpty &&
      f.categoryId == null &&
      f.dateFrom == null &&
      f.dateTo == null;

  void _saveFirstPage(ActivityFilter f, TransactionPage page) {
    if (!_isFirstPageUnfiltered(f)) return;
    // Through JSON text, so nested values are plain maps whichever store keeps it.
    final json = jsonDecode(
      jsonEncode({
        // Every row of the page with the cursor that follows it: a longer re-read keeps its own cursor, so "Load more"
        // after an offline cold start never skips rows (audit D26).
        'items': [for (final t in page.items) t.toJson()],
        'nextCursor': page.nextCursor,
      }),
    );
    unawaited(ref.read(homeCacheProvider).writeSection(activitySection, json).catchError((_) {}));
  }

  Future<void> setFilter(ActivityFilter f) async {
    // The old rows stay (dimmed by the screen) until the new first page arrives; nothing collapses to a skeleton.
    final keep = state.items.isNotEmpty;
    state = ActivityState(
      filter: f,
      items: keep ? state.items : const [],
      nextCursor: keep ? state.nextCursor : null,
      switching: keep,
    );
    await refresh();
  }

  /// [quiet] is for background refreshes: no loading flag, as many rows as are already shown are re-read (so a
  /// long scroll does not snap back), and a failure leaves the list as it is. With [markStale] (after the app's own
  /// write) a failed quiet refresh is tried once more, and when that fails too the rows stay with the error set, so
  /// the screen says they may be old and offers Retry instead of failing silently (audit D17).
  Future<void> refresh({bool quiet = false, bool markStale = false}) async {
    final gen = ++_generation;
    final f = state.filter;
    final shown = state.items.length;
    final switching = state.switching;
    if (!quiet) {
      state = ActivityState(
        filter: f,
        items: state.items,
        nextCursor: state.nextCursor,
        switching: switching,
      );
    }
    try {
      final limit = quiet && shown > pageSize ? (shown > 100 ? 100 : shown) : pageSize;
      TransactionPage page;
      try {
        page = await _fetch(f, null, limit: limit);
      } on Object {
        if (!(quiet && markStale) || gen != _generation) rethrow;
        page = await _fetch(f, null, limit: limit);
      }
      if (gen != _generation) return;
      state = ActivityState(
        filter: f,
        items: page.items,
        nextCursor: page.nextCursor,
        loading: false,
      );
      _saveFirstPage(f, page);
    } catch (e) {
      if (gen != _generation) return;
      // A quiet failure leaves the list as it is, unless a filter change is waiting on this result: then the new
      // filter's error must land, or the old rows would stay dimmed under the new chips for good.
      if (quiet && !state.switching) {
        if (markStale && !(e is ApiException && e.code == 'NOT_CONNECTED')) {
          state = ActivityState(filter: f, items: state.items, nextCursor: state.nextCursor, loading: false, error: e);
        }
        return;
      }
      // No session (after sign-out, before sign-in): the ledger is simply empty. No request went out, and there is
      // no "not connected" error to flash while the screen is still on its way out.
      if (e is ApiException && e.code == 'NOT_CONNECTED') {
        state = ActivityState(filter: f, loading: false);
        return;
      }
      // Rows kept for a filter change belong to the old filter: a failed new page shows the error, not those rows.
      final old = state.switching;
      state = ActivityState(
        filter: f,
        items: old ? const [] : state.items,
        nextCursor: old ? null : state.nextCursor,
        loading: false,
        error: e,
      );
    }
  }

  Future<void> loadMore() async {
    final s = state;
    // A failed refresh blocks loading more; a failed next page may be tried again.
    if (s.loading || s.loadingMore || !s.hasMore || (s.error != null && s.loadMoreError == null)) return;
    final gen = _generation;
    state = ActivityState(
      filter: s.filter,
      items: s.items,
      nextCursor: s.nextCursor,
      loading: false,
      loadingMore: true,
    );
    try {
      final page = await _fetch(s.filter, s.nextCursor);
      if (gen != _generation) return;
      state = ActivityState(
        filter: s.filter,
        items: [...s.items, ...page.items],
        nextCursor: page.nextCursor,
        loading: false,
      );
    } catch (e) {
      if (gen != _generation) return;
      state = ActivityState(
        filter: s.filter,
        items: s.items,
        nextCursor: s.nextCursor,
        loading: false,
        error: e,
        loadMoreError: e,
      );
    }
  }

  Future<TransactionPage> _fetch(
    ActivityFilter f,
    String? cursor, {
    int limit = pageSize,
  }) {
    return ref.read(transactionFetcherProvider)(
      cursor: cursor,
      limit: limit,
      type: f.type,
      accountId: f.accountId,
      search: f.search,
      categoryId: f.categoryId,
      dateFrom: f.dateFrom,
      dateTo: f.dateTo,
    );
  }
}

final activityFeedProvider = NotifierProvider<ActivityFeed, ActivityState>(
  ActivityFeed.new,
);

/// Home hero "hide balance" toggle. Starts from the "hide on open"
/// preference, then lives for the app session.
class BalanceHidden extends Notifier<bool> {
  @override
  bool build() => ref.read(hideBalanceOnOpenProvider);
  void toggle() => state = !state;
}

final balanceHiddenProvider = NotifierProvider<BalanceHidden, bool>(
  BalanceHidden.new,
);

/// Activity's segment. Lives outside the screen so Home's "See all" can
/// land on a specific one.
enum ActivityTab { all, income, expense, captures }

class ActivityTabState extends Notifier<ActivityTab> {
  @override
  ActivityTab build() => ActivityTab.all;
  void set(ActivityTab t) => state = t;
}

final activityTabProvider = NotifierProvider<ActivityTabState, ActivityTab>(
  ActivityTabState.new,
);

/// True while a manual "Sync now" is running (drives the spinning icon).
class Syncing extends Notifier<bool> {
  @override
  bool build() => false;
  void set(bool v) => state = v;
}

final syncingProvider = NotifierProvider<Syncing, bool>(Syncing.new);
