import 'package:trace_money/core/api/models.dart' show Category;
import 'package:trace_money/core/api/review_models.dart';
import 'package:trace_money/core/categories.dart';
import 'package:trace_money/core/currencies.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:trace_money/core/api/models.dart' show Settings;


import 'package:trace_money/core/budgets.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fixtures.dart';

Future<void> settle([int ms = 30]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  group('dispatcher', () {
    late int homeFetches;
    late int feedFetches;
    late int inboxFetches;
    late int accountFetches;
    late int budgetFetches;

    ProviderContainer make({List<Override> extra = const []}) {
      homeFetches = feedFetches = inboxFetches = accountFetches =
          budgetFetches = 0;
      final c = ProviderContainer(
        overrides: [
          homeCacheProvider.overrideWithValue(MemoryHomeCache()),
          homeFetcherProvider.overrideWithValue(() async {
            homeFetches++;
            return HomeData.fromJson(homeJson());
          }),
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
            feedFetches++;
            return fakeFetch(cursor: cursor, limit: limit);
          }),
          reviewInboxProvider.overrideWith((ref) async {
            inboxFetches++;
            return Inbox.fromJson(inboxJson());
          }),
          accountsProvider.overrideWith((ref) async {
            accountFetches++;
            return accountsFixture;
          }),
          budgetsProvider.overrideWith((ref, month) async {
            budgetFetches++;
            return const [];
          }),
          ...extra,
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    /// Opens everything once, as the screens would.
    Future<void> openAll(ProviderContainer c) async {
      c.listen(homeProvider, (_, _) {});
      c.listen(activityFeedProvider, (_, _) {});
      c.listen(reviewInboxProvider, (_, _) {});
      c.listen(accountsProvider, (_, _) {});
      c.listen(budgetsProvider(DateTime(2026, 10)), (_, _) {});
      await settle(20);
      homeFetches = feedFetches = inboxFetches = accountFetches =
          budgetFetches = 0;
    }

    test('a burst of events causes one refresh', () async {
      final c = make();
      await openAll(c);
      final d = c.read(_dispatcherProbe);
      for (var i = 0; i < 5; i++) {
        d.request([Resource.transactions]);
        await settle(5);
      }
      await settle(80);
      expect(d.rounds, 1);
      expect(homeFetches, 1);
      expect(feedFetches, 1);
      expect(inboxFetches, 1);
      expect(accountFetches, 1);
    });

    test('captures refresh like a new transaction: inbox, home, feed, accounts and budgets', () async {
      final c = make();
      await openAll(c);
      c.read(_dispatcherProbe).request([Resource.captures]);
      await settle(80);
      expect(
        (homeFetches, inboxFetches, feedFetches, accountFetches, budgetFetches),
        (1, 1, 1, 1, 1),
      );
    });

    test('accounts: accounts and home only', () async {
      final c = make();
      await openAll(c);
      c.read(_dispatcherProbe).request([Resource.accounts]);
      await settle(80);
      expect(
        (homeFetches, inboxFetches, feedFetches, accountFetches),
        (1, 0, 0, 1),
      );
    });

    test('an empty request does nothing and a request with no resources runs no round', () async {
      final c = make();
      await openAll(c);
      final d = c.read(_dispatcherProbe);
      d.request(const []);
      await settle(80);
      expect(d.rounds, 0);
      expect(
        (homeFetches, inboxFetches, feedFetches, accountFetches, budgetFetches),
        (0, 0, 0, 0, 0),
      );
    });

    test('every resource asked for is counted', () async {
      final c = make();
      final d = c.read(_dispatcherProbe);
      d.request([Resource.budgets, Resource.budgets]);
      expect(d.seen[Resource.budgets], 2);
    });

    test('a request after dispose is ignored', () async {
      final c = make();
      final d = c.read(_dispatcherProbe);
      c.dispose();
      d.request([Resource.transactions]);
      await settle(60);
      expect(d.rounds, 0);
    });

    test('budgets refresh the budgets and Home (and the plan), not Review, Activity or accounts', () async {
      final c = make();
      await openAll(c);
      c.read(_dispatcherProbe).request([Resource.budgets]);
      await settle(80);
      expect(
        (homeFetches, inboxFetches, feedFetches, accountFetches, budgetFetches),
        (1, 0, 0, 0, 1),
      );
    });

    test('afterWrite runs at once, takes over a waiting request and completes when the refreshes are done', () async {
      final c = make();
      await openAll(c);
      final d = c.read(_dispatcherProbe);
      d.request([Resource.captures]); // waiting on its 30 ms timer
      var done = false;
      final f = d.afterWrite([Resource.transactions]).then((_) => done = true);
      expect(done, isFalse);
      await f;
      await settle(5); // lazily invalidated providers (accounts, budgets) read again as listeners ask
      // No wait for the timer: every refresh already ran, once.
      expect(
        (homeFetches, inboxFetches, feedFetches, accountFetches, budgetFetches),
        (1, 1, 1, 1, 1),
      );
      await settle(80);
      expect(d.rounds, 1, reason: 'the waiting request was merged, its timer dropped');
      expect(homeFetches, 1);
    });

    test('afterWrite(transactions) reaches Review, Activity, accounts, budgets, Home and bumps the Trends version', () async {
      final c = make();
      await openAll(c);
      final before = c.read(dataVersionProvider);
      await c.read(_dispatcherProbe).afterWrite(const [Resource.transactions]);
      expect(c.read(dataVersionProvider), before + 1);
    });

    test('categories refresh the names everywhere: categories, Home, budgets and Activity, not Review or accounts', () async {
      var categoryFetches = 0;
      final c = make(extra: [
        categoriesProvider.overrideWith((ref) async {
          categoryFetches++;
          return const <Category>[];
        }),
      ]);
      await openAll(c);
      c.listen(categoriesProvider, (_, _) {});
      await settle(20);
      categoryFetches = homeFetches = 0;
      await c.read(_dispatcherProbe).afterWrite(const [Resource.categories]);
      await settle(5);
      expect(
        (categoryFetches, homeFetches, budgetFetches, feedFetches, inboxFetches, accountFetches),
        (1, 1, 1, 1, 0, 0),
      );
      expect(c.read(dataVersionProvider), 1, reason: 'Trends reads the names too');
    });

    test('settings (time zone, week start) refresh Home, budgets and Trends, and are not read back after the app\'s own save', () async {
      var settingsFetches = 0;
      final c = make(extra: [
        settingsProvider.overrideWith(() => _CountingSettings(() => settingsFetches++)),
      ]);
      await openAll(c);
      c.listen(settingsProvider, (_, _) {});
      await settle(20);
      settingsFetches = homeFetches = 0;
      await c.read(_dispatcherProbe).afterWrite(const [Resource.settings]);
      await settle(5);
      expect((homeFetches, budgetFetches, settingsFetches), (1, 1, 0));
      expect(c.read(dataVersionProvider), 1);
      // A resume reads them again (a change made on the web).
      c.read(_dispatcherProbe).requestFull(delay: Duration.zero);
      await settle(60);
      expect(settingsFetches, 1);
    });

    test('a full refresh also covers categories and the bell (Home carries the dot)', () async {
      var categoryFetches = 0;
      final c = make(extra: [
        categoriesProvider.overrideWith((ref) async {
          categoryFetches++;
          return const <Category>[];
        }),
      ]);
      await openAll(c);
      c.listen(categoriesProvider, (_, _) {});
      await settle(20);
      categoryFetches = homeFetches = 0;
      c.read(_dispatcherProbe).requestFull(delay: Duration.zero);
      await settle(60);
      expect((categoryFetches, homeFetches), (1, 1));
    });

    test(
      'a new transaction also refreshes budgets, because spend moved',
      () async {
        final c = make();
        await openAll(c);
        c.read(_dispatcherProbe).request([Resource.transactions]);
        await settle(80);
        expect(budgetFetches, 1);
      },
    );

    test(
      'full refresh covers everything; unopened feed is not fetched',
      () async {
        final c = make();
        c.listen(homeProvider, (_, _) {});
        await settle(20);
        homeFetches = 0;
        c.read(_dispatcherProbe).requestFull();
        await settle(80);
        expect(homeFetches, 1);
        expect(feedFetches, 0, reason: 'Activity was never opened');
      },
    );

    test('refresh keeps showing the previous data', () async {
      final c = make();
      await openAll(c);
      c.read(_dispatcherProbe).request([Resource.transactions]);
      await settle(40);
      expect(c.read(reviewInboxProvider).hasValue, isTrue);
      expect(c.read(accountsProvider).hasValue, isTrue);
      expect(c.read(activityFeedProvider).items, isNotEmpty);
    });
  });
}

// Providers used to hand a Ref to the objects under test.
final _dispatcherProbe = Provider<RealtimeDispatcher>(
  (ref) => RealtimeDispatcher(ref, debounce: const Duration(milliseconds: 30)),
);

class _CountingSettings extends SettingsController {
  _CountingSettings(this.onBuild);
  final void Function() onBuild;
  @override
  Future<Settings?> build() async {
    onBuild();
    return null;
  }
}
