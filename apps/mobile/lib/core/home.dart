import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'accounts.dart';
import 'api/models.dart';
import 'api/overview_api.dart';
import 'categories.dart';
import 'native/capture_native.dart';
import 'notifications.dart';
import 'providers.dart';
import 'review.dart';

/// What the home screen shows: one `GET /api/overview`, plus the accounts (for the balance and the cards) and the
/// categories (to name the spending rows), parsed from one JSON map (see [homeFetcherProvider]). The raw map is
/// kept so it can be cached as is.
class HomeData {
  HomeData._(this.raw, this.overview, this.accounts, this.categories, this.latest);

  factory HomeData.fromJson(Map<String, dynamic> m) {
    final overview = Overview.fromJson(m['overview']);
    List<T> list<T>(Object? v, T Function(Map<String, dynamic>) f) => [
      for (final e in (v as List? ?? const [])) f(Map<String, dynamic>.from(e as Map)),
    ];
    final accounts = list(m['accounts'], Account.fromJson).where((a) => !a.isArchived).toList();
    final categories = list(m['categories'], Category.fromJson);
    final latest = list(m['latest'] ?? overview.recent, LedgerTransaction.fromJson);
    return HomeData._(m, overview, accounts, categories, latest);
  }

  final Map<String, dynamic> raw;
  final Overview overview;

  /// Every account the bundle carried, archived ones included (the Accounts manager's list when offline).
  List<Account> get allAccounts => [
    for (final e in (raw['accounts'] as List? ?? const []))
      if (e is Map) Account.fromJson(Map<String, dynamic>.from(e)),
  ];

  /// Live (not archived) accounts.
  final List<Account> accounts;
  final List<Category> categories;

  /// The newest transactions: 3 from the overview, more when a widget wants them.
  final List<LedgerTransaction> latest;

  /// The month's money and the balance, in the shape the cards read.
  late final Summary summary = Summary(
    accounts: accounts,
    stats: MonthlyStats(
      income: overview.month.income,
      expense: overview.month.spent,
      net: overview.month.income - overview.month.spent,
    ),
  );

  /// How many newest transactions the request that made this data asked for (0 when unknown, say a copy cached before
  /// this was kept). Tells the Spent widget whether [latest] holds all of today's.
  int get asked => raw['_asked'] is int ? raw['_asked'] as int : 0;

  /// Captured payments to confirm plus messages that could not be matched.
  int get toReview => overview.reviewCount;

  /// This month's spending per category, biggest first, named. Empty when nothing was spent.
  List<({String category, int total})> get byCategory {
    final out = <({String category, int total})>[];
    for (final e in overview.byCategory) {
      if (e.spent <= 0) continue;
      final name = categoryNameOf(categories, e.categoryId);
      out.add((category: name.isEmpty ? 'Other' : name, total: e.spent));
    }
    out.sort((a, b) => b.total.compareTo(a.total));
    return out;
  }

  /// The same data with a fresher review count (from the Review screen or its counts call).
  HomeData withReviewCount(int count) {
    final o = Map<String, dynamic>.from(raw['overview'] as Map);
    o['reviewCount'] = count;
    return HomeData.fromJson({...raw, 'overview': o});
  }
}

/// The last home data seen, kept on the device so launch can show it at
/// once (stale-while-revalidate). Encrypted, app-private storage; cleared on
/// disconnect.
abstract class HomeCache {
  HomeData? read();
  Future<void> write(HomeData data);
  Future<void> clear();

  /// Other saved copies for a cold offline start (ticket 56): [categoriesSection] and [activitySection] (the first
  /// Activity page). JSON values, encrypted like the home copy; cleared with it.
  Object? readSection(String name);
  Future<void> writeSection(String name, Object? json);
}

/// The saved categories list (`{categories: [...]}` as `/api/categories` answers it).
const categoriesSection = 'categories';

/// The first page of Activity with no filter (`{items, nextCursor}`).
const activitySection = 'activity';

/// Home data kept in app preferences, encrypted with a non-exportable
/// Keystore key (see `CaptureHostApi.encryptCache`). Balances and
/// transactions are never written as plain text. [read] is synchronous: the
/// copy is decrypted once in [load], before the first frame, and held in
/// memory. If the Keystore is unavailable nothing is stored (no plain
/// fallback) and the next launch simply loads from the server.
class PrefsHomeCache implements HomeCache {
  PrefsHomeCache._(this._prefs, this._native, this._data);
  final SharedPreferences _prefs;
  final CaptureNative _native;
  HomeData? _data;
  final Map<String, Object?> _sections = {};

  static const _key = 'home.v3';
  static const sectionNames = [categoriesSection, activitySection];
  static String _sectionKey(String name) => '$_key.$name';

  /// Plain-text copy written by builds before the cache was encrypted.
  static const legacyKey = 'home.v1';

