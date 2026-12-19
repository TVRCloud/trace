import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/activity/activity_info_line.dart';
import 'package:trace_money/features/activity/activity_screen.dart';
import 'package:trace_money/features/activity/ledger_row.dart';
import 'package:trace_money/shared/widgets/time_labels.dart';

import 'helpers/fixtures.dart';
import 'helpers/fonts.dart';
import 'helpers/harness.dart';

Future<ProviderContainer> pumpAct(
  WidgetTester tester, {
  double textScale = 1,
  Brightness brightness = Brightness.light,
  TransactionFetcher? fetcher,
}) async {
  usePhone(tester, logical: const Size(400, 1200));
  await tester.pumpWidget(
    harness(screen: const ActivityScreen(), brightness: brightness, textScale: textScale, fetcher: fetcher),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(ActivityScreen)));
}

Future<void> openSearch(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('searchButton')));
  await tester.pumpAndSettle();
}

Future<void> type(WidgetTester tester, String q) async {
  await tester.enterText(find.byType(TextField), q);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

ActivityState _state(List<LedgerTransaction> items, {String? next}) =>
    ActivityState(items: items, nextCursor: next, loading: false);

void main() {
  setUpAll(loadRealFonts);
  final txns = [for (final m in ledgerJson()) LedgerTransaction.fromJson(m)];

  for (final width in [360.0, 390.0]) {
    testWidgets('the four kind labels each fit on one line at 1x on a $width dp phone (never ellipsized)', (tester) async {
      usePhone(tester, logical: Size(width, 900));
      await tester.pumpWidget(harness(screen: const ActivityScreen(), brightness: Brightness.light));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('kindSwitch')), findsOneWidget, reason: 'the switch, not the All pill');
      final track = tester.getRect(find.byKey(const Key('kindSwitch')));
      var right = track.left;
      for (final label in ['All', 'Spent', 'Received', 'Moved']) {
        final f = find.descendant(of: find.byKey(const Key('kindSwitch')), matching: find.text(label));
        final para = tester.renderObject<RenderParagraph>(f);
        expect(para.didExceedMaxLines, isFalse, reason: label);
        final box = tester.getRect(f);
        expect(box.left, greaterThanOrEqualTo(track.left), reason: '$label inside the track');
        expect(box.right, lessThanOrEqualTo(track.right), reason: '$label inside the track');
        expect(box.left, greaterThanOrEqualTo(right - 0.5), reason: '$label does not overlap the one before');
        right = box.right;
      }
    });
  }

  for (final scale in [1.0, 2.0]) {
    testWidgets('no layout shift: the header and the first day header (where the list starts) sit still in every state (text x$scale)', (tester) async {
      final c = await pumpAct(tester, textScale: scale);
      Rect rect(Finder f) => tester.getRect(f.first);
      final control = rect(find.byKey(const Key('searchButton'))).top;
      final info = rect(find.byType(ActivityInfoLine));
      final rowTop = tester.getTopLeft(find.byType(DayHeader).first).dy;
      final controlRow = tester.getSize(find.byType(AnimatedSwitcher).first);

      void same(String state) {
        expect(tester.getRect(find.byType(ActivityInfoLine)), info, reason: '$state: info line');
        expect(tester.getSize(find.byType(AnimatedSwitcher).first), controlRow, reason: '$state: control row');
      }

      // Search mode, empty.
      await openSearch(tester);
      same('search');
      expect(tester.getTopLeft(find.byType(DayHeader).first).dy, rowTop, reason: 'search mode');
      // Typing with results.
      await type(tester, 'a');
      same('typing');
      expect(find.byType(LedgerRow), findsWidgets);
      expect(tester.getTopLeft(find.byType(DayHeader).first).dy, rowTop, reason: 'typing');
      await tester.tap(find.byTooltip('Close search'));
      await tester.pumpAndSettle();
      expect(rect(find.byKey(const Key('searchButton'))).top, control);
      // A filter on.
      await c.read(activityFeedProvider.notifier).setFilter(const ActivityFilter(categoryId: 'cat-food'));
      await tester.pumpAndSettle();
      same('filter');
      expect(tester.getTopLeft(find.byType(DayHeader).first).dy, rowTop, reason: 'filter on');
      await c.read(activityFeedProvider.notifier).setFilter(const ActivityFilter());
      // Captures on.
      c.read(activityTabProvider.notifier).set(ActivityTab.captures);
      await tester.pumpAndSettle();
      same('captures');
      expect(find.text('Capture log on this phone'), findsOneWidget);
    });
  }

  testWidgets('Spent filters type=expense', (tester) async {
    final types = <String?>[];
    await pumpAct(
      tester,
      fetcher: ({cursor, required limit, type, accountId, search, categoryId, dateFrom, dateTo}) {
        types.add(type);
        return fakeFetch(cursor: cursor, limit: limit, type: type);
      },
    );
    await tester.tap(find.text('Spent'));
    await tester.pumpAndSettle();
    expect(types.last, 'expense');
  });

  testWidgets('the back arrow clears the query and returns; system back closes search first', (tester) async {
    final searches = <String?>[];
    await pumpAct(
      tester,
      fetcher: ({cursor, required limit, type, accountId, search, categoryId, dateFrom, dateTo}) {
        searches.add(search);
        return fakeFetch(cursor: cursor, limit: limit, search: search);
      },
    );
    await openSearch(tester);
    expect(find.text('Try a payee, a note or an amount like 499'), findsOneWidget);
    await type(tester, 'swiggy');
    expect(searches.last, 'swiggy');
    // Unfocusing keeps search mode and its query.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.byTooltip('Close search'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.byKey(const Key('searchButton')), findsOneWidget);
    expect(searches.last, '');

    await openSearch(tester);
    await type(tester, 'swiggy');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.byKey(const Key('searchButton')), findsOneWidget);
  });

  testWidgets('filter chips clear one filter, Clear clears all, Filters shows a count', (tester) async {
    final c = await pumpAct(tester);
    expect(find.byKey(const Key('filterBadge')), findsNothing);
    await c
        .read(activityFeedProvider.notifier)
        .setFilter(const ActivityFilter(accountId: 'acc1', categoryId: 'cat-food'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const Key('filterBadge')), matching: find.text('2')), findsOneWidget);
    expect(find.bySemanticsLabel('Filters, 2 on'), findsOneWidget);
    expect(find.byTooltip('Remove HDFC Savings filter'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove Food filter'));
    await tester.pumpAndSettle();
    final f = c.read(activityFeedProvider).filter;
    expect(f.categoryId, isNull);
    expect(f.accountId, 'acc1');
    await c
        .read(activityFeedProvider.notifier)
        .setFilter(const ActivityFilter(accountId: 'acc1', categoryId: 'cat-food'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(c.read(activityFeedProvider).filter.accountId, isNull);
    expect(c.read(activityFeedProvider).filter.categoryId, isNull);
    expect(find.byKey(const Key('filterBadge')), findsNothing);
  });

  test('search summary: count and spent, More than N, none, filters', () {
    final spent = txns.where((t) => t.type == 'expense').fold<int>(0, (a, t) => a + t.amount);
    expect(spent, greaterThan(0));
    final done = searchSummary(_state(txns), hidden: false);
    expect(done, startsWith('${txns.length} results · ₹'));
    expect(done, endsWith(' spent'));
    expect(searchSummary(_state(txns), hidden: true), contains('₹ ••••'));
    expect(searchSummary(_state(txns, next: 'c'), hidden: false), 'More than ${txns.length} results');
    expect(searchSummary(_state(const []), hidden: false), 'No results');
    expect(searchSummary(_state(txns, next: 'c'), hidden: false, filters: 2), endsWith('· 2 filters'));
    expect(searchSummary(_state([txns.firstWhere((t) => t.type == 'income')]), hidden: false), '1 result');
  });

  testWidgets('search mode says how many results', (tester) async {
    await pumpAct(tester);
    await openSearch(tester);
    await type(tester, 'a');
    expect(find.textContaining(' results'), findsWidgets);
    expect(find.textContaining(' spent'), findsOneWidget);
  });

  testWidgets('resting line shows the month so far with the real figure, masked by Hide balance', (tester) async {
    final c = await pumpAct(tester);
    final month = DateFormat('MMMM').format(DateTime.now());
    expect(find.text('$month so far · ₹23,451 spent'), findsOneWidget);
    c.read(balanceHiddenProvider.notifier).toggle();
    await tester.pumpAndSettle();
    expect(find.text('$month so far · ₹ •••• spent'), findsOneWidget);
    expect(find.textContaining('23,451'), findsNothing);
  });

  testWidgets('at large text the figure comes first so it never clips', (tester) async {
    await pumpAct(tester, textScale: 2);
    final month = DateFormat('MMMM').format(DateTime.now());
    expect(find.text('₹23,451 spent · $month'), findsOneWidget);
  });

  testWidgets('every header control is a 48 dp target', (tester) async {
    await pumpAct(tester);
    for (final k in ['searchButton', 'filtersButton']) {
      expect(tester.getSize(find.byKey(Key(k))), const Size(48, 48));
    }
    expect(tester.getSize(find.byType(ActivityInfoLine)).height, 48);
    await tester.tap(find.byKey(const Key('filtersButton')));
    await tester.pumpAndSettle();
  });

  testWidgets('large text swaps the switch for the kind picker', (tester) async {
    await pumpAct(tester);
    expect(find.byKey(const Key('kindSwitch')), findsOneWidget);
    expect(find.byKey(const Key('kindPicker')), findsNothing);
    await pumpAct(tester, textScale: 2);
    expect(find.byKey(const Key('kindSwitch')), findsNothing);
    expect(find.bySemanticsLabel('Kind: All'), findsOneWidget);
    await tester.tap(find.byKey(const Key('kindPicker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spent').last);
    await tester.pumpAndSettle();
    expect(find.text('Spent'), findsOneWidget);
  });
}
