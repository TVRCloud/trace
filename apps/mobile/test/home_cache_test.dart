import 'dart:async';
import 'dart:convert';

import 'package:trace_money/core/home.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';

void main() {
  /// A copy of Home whose month spending is [spent]: the figure the tests tell copies apart by.
  HomeData data(int spent) => HomeData.fromJson({
    ...homeJson(),
    'overview': overviewJson(monthSpent: spent),
  });

  test('a cached copy shows at once, then the refresh replaces it', () async {
    final cache = MemoryHomeCache();
    await cache.write(data(111));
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
    expect(c.read(homeProvider).value?.summary.stats.expense, 111);
    gate.complete(data(222));
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(c.read(homeProvider).value?.summary.stats.expense, 222);
    expect(
      cache.read()?.summary.stats.expense,
      222,
      reason: 'saved for next launch',
    );
  });

  test('a failed refresh keeps the cached copy on screen', () async {
    final cache = MemoryHomeCache();
    await cache.write(data(111));
    final c = ProviderContainer(
      overrides: [
        homeCacheProvider.overrideWithValue(cache),
        homeFetcherProvider.overrideWithValue(
          () async => throw Exception('offline'),
        ),
      ],
    );
    addTearDown(c.dispose);
    final sub = c.listen(homeProvider, (_, _) {});
    addTearDown(sub.close);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    final v = c.read(homeProvider);
    expect(v.hasError, isFalse);
    expect(v.value?.summary.stats.expense, 111);
  });

  test('nothing cached: loads normally, and errors surface', () async {
    final c = ProviderContainer(
      overrides: [
        homeCacheProvider.overrideWithValue(MemoryHomeCache()),
        homeFetcherProvider.overrideWithValue(
          () async => throw Exception('offline'),
        ),
      ],
      retry: (_, _) => null,
    );
    addTearDown(c.dispose);
    final sub = c.listen(homeProvider, (_, _) {});
    addTearDown(sub.close);
    expect(c.read(homeProvider).isLoading, isTrue);
    await expectLater(c.read(homeProvider.future), throwsA(isA<Exception>()));
  });

  test(
    'the on-device cache round-trips the server JSON, and clear removes it',
    () async {
      SharedPreferences.setMockInitialValues({});
      final native = FakeNative();
      final cache = await PrefsHomeCache.load(native);
      await cache.write(data(333));
      final again = await PrefsHomeCache.load(native);
      final read = again.read()!;
      expect(read.summary.stats.expense, 333);
      expect(read.latest, hasLength(3));
      expect(read.toReview, 5);
      expect(read.accounts.map((a) => a.name), [
        'HDFC Savings',
        'ICICI Credit Card',
      ]);
      expect(read.byCategory.map((e) => (e.category, e.total)), [
        ('Rent', 1500000),
        ('Food', 845050),
      ], reason: 'named, biggest first');
      await again.clear();
      expect((await PrefsHomeCache.load(native)).read(), isNull);
    },
  );

  test('balances are never stored as plain text', () async {
    SharedPreferences.setMockInitialValues({});
    final native = FakeNative();
    final cache = await PrefsHomeCache.load(native);
    await cache.write(data(987654321));
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString('home.v3')!;
    expect(stored, isNot(contains('987654321')));
    expect(stored, isNot(contains('HDFC')));
    expect(prefs.getString(PrefsHomeCache.legacyKey), isNull);
  });

  test(
    'an old plain-text copy is moved to the encrypted one and deleted',
    () async {
      SharedPreferences.setMockInitialValues({
        PrefsHomeCache.legacyKey: jsonEncode(data(444).raw),
      });
      final native = FakeNative();
      final cache = await PrefsHomeCache.load(native);
      expect(
        cache.read()?.summary.stats.expense,
        444,
        reason: 'first launch after the update still shows it',
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(PrefsHomeCache.legacyKey), isNull);
      expect(prefs.getString('home.v3'), isNotNull);
      expect(
        (await PrefsHomeCache.load(native)).read()?.summary.stats.expense,
        444,
      );
    },
  );

  test(
    'a broken Keystore stores nothing and never falls back to plain text',
    () async {
      SharedPreferences.setMockInitialValues({});
      final native = FakeNative()..cacheCryptoBroken = true;
      final cache = await PrefsHomeCache.load(native);
      await cache.write(data(333));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), isEmpty);
      expect(
        cache.read()?.summary.stats.expense,
        333,
        reason: 'still usable in memory this run',
      );
    },
  );

  test('an undecryptable copy is dropped, not crashed on', () async {
    SharedPreferences.setMockInitialValues({'home.v3': 'garbage'});
    final cache = await PrefsHomeCache.load(FakeNative());
    expect(cache.read(), isNull);
    expect(
      (await SharedPreferences.getInstance()).getString('home.v3'),
      isNull,
    );
  });
}
