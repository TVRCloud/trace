// Data freshness (audit D5, D7, D8, D16, D17, D19, D26, D28): the fetch rules under the app's own writes.
import 'dart:async';

// fake_async ships with flutter_test (it is the clock of testWidgets); plain tests use it here for the midnight timer.
// ignore: depend_on_referenced_packages
import 'package:fake_async/fake_async.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/accounts.dart';
import 'package:trace_money/core/api/accounts_api.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/categories_api.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/notifications_api.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/budgets.dart';
import 'package:trace_money/core/categories.dart';
import 'package:trace_money/core/dates.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/notifications.dart';
import 'package:trace_money/core/plan.dart';
import 'package:trace_money/core/providers.dart';

import 'helpers/fake_notifications.dart';
import 'helpers/fixtures.dart';

class _NoAuth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => null;
}

/// An accounts API that answers each `list` when the test says so.
class _GatedAccounts extends AccountsApi {
  _GatedAccounts() : super(ReviewApi(auth: _NoAuth()));
  final gates = <Completer<List<Account>>>[];
  Object? failWith;

  @override
  Future<List<Account>> list() {
    final f = failWith;
    if (f != null) return Future.error(f);
    final c = Completer<List<Account>>();
    gates.add(c);
    return c.future;
  }
}

Account _acc(String name) => Account(id: 'a1', name: name, type: 'bank', balance: 0);

