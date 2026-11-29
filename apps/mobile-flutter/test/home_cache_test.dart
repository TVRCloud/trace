import 'dart:async';
import 'dart:convert';

import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/home.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';

void main() {
  HomeData data(String name) => HomeData.fromJson({...homeJson(), 'user': {'name': name}});

  test('a cached copy shows at once, then the refresh replaces it', () async {
    final cache = MemoryHomeCache();
    await cache.write(data('Cached'));
    final gate = Completer<HomeData>();
    final c = ProviderContainer(
      overrides: [
        homeCacheProvider.overrideWithValue(cache),
        homeFetcherProvider.overrideWithValue(() => gate.future),
      ],
    );
    addTearDown(c.dispose);
    final sub = c.listen(homeProvider, (_, _) {});
    addTearDown(sub.close);

    // No loading state: the cached copy is the first value.
    expect(c.read(homeProvider).value?.summary.userName, 'Cached');
    gate.complete(data('Fresh'));
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(c.read(homeProvider).value?.summary.userName, 'Fresh');
    expect(cache.read()?.summary.userName, 'Fresh', reason: 'saved for next launch');
  });

  test('a failed refresh keeps the cached copy on screen', () async {
    final cache = MemoryHomeCache();
    await cache.write(data('Cached'));
    final c = ProviderContainer(
      overrides: [
        homeCacheProvider.overrideWithValue(cache),
        homeFetcherProvider.overrideWithValue(() async => throw Exception('offline')),
      ],
    );
    addTearDown(c.dispose);
    final sub = c.listen(homeProvider, (_, _) {});
    addTearDown(sub.close);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    final v = c.read(homeProvider);
    expect(v.hasError, isFalse);
    expect(v.value?.summary.userName, 'Cached');
  });

  test('nothing cached: loads normally, and errors surface', () async {
    final c = ProviderContainer(
      overrides: [
        homeCacheProvider.overrideWithValue(MemoryHomeCache()),
        homeFetcherProvider.overrideWithValue(() async => throw Exception('offline')),
      ],
      retry: (_, _) => null,
    );
    addTearDown(c.dispose);
    final sub = c.listen(homeProvider, (_, _) {});
    addTearDown(sub.close);
    expect(c.read(homeProvider).isLoading, isTrue);
    await expectLater(c.read(homeProvider.future), throwsA(isA<Exception>()));
  });

  test('the on-device cache round-trips the server JSON, and clear removes it', () async {
    SharedPreferences.setMockInitialValues({});
    final native = FakeNative();
    final cache = await PrefsHomeCache.load(native);
    await cache.write(data('Saved'));
    final again = await PrefsHomeCache.load(native);
    final read = again.read()!;
    expect(read.summary.userName, 'Saved');
    expect(read.latest, hasLength(3));
    expect(read.counts, const ReviewCounts(needsReview: 2, couldntMatch: 3, waitingForSms: 1));
    await again.clear();
    expect((await PrefsHomeCache.load(native)).read(), isNull);
  });

  test('balances are never stored as plain text', () async {
    SharedPreferences.setMockInitialValues({});
    final native = FakeNative();
    final cache = await PrefsHomeCache.load(native);
    await cache.write(data('Priya Secret'));
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString('home.v2')!;
    expect(stored, isNot(contains('Priya')));
    expect(prefs.getString(PrefsHomeCache.legacyKey), isNull);
  });

  test('an old plain-text copy is moved to the encrypted one and deleted', () async {
    SharedPreferences.setMockInitialValues({PrefsHomeCache.legacyKey: jsonEncode(data('Legacy').raw)});
    final native = FakeNative();
    final cache = await PrefsHomeCache.load(native);
    expect(cache.read()?.summary.userName, 'Legacy', reason: 'first launch after the update still shows it');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(PrefsHomeCache.legacyKey), isNull);
    expect(prefs.getString('home.v2'), isNotNull);
    expect((await PrefsHomeCache.load(native)).read()?.summary.userName, 'Legacy');
  });

  test('a broken Keystore stores nothing and never falls back to plain text', () async {
    SharedPreferences.setMockInitialValues({});
    final native = FakeNative()..cacheCryptoBroken = true;
    final cache = await PrefsHomeCache.load(native);
    await cache.write(data('Saved'));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty);
    expect(cache.read()?.summary.userName, 'Saved', reason: 'still usable in memory this run');
  });

  test('an undecryptable copy is dropped, not crashed on', () async {
    SharedPreferences.setMockInitialValues({'home.v2': 'garbage'});
    final cache = await PrefsHomeCache.load(FakeNative());
    expect(cache.read(), isNull);
    expect((await SharedPreferences.getInstance()).getString('home.v2'), isNull);
  });
}
