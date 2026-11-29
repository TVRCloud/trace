import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/api_error.dart';
import 'api/models.dart';
import 'api/review_api.dart';
import 'native/capture_native.dart';
import 'prefs.dart';

/// Overridden in main() (real Pigeon bridge) and in tests (fake).
final captureNativeProvider = Provider<CaptureNative>(
  (ref) => throw UnimplementedError('override captureNativeProvider'),
);

class NativeAuth implements AuthSource {
  NativeAuth(this._native, {bool Function()? isDisconnecting}) : _isDisconnecting = isDisconnecting ?? (() => false);
  final CaptureNative _native;
  final bool Function() _isDisconnecting;

  // The header is read from encrypted native storage; keep it once found
  // instead of a Pigeon call plus a decrypt on every request. A new key
  // (connect / replace) or a disconnect invalidates authSourceProvider
  // (and so reviewApiProvider), which drops this.
  ({String baseUrl, String authorization})? _cached;

  bool _retired = false;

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

final disconnectingProvider = NotifierProvider<Disconnecting, bool>(Disconnecting.new);

/// The credentials source shared by every API client (REST and realtime).
final authSourceProvider = Provider<AuthSource>((ref) {
  final auth = NativeAuth(ref.watch(captureNativeProvider), isDisconnecting: () => ref.read(disconnectingProvider));
  ref.onDispose(auth.retire);
  return auth;
});

final reviewApiProvider = Provider<ReviewApi>((ref) => ReviewApi(auth: ref.watch(authSourceProvider)));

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

final accountsProvider = FutureProvider<List<Account>>((ref) => ref.watch(reviewApiProvider).accounts());

final reviewInboxProvider = FutureProvider<ReviewInbox>((ref) => ref.watch(reviewApiProvider).inbox());

/// Whether the app has credentials; drives the router's Connect redirect.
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

final sessionSettledProvider = NotifierProvider<SessionSettled, bool>(SessionSettled.new);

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

final onboardingDoneProvider = NotifierProvider<OnboardingDone, bool>(OnboardingDone.new);

/// Test seam for the Activity feed's page loads.
typedef TransactionFetcher = Future<TransactionPage> Function({
  required int skip,
  required int limit,
  String? type,
  String? accountId,
  String? search,
  String? category,
  DateTime? dateFrom,
  DateTime? dateTo,
});

final transactionFetcherProvider = Provider<TransactionFetcher>((ref) {
  final api = ref.watch(reviewApiProvider);
  return ({required skip, required limit, type, accountId, search, category, dateFrom, dateTo}) => api.transactions(
    skip: skip,
    limit: limit,
    type: type,
    accountId: accountId,
    search: search,
    category: category,
    dateFrom: dateFrom,
    dateTo: dateTo,
  );
});

/// Page loads for a ledger filtered by one tag (`GET /transactions?tag=`).
/// A separate seam from [transactionFetcherProvider], so that one keeps its
/// shape for the places and tests that already use it.
typedef TaggedTransactionFetcher = Future<TransactionPage> Function({
  required int skip,
  required int limit,
  required String tag,
  String? type,
  String? accountId,
  String? search,
  String? category,
  DateTime? dateFrom,
  DateTime? dateTo,
});

final taggedTransactionFetcherProvider = Provider<TaggedTransactionFetcher>((ref) {
  final api = ref.watch(reviewApiProvider);
  return ({required skip, required limit, required tag, type, accountId, search, category, dateFrom, dateTo}) => api.transactions(
    skip: skip,
    limit: limit,
    tag: tag,
    type: type,
    accountId: accountId,
    search: search,
    category: category,
    dateFrom: dateFrom,
    dateTo: dateTo,
  );
});

/// Which slice of the ledger Activity shows.
class ActivityFilter {
  const ActivityFilter({this.type, this.accountId, this.search = '', this.category, this.dateFrom, this.dateTo, this.tag});
  final String? type;
  final String? accountId;
  final String search;
  final String? category;

  /// Only transactions with this tag.
  final String? tag;

  /// Inclusive local days.
  final DateTime? dateFrom;
  final DateTime? dateTo;

  /// Filters set from the filter sheet (not type, account or search, which
  /// have their own controls).
  bool get hasSheetFilters => category != null || dateFrom != null || dateTo != null || tag != null;

  ActivityFilter copyWith({
    String? Function()? type,
    String? Function()? accountId,
    String? search,
    String? Function()? category,
    DateTime? Function()? dateFrom,
    DateTime? Function()? dateTo,
    String? Function()? tag,
  }) => ActivityFilter(
    type: type == null ? this.type : type(),
    accountId: accountId == null ? this.accountId : accountId(),
    search: search ?? this.search,
    category: category == null ? this.category : category(),
    dateFrom: dateFrom == null ? this.dateFrom : dateFrom(),
    dateTo: dateTo == null ? this.dateTo : dateTo(),
    tag: tag == null ? this.tag : tag(),
  );
}

class ActivityState {
  const ActivityState({
    this.filter = const ActivityFilter(),
    this.items = const [],
    this.total = 0,
    this.loading = true,
    this.loadingMore = false,
    this.error,
  });
  final ActivityFilter filter;
  final List<LedgerTransaction> items;
  final int total;
  final bool loading;
  final bool loadingMore;
  final Object? error;