void main() {
  group('Home fetch generation (D7)', () {
    HomeData data(int spent) => HomeData.fromJson({...homeJson(), 'overview': overviewJson(monthSpent: spent)});

    test('a refresh asked while one runs gets a later answer, not the running one', () async {
      final gates = <Completer<HomeData>>[];
      final c = ProviderContainer(
        overrides: [
          homeCacheProvider.overrideWithValue(MemoryHomeCache()),
          homeFetcherProvider.overrideWithValue(() {
            final g = Completer<HomeData>();
            gates.add(g);
            return g.future;
          }),
        ],
      );
      addTearDown(c.dispose);
      c.listen(homeProvider, (_, _) {});
      await Future<void>.delayed(Duration.zero);
      expect(gates, hasLength(1));
      gates[0].complete(data(1)); // start-up fetch lands
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      final notifier = c.read(homeProvider.notifier);
      final first = notifier.refresh(); // started before the write
      await Future<void>.delayed(Duration.zero);
      final afterWrite = notifier.refresh(); // asked after the write
      await Future<void>.delayed(Duration.zero);
      expect(gates, hasLength(2), reason: 'only the first is running');

      gates[1].complete(data(111)); // the pre-write read
      await first;
      await Future<void>.delayed(Duration.zero);
      expect(gates, hasLength(3), reason: 'the later ask runs one more fetch');
      gates[2].complete(data(222));
      await afterWrite;
      expect(c.read(homeProvider).value?.summary.stats.expense, 222);
    });

    test('an overview read before the last local read change cannot turn the dot back on', () async {
      final gate = Completer<HomeData>();
      final withDot = HomeData.fromJson({
        ...homeJson(),
        'overview': {...overviewJson(), 'hasUnread': true},
      });
      var n = 0;
      final c = ProviderContainer(
        overrides: [
          homeCacheProvider.overrideWithValue(MemoryHomeCache()),
          homeFetcherProvider.overrideWithValue(() => n++ == 0 ? Future.value(data(1)) : gate.future),
        ],
      );
      addTearDown(c.dispose);
      c.listen(homeProvider, (_, _) {});
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      final refresh = c.read(homeProvider.notifier).refresh(); // started: the answer will say unread
      await Future<void>.delayed(const Duration(milliseconds: 5));
      c.read(hasUnreadProvider.notifier).set(false); // Mark all read, while it was in flight
      gate.complete(withDot);
      await refresh;
      expect(c.read(hasUnreadProvider), isFalse);
    });
  });

  group('AccountsLoader generation (D8)', () {
    test('a load that started before clear() stores nothing and is not shared afterwards', () async {
      final api = _GatedAccounts();
      final loader = AccountsLoader(api, MemoryHomeCache());
      final old = loader.load();
      loader.clear(); // a write finished
      final fresh = loader.load();
      expect(api.gates, hasLength(2), reason: 'the load after the clear is a new request');
      api.gates[0].complete([_acc('before the write')]);
      expect((await old).single.name, 'before the write');
      // The old answer was not kept: a load now still waits for the second request.
      final again = loader.load();
      expect(api.gates, hasLength(2), reason: 'it shares the fresh request');
      api.gates[1].complete([_acc('after the write')]);
      expect((await fresh).single.name, 'after the write');
      expect((await again).single.name, 'after the write');
      expect((await loader.load()).single.name, 'after the write');
      expect(api.gates, hasLength(2), reason: 'kept for its short time');
    });

    test('offline, the last good list answers (even after clear()), else the saved copy; never an error with a copy (D19)', () async {
      final cache = MemoryHomeCache();
      await cache.write(HomeData.fromJson({...homeJson(), 'accounts': [accountJson(_acc('saved'))]}));
      final api = _GatedAccounts();
      final loader = AccountsLoader(api, cache);
      final first = loader.load();
      api.gates[0].complete([_acc('read this session')]);
      await first;
      loader.clear();
      api.failWith = const ApiException(code: 'NETWORK', message: '');
      expect((await loader.load()).single.name, 'read this session');
      // A cold start has only the saved copy.
      final cold = AccountsLoader(api, cache);
      expect((await cold.load()).single.name, 'saved');
    });
  });

  group('categories (D19, D28)', () {
    final cats = [
      {'id': 'c1', 'kind': 'expense', 'name': 'Food'},
    ];
    test('offline: the last list read this session, else the saved copy', () async {
      var offline = false;
      final cache = MemoryHomeCache();
      final c = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          homeCacheProvider.overrideWithValue(cache),
          categoriesApiProvider.overrideWithValue(_FakeCategories(() {
            if (offline) throw const ApiException(code: 'NETWORK', message: '');
            return cats;
          })),
        ],
      );
      addTearDown(c.dispose);
      c.listen(categoriesProvider, (_, _) {});
      expect((await c.read(categoriesProvider.future)).single.name, 'Food');
      await Future<void>.delayed(Duration.zero);
      offline = true;
      c.invalidate(categoriesProvider);
      expect((await c.read(categoriesProvider.future)).single.name, 'Food');

      // A new session (cold start) with the same saved copy answers it.
      final cold = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          homeCacheProvider.overrideWithValue(cache),
          categoriesApiProvider.overrideWithValue(_FakeCategories(() => throw const ApiException(code: 'NETWORK', message: ''))),
        ],
      );
      addTearDown(cold.dispose);
      expect((await cold.read(categoriesProvider.future)).single.name, 'Food');
    });
  });

  group('the bell dot (D16)', () {
    test('Mark read after the inbox was disposed still moves the dot', () async {
      final api = _SlowRead(pages: [[notificationJson()]], unread: true);
      final c = ProviderContainer(overrides: [notificationsApiProvider.overrideWithValue(api)]);
      addTearDown(c.dispose);
      final sub = c.listen(notificationsProvider, (_, _) {});
      await c.read(notificationsProvider.future);
      c.read(hasUnreadProvider.notifier).set(true);
      final read = c.read(notificationsProvider.notifier).markRead('n1');
      await Future<void>.delayed(Duration.zero);
      sub.close(); // a tap that opens a tab leaves the inbox
      await Future<void>.delayed(Duration.zero);
      api.gate.complete();
      await read;
      await Future<void>.delayed(Duration.zero);
      expect(c.read(hasUnreadProvider), isFalse);
    });

    test('an overview asked before the last local change is ignored; a later one counts', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final dot = c.read(hasUnreadProvider.notifier);
      final before = DateTime.now().subtract(const Duration(seconds: 1));
      dot.set(false);
      dot.setFromOverview(true, askedAt: before);
      expect(c.read(hasUnreadProvider), isFalse);
      dot.setFromOverview(true, askedAt: DateTime.now().add(const Duration(seconds: 1)));
      expect(c.read(hasUnreadProvider), isTrue);
    });

    test('Mark all read twice at once sends one request', () async {
      final api = FakeNotificationsApi(pages: [[notificationJson()]], unread: true);
      final c = ProviderContainer(overrides: [notificationsApiProvider.overrideWithValue(api)]);
      addTearDown(c.dispose);
      c.listen(notificationsProvider, (_, _) {});
      await c.read(notificationsProvider.future);
      final n = c.read(notificationsProvider.notifier);
      await Future.wait([n.markAllRead(), n.markAllRead()]);
      expect(api.calls.where((x) => x == 'readAll'), hasLength(1));
    });
  });

  group('today and the month roll over (D5)', () {
    test('zonedNowProvider renews itself at the next local midnight', () {
      fakeAsync((async) {
        var now = DateTime.utc(2026, 12, 31, 23, 50);
        final c = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(() => now),
            timeZoneProvider.overrideWithValue('UTC'),
          ],
        );
        c.listen(zonedNowProvider, (_, _) {});
        expect(c.read(todayProvider), '2026-12-31');
        now = DateTime.utc(2027, 1, 1, 0, 0, 5);
        async.elapse(const Duration(minutes: 10, seconds: 5));
        expect(c.read(todayProvider), '2027-01-01');
        c.dispose();
      });
    });

    test('Plan and Budgets move to the new month only for someone on the current one', () {
      fakeAsync((async) {
        var now = DateTime.utc(2026, 12, 31, 23, 59);
        final c = ProviderContainer(
          overrides: [
            clockProvider.overrideWithValue(() => now),
            timeZoneProvider.overrideWithValue('UTC'),
          ],
        );
        c.listen(planMonthProvider, (_, _) {});
        c.listen(budgetsMonthProvider, (_, _) {});
        c.read(budgetsMonthProvider.notifier).shift(-2); // Budgets went back to October
        expect(c.read(planMonthProvider), DateTime(2026, 12));
        now = DateTime.utc(2027, 1, 1, 0, 0, 2);
        async.elapse(const Duration(minutes: 2));
        expect(c.read(planMonthProvider), DateTime(2027, 1), reason: 'was on the current month');
        expect(c.read(budgetsMonthProvider), DateTime(2026, 10), reason: 'navigated away: not pulled back');
        c.dispose();
      });
    });
  });

  group('the activity refresh after a write (D17)', () {
    test('a failed quiet refresh is tried again, then marks the rows stale; a plain quiet one stays silent', () async {
      var fail = false;
      var calls = 0;
      final c = ProviderContainer(
        overrides: [
          homeCacheProvider.overrideWithValue(MemoryHomeCache()),
          transactionFetcherProvider.overrideWithValue(({
            cursor,
            required limit,
            type,
            accountId,
            search,
            categoryId,
            dateFrom,
            dateTo,
          }) async {
            calls++;
            if (fail) throw const ApiException(code: 'NETWORK', message: '');
            return fakeFetch(cursor: cursor, limit: limit);
          }),
        ],
      );
      addTearDown(c.dispose);
      c.listen(activityFeedProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(c.read(activityFeedProvider).items, isNotEmpty);
      fail = true;
      calls = 0;
      await c.read(activityFeedProvider.notifier).refresh(quiet: true);
      expect(c.read(activityFeedProvider).error, isNull, reason: 'a background refresh stays silent');
      calls = 0;
      await c.read(activityFeedProvider.notifier).refresh(quiet: true, markStale: true);
      expect(calls, 2, reason: 'one more try');
      final s = c.read(activityFeedProvider);
      expect(s.error, isNotNull);
      expect(s.items, isNotEmpty, reason: 'the rows stay, with the reason and Retry above them');
    });
  });
}

class _FakeCategories extends CategoriesApi {
  _FakeCategories(this.answer) : super(ReviewApi(auth: _NoAuth()));
  final List<Map<String, Object?>> Function() answer;
  @override
  Future<List<Category>> list() async => [for (final m in answer()) Category.fromJson(Map<String, dynamic>.from(m))];
}

class _SlowRead extends FakeNotificationsApi {
  _SlowRead({super.pages, super.unread});
  final gate = Completer<void>();
  @override
  Future<AppNotification> markRead(String id) async {
    final row = await super.markRead(id);
    await gate.future;
    return row;
  }
}