  /// Loaded before runApp, so the first frame can already show data. Moves
  /// an old plain-text copy to the encrypted one and deletes it.
  static Future<PrefsHomeCache> load(CaptureNative native, [SharedPreferences? prefs]) async {
    prefs ??= await SharedPreferences.getInstance();
    HomeData? data;
    final blob = prefs.getString(_key);
    if (blob != null) {
      try {
        data = _parse(await native.decryptCache(blob));
      } catch (_) {
        // Key gone (restore, reset) or damaged: drop it, the refresh refills it.
        await prefs.remove(_key);
      }
    }
    final cache = PrefsHomeCache._(prefs, native, data);
    for (final name in sectionNames) {
      final blob = prefs.getString(_sectionKey(name));
      if (blob == null) continue;
      try {
        cache._sections[name] = jsonDecode(await native.decryptCache(blob));
      } catch (_) {
        await prefs.remove(_sectionKey(name));
      }
    }
    final legacy = prefs.getString(legacyKey);
    if (legacy != null) {
      if (data == null) {
        data = _parse(legacy);
        cache._data = data;
        if (data != null) await cache._store(data);
      }
      await prefs.remove(legacyKey);
    }
    return cache;
  }

  static HomeData? _parse(String s) {
    try {
      return HomeData.fromJson(Map<String, dynamic>.from(jsonDecode(s) as Map));
    } catch (_) {
      // Stale shape from an older build: ignore it, the refresh replaces it.
      return null;
    }
  }

  @override
  HomeData? read() => _data;

  @override
  Future<void> write(HomeData data) {
    _data = data;
    return _store(data);
  }

  Future<void> _store(HomeData data) async {
    try {
      await _prefs.setString(_key, await _native.encryptCache(jsonEncode(data.raw)));
    } catch (_) {
      await _prefs.remove(_key); // never leave an old copy, never write plain text
    }
  }

  @override
  Future<void> clear() async {
    _data = null;
    _sections.clear();
    await _prefs.remove(_key);
    await _prefs.remove(legacyKey);
    for (final name in sectionNames) {
      await _prefs.remove(_sectionKey(name));
    }
  }

  @override
  Object? readSection(String name) => _sections[name];

  @override
  Future<void> writeSection(String name, Object? json) async {
    _sections[name] = json;
    try {
      await _prefs.setString(_sectionKey(name), await _native.encryptCache(jsonEncode(json)));
    } catch (_) {
      await _prefs.remove(_sectionKey(name)); // never plain text
    }
  }
}

class MemoryHomeCache implements HomeCache {
  HomeData? _data;
  final Map<String, Object?> _sections = {};
  @override
  HomeData? read() => _data;
  @override
  Future<void> write(HomeData data) async => _data = data;
  @override
  Future<void> clear() async {
    _data = null;
    _sections.clear();
  }

  @override
  Object? readSection(String name) => _sections[name];
  @override
  Future<void> writeSection(String name, Object? json) async => _sections[name] = json;
}

/// Overridden in main() with the on-device cache.
final homeCacheProvider = Provider<HomeCache>((ref) => MemoryHomeCache());

/// How many of the newest transactions the home request asks for. Home shows [homeRecentShown]; the widget the rest.
const homeLatestCount = 8;
const homeRecentShown = 3;

/// How many the largest Spent widget layout lists: Home is asked for this many only while one is placed.
const homeLatestForSpent = 20;

/// How many newest transactions the next home request asks for: [homeLatestCount], or [homeLatestForSpent] while the
/// largest Spent layout is placed (set by `WidgetSync`).
class HomeLatestWanted extends Notifier<int> {
  @override
  int build() => homeLatestCount;

  void set(int v) => state = v;
}

final homeLatestWantedProvider = NotifierProvider<HomeLatestWanted, int>(HomeLatestWanted.new);

/// Test seam: where fresh home data comes from.
typedef HomeFetcher = Future<HomeData> Function();

final homeFetcherProvider = Provider<HomeFetcher>((ref) {
  final api = ref.watch(reviewApiProvider);
  // The overview carries 3 latest rows; the Recent activity widget lists the newest 8 (20 for the largest Spent
  // layout), so more are read from the list when it asks. Accounts come from the one shared accounts fetch (also
  // behind `accountsProvider` and `managedAccountsProvider`), categories from `categoriesProvider`, which is kept for
  // the session: a Home refresh no longer reads them again (audit H4).
  return () async {
    final n = ref.read(homeLatestWantedProvider);
    final results = await Future.wait<Object?>([
      api.getJson('/api/overview'),
      ref.read(accountsLoaderProvider).load(),
      ref.read(categoriesProvider.future).then<Object?>((v) => v, onError: (_) => const <Category>[]),
      if (n > homeRecentShown) api.getJson('/api/transactions?limit=$n'),
    ]);
    List<Object?> field(Object? body, String key) {
      final v = body is Map ? body[key] : null;
      return v is List ? v : const [];
    }

    return HomeData.fromJson({
      'overview': results[0],
      'accounts': [for (final a in results[1]! as List<Account>) accountJson(a)],
      'categories': [for (final c in results[2]! as List<Category>) c.toJson()],
      if (results.length > 3) 'latest': field(results[3], 'items'),
      '_asked': n,
    });
  };
});