  bool get hasMore => items.length < total;
}

/// Paginated, filterable ledger feed (read-only). A filter change restarts
/// from page one; stale responses from an older filter are dropped.
class ActivityFeed extends Notifier<ActivityState> {
  static const pageSize = 30;
  int _generation = 0;

  @override
  ActivityState build() {
    Future.microtask(refresh);
    return const ActivityState();
  }

  Future<void> setFilter(ActivityFilter f) async {
    state = ActivityState(filter: f);
    await refresh();
  }

  /// [quiet] is for background refreshes (realtime): no loading flag, as
  /// many rows as are already shown are re-read (so a long scroll does not
  /// snap back), and a failure leaves the list as it is.
  Future<void> refresh({bool quiet = false}) async {
    final gen = ++_generation;
    final f = state.filter;
    final shown = state.items.length;
    if (!quiet) state = ActivityState(filter: f, items: state.items, total: state.total);
    try {
      final page = await _fetch(f, 0, limit: quiet && shown > pageSize ? (shown > 100 ? 100 : shown) : pageSize);
      if (gen != _generation) return;
      state = ActivityState(filter: f, items: page.data, total: page.total, loading: false);
    } catch (e) {
      if (gen != _generation) return;
      if (quiet) return;
      // No key on the phone (after Disconnect, before Connect): the ledger is simply empty. No request went out, and
      // there is no "not connected" error to flash while the screen is still on its way out.
      if (e is ApiException && e.code == 'NOT_CONNECTED') {
        state = ActivityState(filter: f, loading: false);
        return;
      }
      state = ActivityState(filter: f, items: state.items, total: state.total, loading: false, error: e);
    }
  }

  Future<void> loadMore() async {
    final s = state;
    if (s.loading || s.loadingMore || !s.hasMore || s.error != null) return;
    final gen = _generation;
    state = ActivityState(filter: s.filter, items: s.items, total: s.total, loading: false, loadingMore: true);
    try {
      final page = await _fetch(s.filter, s.items.length);
      if (gen != _generation) return;
      state = ActivityState(filter: s.filter, items: [...s.items, ...page.data], total: page.total, loading: false);
    } catch (e) {
      if (gen != _generation) return;
      state = ActivityState(filter: s.filter, items: s.items, total: s.total, loading: false, error: e);
    }
  }

  Future<TransactionPage> _fetch(ActivityFilter f, int skip, {int limit = pageSize}) {
    final tag = f.tag;
    if (tag != null) {
      return ref.read(taggedTransactionFetcherProvider)(
        skip: skip,
        limit: limit,
        tag: tag,
        type: f.type,
        accountId: f.accountId,
        search: f.search,
        category: f.category,
        dateFrom: f.dateFrom,
        dateTo: f.dateTo,
      );
    }
    return ref.read(transactionFetcherProvider)(
      skip: skip,
      limit: limit,
      type: f.type,
      accountId: f.accountId,
      search: f.search,
      category: f.category,
      dateFrom: f.dateFrom,
      dateTo: f.dateTo,
    );
  }
}

final activityFeedProvider = NotifierProvider<ActivityFeed, ActivityState>(ActivityFeed.new);

/// Home hero "hide balance" toggle. Starts from the "hide on open"
/// preference, then lives for the app session.
class BalanceHidden extends Notifier<bool> {
  @override
  bool build() => ref.read(hideBalanceOnOpenProvider);
  void toggle() => state = !state;
}

final balanceHiddenProvider = NotifierProvider<BalanceHidden, bool>(BalanceHidden.new);

/// Activity's segment. Lives outside the screen so Home's "See all" can
/// land on a specific one.
enum ActivityTab { all, income, expense, captures }

/// Text another screen (Munshi's Show transactions) wants in Activity's search box. Activity takes it and clears it.
class ActivitySearchRequest extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? v) => state = v;
}

final activitySearchRequestProvider = NotifierProvider<ActivitySearchRequest, String?>(ActivitySearchRequest.new);

class ActivityTabState extends Notifier<ActivityTab> {
  @override
  ActivityTab build() => ActivityTab.all;
  void set(ActivityTab t) => state = t;
}

final activityTabProvider = NotifierProvider<ActivityTabState, ActivityTab>(ActivityTabState.new);

/// True while a manual "Sync now" is running (drives the spinning icon).
class Syncing extends Notifier<bool> {
  @override
  bool build() => false;
  void set(bool v) => state = v;
}

final syncingProvider = NotifierProvider<Syncing, bool>(Syncing.new);
