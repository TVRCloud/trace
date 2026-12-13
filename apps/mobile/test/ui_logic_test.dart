import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/shared/widgets/keypad.dart';
import 'package:trace_money/shared/widgets/time_labels.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fixtures.dart';

void main() {
  group('applyKeypad', () {
    String type(String keys, [String start = '']) =>
        keys.split('').fold(start, applyKeypad);

    test('digits, one decimal point, two decimals max', () {
      expect(type('250'), '250');
      expect(type('12.345'), '12.34');
      expect(type('1..5'), '1.5');
      expect(type('.5'), '0.5');
    });

    test('leading zero is replaced, delete trims', () {
      expect(type('05'), '5');
      expect(type('<', '250'), '25');
      expect(type('<', ''), '');
    });

    test('at most 9 whole digits', () {
      expect(type('1234567890'), '123456789');
    });
  });

  group('day grouping', () {
    final now = DateTime(2026, 9, 30, 15);

    test('Today, Yesterday, then dates (year only when different)', () {
      expect(dayLabel(DateTime(2026, 9, 30, 1), now: now), 'Today');
      expect(dayLabel(DateTime(2026, 9, 29, 23), now: now), 'Yesterday');
      expect(dayLabel(DateTime(2026, 9, 19), now: now), '19 September');
      expect(dayLabel(DateTime(2025, 11, 19), now: now), '19 November 2025');
    });

    test('consecutive items share a bucket', () {
      final dates = [
        DateTime(2026, 9, 30, 9),
        DateTime(2026, 9, 30, 8),
        DateTime(2026, 9, 29),
        DateTime(2026, 9, 1),
      ];
      final g = groupByDay(dates, (d) => d, now: now);
      expect(g.map((x) => x.label), ['Today', 'Yesterday', '1 September']);
      expect(g.first.items.length, 2);
    });
  });

  group('ActivityFeed', () {
    ProviderContainer make(TransactionFetcher f) {
      final c = ProviderContainer(
        overrides: [transactionFetcherProvider.overrideWithValue(f)],
      );
      addTearDown(c.dispose);
      return c;
    }

    Future<void> settle() => Future<void>.delayed(Duration.zero);

    test(
      'loads, then pages with the cursor until there is no next page',
      () async {
        final cursors = <String?>[];
        final c = make(({
          cursor,
          required limit,
          type,
          accountId,
          search,
          categoryId,
          dateFrom,
          dateTo,
        }) async {
          cursors.add(cursor);
          final all = List.generate(
            45,
            (i) => {
              'id': 't$i',
              'accountId': 'a',
              'type': 'expense',
              'amount': 100,
              'occurredAt': 1788000000000,
              'localDate': '2026-09-01',
            },
          );
          final start = cursor == null
              ? 0
              : all.indexWhere((m) => m['id'] == cursor) + 1;
          final page = all.skip(start).take(limit).toList();
          return TransactionPage.fromJson({
            'items': page,
            'nextCursor': start + page.length < all.length
                ? page.last['id']
                : null,
          });
        });
        c.listen(activityFeedProvider, (_, _) {});
        await settle();
        expect(c.read(activityFeedProvider).items.length, 30);
        expect(c.read(activityFeedProvider).hasMore, isTrue);
        expect(c.read(activityFeedProvider).nextCursor, 't29');
        await c.read(activityFeedProvider.notifier).loadMore();
        expect(c.read(activityFeedProvider).items.length, 45);
        expect(c.read(activityFeedProvider).hasMore, isFalse);
        await c.read(activityFeedProvider.notifier).loadMore();
        expect(cursors, [null, 't29'], reason: 'no fetch past the end');
      },
    );

    test(
      'a filter change restarts from page one and drops stale results',
      () async {
        final c = make(fakeFetch);
        c.listen(activityFeedProvider, (_, _) {});
        await settle();
        expect(c.read(activityFeedProvider).items.length, 5);
        await c
            .read(activityFeedProvider.notifier)
            .setFilter(const ActivityFilter(type: 'expense'));
        final s = c.read(activityFeedProvider);
        expect(s.items.map((t) => t.type).toSet(), {'expense'});
        expect(s.filter.type, 'expense');
      },
    );

    test('an error keeps the filter and clears loading', () async {
      final c = make(
        ({
          cursor,
          required limit,
          type,
          accountId,
          search,
          categoryId,
          dateFrom,
          dateTo,
        }) async => throw Exception('x'),
      );
      c.listen(activityFeedProvider, (_, _) {});
      await settle();
      final s = c.read(activityFeedProvider);
      expect(s.loading, isFalse);
      expect(s.error, isNotNull);
    });
  });

  test('transactions parse the Trace shape', () {
    final t = LedgerTransaction.fromJson(ledgerJson()[3]);
    expect(t.type, 'transfer');
    expect(t.source, 'manual');
    expect(t.accountId, 'acc1');
    expect(t.toAccountId, 'acc2');
  });
}
