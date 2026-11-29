import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api/models.dart';
import 'native/capture_native.dart';
import 'providers.dart';

/// What the home screen shows, parsed from one JSON map (see
/// ReviewApi.homeJson). The raw map is kept so it can be cached as is.
class HomeData {
  HomeData._(this.raw, this.summary, this.latest, this.counts);

  factory HomeData.fromJson(Map<String, dynamic> m) {
    final user = m['user'];
    final summary = Summary.fromJson({...m, if (user is Map && user['name'] is String) 'userName': user['name']});
    final latest = [
      for (final e in (m['latest'] as List? ?? const []))
        LedgerTransaction.fromJson(Map<String, dynamic>.from(e as Map)),
    ];
    final c = m['reviewCounts'];
    final counts = c is Map ? ReviewCounts.fromJson(Map<String, dynamic>.from(c)) : const ReviewCounts();
    return HomeData._(m, summary, latest, counts);
  }

  final Map<String, dynamic> raw;
  final Summary summary;
  final List<LedgerTransaction> latest;
  final ReviewCounts counts;

  /// How many newest transactions the request that made this data asked for (0 when unknown, say a copy cached before
  /// this was kept). Tells the Spent widget whether [latest] holds all of today's.
  int get asked => raw['_asked'] is int ? raw['_asked'] as int : 0;

  int get toReview => counts.needsReview + counts.couldntMatch;

  /// This month's spending per category, biggest first. Older servers may
  /// not send it; then the list is empty and the card is simply not shown.
  List<({String category, int total})> get byCategory {
    final stats = raw['stats'];
    final list = stats is Map ? stats['byCategory'] : null;
    if (list is! List) return const [];
    final out = <({String category, int total})>[];
    for (final e in list) {
      if (e is! Map) continue;
      final cat = e['category'];
      final total = e['total'];
      if (cat is String && total is num && total > 0) out.add((category: cat, total: total.round()));
    }
    out.sort((a, b) => b.total.compareTo(a.total));
    return out;
  }

  HomeData withCounts(ReviewCounts c) => HomeData._(
    {
      ...raw,
      'reviewCounts': {'needsReview': c.needsReview, 'couldntMatch': c.couldntMatch, 'waitingForSms': c.waitingForSms},
    },
    summary,
    latest,
    c,
  );
}

/// The last home data seen, kept on the device so launch can show it at
/// once (stale-while-revalidate). Encrypted, app-private storage; cleared on
/// disconnect.
abstract class HomeCache {
  HomeData? read();
  Future<void> write(HomeData data);
  Future<void> clear();
}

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

  static const _key = 'home.v2';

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
    await _prefs.remove(_key);
    await _prefs.remove(legacyKey);
  }
}

class MemoryHomeCache implements HomeCache {
  HomeData? _data;
  @override
  HomeData? read() => _data;
  @override
  Future<void> write(HomeData data) async => _data = data;
  @override
  Future<void> clear() async => _data = null;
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
  // More than Home shows (3): the Recent activity widget lists the newest 8 from the same request (20 for the largest Spent layout).
  return () async {
    final n = ref.read(homeLatestWantedProvider);
    return HomeData.fromJson({...await api.homeJson(latest: n), '_asked': n});
  };
});

/// Home screen data. Shows the cached copy immediately (no skeletons on a
/// normal launch) and refreshes it in the background; with nothing cached
/// it loads normally. A failed refresh keeps showing the cached copy.
class HomeNotifier extends AsyncNotifier<HomeData> {
  @override
  FutureOr<HomeData> build() {
    final cached = ref.read(homeCacheProvider).read();
    if (cached != null) {
      Future.microtask(refresh);
      return cached;
    }
    return _fetch();
  }

  Future<HomeData> _fetch() async {
    final data = await ref.read(homeFetcherProvider)();
    ref.read(homeUpdatedProvider.notifier).set(DateTime.now());
    unawaited(ref.read(homeCacheProvider).write(data).catchError((_) {}));
    return data;
  }

  /// Pull-to-refresh and after changes elsewhere (review, sync).
  Future<void> refresh() async {
    try {
      final data = await _fetch();
      ref.read(homeStaleProvider.notifier).set(false);
      state = AsyncData(data);
    } catch (e, st) {
      if (state.hasValue) {
        ref.read(homeStaleProvider.notifier).set(true);
      } else {
        state = AsyncError(e, st);
      }
    }
  }

  /// Fresher counts from the full review inbox, for the badges.
  void setCounts(ReviewCounts c) {
    final d = state.value;
    if (d != null) state = AsyncData(d.withCounts(c));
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

/// When the numbers on Home last came from the server (not the saved copy).
class HomeUpdated extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;
  void set(DateTime t) => state = t;
}

final homeUpdatedProvider = NotifierProvider<HomeUpdated, DateTime?>(HomeUpdated.new);