/// An account as plain JSON (the nested card too), the shape `/api/accounts` answers and the cache keeps.
Map<String, dynamic> accountJson(Account a) => {...a.toJson(), 'card': a.card?.toJson()};

/// Home screen data. Shows the cached copy immediately (no skeletons on a
/// normal launch) and refreshes it in the background; with nothing cached
/// it loads normally. A failed refresh keeps showing the cached copy.
class HomeNotifier extends AsyncNotifier<HomeData> {
  @override
  FutureOr<HomeData> build() {
    final cached = ref.read(homeCacheProvider).read();
    if (cached != null) {
      // A provider may not change another while it builds: the cached dot is set a beat later.
      Future.microtask(() {
        // The saved copy is the oldest answer there is: it never beats a read change made since.
        ref.read(hasUnreadProvider.notifier).setFromOverview(cached.overview.hasUnread, askedAt: DateTime.fromMillisecondsSinceEpoch(0));
        return refresh();
      });
      return cached;
    }
    return _fetch();
  }

  Future<HomeData>? _inFlight;
  Future<HomeData>? _next;
  Object? _token;
  int _seq = 0;
  int _shownSeq = 0;
  final _seqOf = Expando<int>('home fetch order');

  /// One fetch at a time, and never an answer older than the ask. A refresh asked while one runs cannot share it: that
  /// fetch began before the ask and may have read the data before a write that just finished (audit D7). So it waits
  /// for the running one and runs one more; every ask that arrives while that one is queued shares it. Answers carry
  /// their start order, and an older one never replaces a newer one on screen.
  Future<HomeData> _fetch() {
    final queued = _next;
    if (queued != null) return queued;
    final running = _inFlight;
    if (running == null) return _run();
    return _next = running.then<void>((_) {}, onError: (Object _) {}).then((_) {
      _next = null;
      return _run();
    });
  }

  Future<HomeData> _run() {
    final token = Object();
    _token = token;
    final seq = ++_seq;
    final started = () async {
      final askedAt = DateTime.now();
      try {
        final data = await ref.read(homeFetcherProvider)();
        _seqOf[data] = seq;
        if (seq > _shownSeq) {
          // An overview read before the person's last read change must not set the dot back (audit D16).
          ref.read(hasUnreadProvider.notifier).setFromOverview(data.overview.hasUnread, askedAt: askedAt);
          ref.read(homeUpdatedProvider.notifier).set(DateTime.now());
          unawaited(ref.read(homeCacheProvider).write(data).catchError((_) {}));
        }
        return data;
      } finally {
        // Only the fetch that is still the current one clears the slot.
        if (identical(_token, token)) _inFlight = null;
      }
    }();
    _inFlight = started;
    return started;
  }

  /// Pull-to-refresh and after changes elsewhere (review, sync).
  Future<void> refresh() async {
    try {
      final data = await _fetch();
      ref.read(homeStaleProvider.notifier).set(false);
      ref.read(homeRefreshErrorProvider.notifier).set(null);
      final seq = _seqOf[data] ?? 0;
      if (seq >= _shownSeq) {
        _shownSeq = seq;
        state = AsyncData(data);
      }
    } catch (e, st) {
      // Kept so the stale line can say why (offline, server) and show the reference.
      ref.read(homeRefreshErrorProvider.notifier).set(e);
      if (state.hasValue) {
        ref.read(homeStaleProvider.notifier).set(true);
      } else {
        state = AsyncError(e, st);
      }
    }
  }

  /// Fresher review count from the Review screen, for the badges.
  void setReviewCount(int count) {
    final d = state.value;
    if (d != null) state = AsyncData(d.withReviewCount(count));
  }
}

final homeProvider = AsyncNotifierProvider<HomeNotifier, HomeData>(HomeNotifier.new);

/// True while the numbers on screen are the saved copy because the last
/// refresh failed.
class HomeStale extends Notifier<bool> {
  @override
  bool build() => false;
  void set(bool v) => state = v;
}

final homeStaleProvider = NotifierProvider<HomeStale, bool>(HomeStale.new);

/// Why the last Home refresh failed (an [ApiException] with its `requestId`, usually), or null after a good one.
class HomeRefreshError extends Notifier<Object?> {
  @override
  Object? build() => null;
  void set(Object? e) => state = e;
}

final homeRefreshErrorProvider = NotifierProvider<HomeRefreshError, Object?>(HomeRefreshError.new);

/// When the numbers on Home last came from the server (not the saved copy).
class HomeUpdated extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;
  void set(DateTime t) => state = t;
}

final homeUpdatedProvider = NotifierProvider<HomeUpdated, DateTime?>(HomeUpdated.new);
