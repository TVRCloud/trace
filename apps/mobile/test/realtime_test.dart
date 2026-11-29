import 'package:trace_money/core/api/review_models.dart';

import 'dart:async';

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

    ProviderContainer make() {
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

    test('budgets refresh only the Budgets screen', () async {
      final c = make();
      await openAll(c);
      c.read(_dispatcherProbe).request([Resource.budgets]);
      await settle(80);
      expect(
        (homeFetches, inboxFetches, feedFetches, accountFetches, budgetFetches),
        (0, 0, 0, 0, 1),
      );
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
