import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/features/activity/activity_screen.dart';
import 'package:trace_money/features/activity/add_transaction_sheet.dart';
import 'package:trace_money/features/activity/filter_sheet.dart';
import 'package:trace_money/shared/widgets/time_labels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

void main() {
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
      expect(
        describeRange(DateTime(2026, 10, 3), DateTime(2026, 10, 9)),
        '3 Oct – 9 Oct',
      );
      expect(
        describeRange(DateTime(2026, 10, 3), DateTime(2026, 10, 3)),
        '3 Oct',
      );
    });
  });

  test('highlightMatches bolds every match, case-insensitively', () {
    final span = highlightMatches('Swiggy Instamart swiggy', 'SWIG');
    final bold = span.children!
        .whereType<TextSpan>()
        .where((s) => s.style?.fontWeight == FontWeight.w800)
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
    await tester.tap(find.text('Category'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Food'));
    await tester.pump();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(calls.last, 'cat-food');
    // The active filter shows as a removable chip.
    expect(find.byType(InputChip), findsOneWidget);
    await tester.tap(find.byTooltip('Remove Food filter'));
    await tester.pumpAndSettle();
    expect(calls.last, isNull);
    expect(find.byType(InputChip), findsNothing);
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
    await tester.enterText(find.byType(TextField), 'swiggy');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ActivityScreen)),
    );
    expect(container.read(searchHistoryProvider), ['swiggy']);
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ActionChip, 'swiggy'), findsOneWidget);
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
      for (final label in ['All', 'Spent', 'Income', 'Moved']) {
        expect(find.text(label), findsOneWidget);
      }
      await tester.tap(find.text('Moved'));
      await tester.pumpAndSettle();
      expect(types.last, 'transfer');
      await tester.tap(find.text('Spent'));
      await tester.pumpAndSettle();
      expect(types.last, 'expense');
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      expect(types.last, isNull);
    });

    testWidgets(
      'the Captures pill swaps the list for the capture log and back',
      (tester) async {
        await pump(tester);
        await tester.tap(find.text('Captures'));
        await tester.pumpAndSettle();
        expect(
          find.text('Moved'),
          findsNothing,
          reason: 'segments step aside for the log',
        );
        expect(find.text('Eva Novak'), findsNothing);
        await tester.tap(find.text('Captures'));
        await tester.pumpAndSettle();
        expect(find.text('Eva Novak'), findsOneWidget);
      },
    );

    testWidgets('the round date button opens a dates-only sheet', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.byTooltip('Pick dates'));
      await tester.pumpAndSettle();
      expect(find.text('Dates'), findsOneWidget);
      expect(find.text('This month'), findsOneWidget);
      expect(
        find.widgetWithText(ChoiceChip, 'Food'),
        findsNothing,
        reason: 'categories live behind the Category pill',
      );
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
