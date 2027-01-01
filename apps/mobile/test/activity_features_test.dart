import 'package:trace_money/core/offline/pending_writes.dart';
import 'package:trace_money/core/offline/write_recorder.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/features/activity/activity_screen.dart';
import 'package:trace_money/features/activity/activity_controls.dart' show ActivityKindSwitch;
import 'package:trace_money/features/activity/add_transaction_sheet.dart';
import 'package:trace_money/features/activity/filter_sheet.dart';
import 'package:trace_money/shared/widgets/time_labels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fixtures.dart';
import 'helpers/fonts.dart';
import 'helpers/harness.dart';

class _Pending extends PendingWrites {
  _Pending(this.items);
  final List<PendingWrite> items;
  @override
  List<PendingWrite> build() => items;
}

void main() {
  setUpAll(loadRealFonts);
  group('date presets', () {
    final wed = DateTime(2026, 10, 14); // a Wednesday

    test('ranges', () {
      expect(DatePreset.any.range(wed), (null, null));
      expect(DatePreset.week.range(wed), (
        DateTime(2026, 10, 12),
        DateTime(2026, 10, 14),
      ));
      expect(DatePreset.month.range(wed), (
        DateTime(2026, 10, 1),
        DateTime(2026, 10, 14),
      ));
      expect(DatePreset.thirty.range(wed), (
        DateTime(2026, 9, 15),
        DateTime(2026, 10, 14),
      ));
    });

    test('presetOf recognises a preset and says null for a custom range', () {
      expect(
        presetOf(DateTime(2026, 10, 1), DateTime(2026, 10, 14), wed),
        DatePreset.month,
      );
      expect(presetOf(null, null, wed), DatePreset.any);
      expect(
        presetOf(DateTime(2026, 10, 3), DateTime(2026, 10, 9), wed),
        isNull,
      );
    });

    test('describeRange', () {
      final now = DateTime(2026, 10, 20);
      expect(
        describeRange(DateTime(2026, 10, 3), DateTime(2026, 10, 9), now: now),
        '3 Oct – 9 Oct',
      );
      expect(
        describeRange(DateTime(2026, 10, 3), DateTime(2026, 10, 3), now: now),
        '3 Oct',
      );
    });
  });

  test('highlightMatches bolds every match, case-insensitively', () {
    final span = highlightMatches('Swiggy Instamart swiggy', 'SWIG');
    final bold = span.children!
        .whereType<TextSpan>()
        .where((s) => s.style?.fontWeight == FontWeight.w600)
        .map((s) => s.text);
    expect(bold, ['Swig', 'swig']);
    expect(highlightMatches('abc', '').text, 'abc');
  });

  testWidgets('filter sheet: choosing a category and Apply refetches with it', (
    tester,
  ) async {
    usePhone(tester, logical: const Size(400, 1000));
    final calls = <String?>[];
    await tester.pumpWidget(
      harness(
        screen: const ActivityScreen(),
        brightness: Brightness.light,
        fetcher:
            ({
              cursor,
              required limit,
              type,
              accountId,
              search,
              categoryId,
              dateFrom,
              dateTo,
            }) {
              calls.add(categoryId);
              return fakeFetch(cursor: cursor, limit: limit);
            },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filtersButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Food'));
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(calls.last, 'cat-food');
    // The active filter shows as a removable chip.
    expect(find.byTooltip('Remove Food filter'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove Food filter'));
    await tester.pumpAndSettle();
    expect(calls.last, isNull);
    expect(find.byTooltip('Remove Food filter'), findsNothing);
  });

  group('rows with a save waiting on the phone', () {
    final first = ledgerJson().first['id'] as String;
    PendingWrite edit(PendingStatus status) => PendingWrite(
      id: 'p1',
      kind: 'transaction',
      label: 'Edit',
      writes: [RecordedWrite(method: 'PATCH', path: '/api/transactions/$first', body: const {'amount': 5})],
      createdAt: 1,
      entityId: first,
      status: status,
    );
    final created = PendingWrite(
      id: 'p2',
      kind: 'transaction',
      label: 'Expense',
      writes: [
        RecordedWrite(
          method: 'POST',
          path: '/api/transactions',
          body: {
            'id': 'new-1',
            'type': 'expense',
            'amount': 77700,
            'accountId': 'acc1',
            'occurredAt': DateTime.now().millisecondsSinceEpoch,
            'localDate': DateTime.now().toIso8601String().substring(0, 10),
            'payee': 'Offline Cafe',
          },
        ),
      ],
      createdAt: 2,
      entityId: 'new-1',
    );

    testWidgets('an edited row says Sending and a new entry shows as a row with the mark', (tester) async {
      usePhone(tester, logical: const Size(400, 1000));
      await tester.pumpWidget(
        harness(
          screen: const ActivityScreen(),
          brightness: Brightness.light,
          extra: [pendingWritesProvider.overrideWith(() => _Pending([edit(PendingStatus.waiting), created]))],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sending…'), findsNWidgets(2));
      expect(find.text('Offline Cafe'), findsOneWidget);
    });

    testWidgets('a refused one says tap to fix on its row', (tester) async {
      usePhone(tester, logical: const Size(400, 1000));
      await tester.pumpWidget(
        harness(
          screen: const ActivityScreen(),
          brightness: Brightness.light,
          extra: [pendingWritesProvider.overrideWith(() => _Pending([edit(PendingStatus.failed)]))],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('rowFailed')), findsOneWidget);
      expect(find.text("Couldn't save, tap to fix"), findsOneWidget);
    });

    testWidgets('a new entry is not listed under a search or filter', (tester) async {
      usePhone(tester, logical: const Size(400, 1000));
      await tester.pumpWidget(
        harness(
          screen: const ActivityScreen(),
          brightness: Brightness.light,
          extra: [pendingWritesProvider.overrideWith(() => _Pending([created]))],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Offline Cafe'), findsOneWidget);
      await tester.tap(find.text('Spent'));
      await tester.pumpAndSettle();
      expect(find.text('Offline Cafe'), findsNothing);
    });
  });

  testWidgets('day headers show that day\'s net', (tester) async {
    usePhone(tester, logical: const Size(400, 1000));
    await tester.pumpWidget(
      harness(screen: const ActivityScreen(), brightness: Brightness.light),
    );
    await tester.pumpAndSettle();
    // Nine days ago holds one debit (Megogo, 847.20): once in its row, once as the day's net.
    expect(find.text('−₹847.20'), findsNWidgets(2));
  });

  testWidgets('a submitted search is remembered and offered again', (
    tester,
  ) async {
    usePhone(tester, logical: const Size(400, 1000));
    await tester.pumpWidget(
      harness(screen: const ActivityScreen(), brightness: Brightness.light),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('searchButton')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'swiggy');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ActivityScreen)),
    );
    expect(container.read(searchHistoryProvider), ['swiggy']);
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Search swiggy'), findsOneWidget);
  });

  group('Transactions tab (ticket 194)', () {
    Future<List<String?>> pump(
      WidgetTester tester, {
      bool empty = false,
    }) async {
      usePhone(tester, logical: const Size(400, 1200));
      final types = <String?>[];
      await tester.pumpWidget(
        harness(
          screen: const ActivityScreen(),
          brightness: Brightness.light,
          fetcher:
              ({
                cursor,
                required limit,
                type,
                accountId,
                search,
                categoryId,
                dateFrom,
                dateTo,
              }) {
                types.add(type);
                return empty
                    ? Future.value(const TransactionPage())
                    : fakeFetch(cursor: cursor, limit: limit, type: type);
              },
        ),
      );
      await tester.pumpAndSettle();
      return types;
    }

    testWidgets(
      'titled Transactions, with no add button of its own and the review count on top',
      (tester) async {
        await pump(tester);
        expect(find.text('Transactions'), findsWidgets);
        expect(
          find.byTooltip('Add transaction'),
          findsNothing,
          reason: "the shell's New entry button adds",
        );
        expect(
          find.text('5 payments to review'),
          findsOneWidget,
          reason: 'two to check and three unmatched',
        );
      },
    );

    testWidgets('the four segments filter by type; Moved asks for transfers', (
      tester,
    ) async {
      final types = await pump(tester);
      final seg = find.byType(ActivityKindSwitch);
      for (final label in ['All', 'Spent', 'Received', 'Moved']) {
        expect(find.descendant(of: seg, matching: find.text(label)), findsOneWidget);
      }
      await tester.tap(find.descendant(of: seg, matching: find.text('Moved')));
      await tester.pumpAndSettle();
      expect(types.last, 'transfer');
      await tester.tap(find.text('Spent'));
      await tester.pumpAndSettle();
      expect(types.last, 'expense');
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      expect(types.last, isNull);
    });

    testWidgets('the capture log (from Filters) swaps the list, dims Search and the kind switch, and a chip turns it off', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('filtersButton')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('capturesRow')));
      // Every heading in the sheet shares one left edge.
      final edge = tester.getTopLeft(find.text('Account')).dx;
      for (final h in ['Date', 'Category', 'Capture log']) {
        expect(tester.getTopLeft(find.text(h)).dx, edge, reason: h);
      }
      await tester.tap(find.byKey(const Key('capturesRow')));
      await tester.pumpAndSettle();
      expect(find.text('Capture log on this phone'), findsOneWidget);
      expect(find.byKey(const Key('kindSwitch')), findsOneWidget, reason: 'dimmed, not hidden');
      expect(find.text('Eva Novak'), findsNothing);
      await tester.tap(find.byTooltip('Turn off capture log'));
      await tester.pumpAndSettle();
      expect(find.text('Eva Novak'), findsOneWidget);
    });

    testWidgets('the Filters button opens everything: account, date and category', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('filtersButton')));
      await tester.pumpAndSettle();
      expect(find.text('Filters'), findsWidgets);
      expect(find.byKey(const Key('accountFilter')), findsOneWidget);
      expect(find.text('This month'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Food'), findsOneWidget);
    });

    testWidgets('an empty ledger invites a New entry', (tester) async {
      await pump(tester, empty: true);
      expect(find.text('No transactions yet'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'New entry'));
      await tester.pumpAndSettle();
      expect(find.byType(AddTransactionSheet), findsOneWidget);
    });
  });
}
