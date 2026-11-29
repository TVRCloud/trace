import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/stats_api.dart';
import 'package:trace_money/core/spend_trend.dart';
import 'package:trace_money/features/home/overview_hero.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/harness.dart';

List<DayTotal> _days(Map<int, int> spends, {Map<int, int> income = const {}}) => [
  for (final d in {...spends.keys, ...income.keys}) DayTotal(day: d, income: income[d] ?? 0, expense: spends[d] ?? 0),
];

void main() {
  group('buildSpendTrend', () {
    test('a week inside one month runs Monday to Sunday with later days marked as to come', () {
      // Thursday 19 November 2026.
      final t = buildSpendTrend(
        now: DateTime(2026, 11, 19, 15),
        thisMonth: _days({16: 1000, 17: 2000, 19: 500, 20: 9999}, income: {16: 50000}),
        lastMonth: const [],
      );
      expect(t.week.first.day, DateTime(2026, 11, 16));
      expect(t.week.last.day, DateTime(2026, 11, 22));
      expect(t.weekSpent, 1000 + 2000 + 500 + 9999);
      expect(t.week.where((d) => d.future).map((d) => d.day.day), [20, 21, 22]);
      expect(t.weekIncome, 50000);
      expect(t.month, hasLength(30));
    });

    test('a week that starts in last month reads those days from last month', () {
      // Tuesday 3 November 2026: the week began on Monday 2 November; Sunday 1 November belongs to last week.
      final t = buildSpendTrend(
        now: DateTime(2026, 11, 3),
        thisMonth: _days({2: 100, 3: 200}),
        lastMonth: _days({26: 7000, 27: 3000, 31: 50}),
      );
      expect(t.week.first.day, DateTime(2026, 11, 2));
      expect(t.weekSpent, 300);
      // Last week up to the same weekday: Monday 26 and Tuesday 27 October.
      expect(t.lastWeekSpent, 10000);
    });

    test('week starting on the 1st of a month pulls last week from the month before', () {
      // Wednesday 2 December 2026; week began Monday 30 November.
      final t = buildSpendTrend(
        now: DateTime(2026, 12, 2),
        thisMonth: _days({1: 400, 2: 600}),
        lastMonth: _days({30: 1000, 23: 5, 24: 6, 25: 7}),
      );
      expect(t.week.first.day, DateTime(2026, 11, 30));
      expect(t.weekSpent, 2000);
      expect(t.lastWeekSpent, 18);
    });

    test('last month counts only up to today\'s date and a usual day divides by the days so far', () {
      final t = buildSpendTrend(
        now: DateTime(2026, 11, 10),
        thisMonth: _days({1: 1000, 5: 1000}),
        lastMonth: _days({3: 300, 10: 700, 11: 99999}),
      );
      expect(t.lastMonthSpent, 1000);
      expect(t.monthSpent, 2000);
      expect(t.usualDay, 200);
    });

    test('nothing to go on yet on the first day gives no usual day', () {
      final t = buildSpendTrend(now: DateTime(2026, 11, 1), thisMonth: const [], lastMonth: const []);
      expect(t.usualDay, isNull);
    });
  });

  group('OverviewHero', () {
    final trend = buildSpendTrend(
      now: DateTime.now(),
      thisMonth: _days({DateTime.now().day: 123400}, income: {1: 8000000}),
      lastMonth: _days({1: 10}),
    );
    const summary = Summary(stats: MonthlyStats(income: 8000000, expense: 123400));

    Widget hero({required bool month, bool hidden = false, SpendTrend? t, ValueChanged<bool>? onMonth}) => Center(
      child: SingleChildScrollView(
        child: OverviewHero(
          summary: summary,
          trend: t,
          month: month,
          hidden: hidden,
          onMonthChanged: onMonth ?? (_) {},
          onToggleHidden: () {},
        ),
      ),
    );

    for (final (b, scale) in variants) {
      testWidgets('fits without overflow (${b.name}, ${scale}x)', (tester) async {
        usePhone(tester);
        await tester.pumpWidget(harness(screen: Scaffold(body: hero(month: false, t: trend)), brightness: b, textScale: scale));
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);
        expect(find.text('Spent this week'), findsOneWidget);
      });
    }

    testWidgets('switching to Month calls back and the label follows', (tester) async {
      usePhone(tester);
      bool? asked;
      await tester.pumpWidget(
        harness(screen: Scaffold(body: hero(month: false, t: trend, onMonth: (m) => asked = m)), brightness: Brightness.dark),
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(find.text('Month'));
      expect(asked, isTrue);
      await tester.pumpWidget(harness(screen: Scaffold(body: hero(month: true, t: trend)), brightness: Brightness.dark));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Spent this month'), findsOneWidget);
    });

    testWidgets('hidden amounts never show a figure', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(harness(screen: Scaffold(body: hero(month: true, hidden: true, t: trend)), brightness: Brightness.light));
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('1,234'), findsNothing);
      expect(find.textContaining('80,000'), findsNothing);
      expect(find.textContaining('••••'), findsWidgets);
    });

    testWidgets('without day figures the month still shows from the summary and the week waits', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(harness(screen: Scaffold(body: hero(month: true)), brightness: Brightness.dark));
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('1,234'), findsOneWidget);
      await tester.pumpWidget(harness(screen: Scaffold(body: hero(month: false)), brightness: Brightness.dark));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('—'), findsWidgets);
    });

    testWidgets('holding a day bar reads that day and does not press the whole page in', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(
          screen: Scaffold(
            body: Center(
              child: SingleChildScrollView(
                child: OverviewHero(
                  summary: summary,
                  trend: trend,
                  month: false,
                  hidden: false,
                  onMonthChanged: (_) {},
                  onToggleHidden: () {},
                  onTap: () {},
                ),
              ),
            ),
          ),
          brightness: Brightness.dark,
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      final bars = tester.getRect(find.text('M'));
      final g = await tester.startGesture(bars.center.translate(0, -30));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining(RegExp(r': .+ spent$')), findsOneWidget, reason: 'the held day is written under the figure');
      final scale = tester.widget<AnimatedScale>(
        find.ancestor(of: find.text('Spent this week'), matching: find.byType(AnimatedScale)).first,
      );
      expect(scale.scale, 1, reason: 'the page stays put while a bar is held');
      await g.up();
      await tester.pump(const Duration(seconds: 1));
    });
  });
}

