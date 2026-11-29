import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/overview_api.dart';
import 'package:trace_money/core/spend_trend.dart';
import 'package:trace_money/features/home/overview_hero.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/harness.dart';

/// An overview as `GET /api/overview` sends it, for a fixed Thursday (19 November 2026).
Map<String, dynamic> _overview({
  Map<String, int> weekSpent = const {
    '2026-11-16': 1000,
    '2026-11-17': 2000,
    '2026-11-19': 500,
  },
  int monthSpent = 3500,
  int weekPrev = 10000,
  int monthPrev = 1000,
  String today = '2026-11-19',
  int usualDay = 184,
}) {
  final monday = DateTime(2026, 11, 16);
  String ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  final todayDay = int.parse(today.split('-')[2]);
  return {
    'today': today,
    'week': {
      'from': '2026-11-16',
      'spent': weekSpent.values.fold<int>(0, (a, b) => a + b),
      'income': 50000,
      'previousSpent': weekPrev,
      'days': [
        for (var i = 0; i < 7; i++)
          {
            'date': ymd(monday.add(Duration(days: i))),
            'spent': weekSpent[ymd(monday.add(Duration(days: i)))] ?? 0,
            'future': monday
                .add(Duration(days: i))
                .isAfter(DateTime(2026, 11, 19)),
          },
      ],
    },
    'month': {
      'from': '2026-11-01',
      'spent': monthSpent,
      'income': 8000000,
      'previousSpent': monthPrev,
      'usualDay': usualDay,
      'days': [
        for (var d = 1; d <= todayDay; d++)
          {
            'date': '2026-11-${d.toString().padLeft(2, '0')}',
            'spent': 0,
            'future': false,
          },
      ],
    },
    'byCategory': <Object>[],
    'recent': <Object>[],
    'budgets': {'count': 0, 'limit': 0, 'spent': 0},
    'reviewCount': 0,
  };
}

SpendTrend _trend([Map<String, dynamic>? o]) =>
    SpendTrend.fromOverview(Overview.fromJson(o ?? _overview()));

void main() {
  group('SpendTrend.fromOverview', () {
    test(
      'the week is the server\'s seven days with later days marked as to come',
      () {
        final t = _trend();
        expect(t.week.first.day, DateTime(2026, 11, 16));
        expect(t.week.last.day, DateTime(2026, 11, 22));
        expect(t.week.map((d) => d.spent).toList(), [
          1000,
          2000,
          0,
          500,
          0,
          0,
          0,
        ]);
        expect(t.week.where((d) => d.future).map((d) => d.day.day), [
          20,
          21,
          22,
        ]);
        expect(t.weekSpent, 3500);
        expect(t.weekIncome, 50000);
      },
    );

    test('the month runs to its last day, days after today are stubs', () {
      final t = _trend();
      expect(t.month, hasLength(30));
      expect(t.month.where((d) => d.future).first.day.day, 20);
      expect(t.month.where((d) => !d.future), hasLength(19));
      expect(t.monthSpent, 3500);
      expect(t.monthIncome, 8000000);
    });

    test('"before" figures and a usual day come from the server', () {
      final t = _trend();
      expect(t.lastWeekSpent, 10000);
      expect(t.lastMonthSpent, 1000);
      expect(t.usualDay, 184);
    });

    test('nothing to go on yet on the first day gives no usual day', () {
      final t = _trend(
        _overview(
          today: '2026-11-01',
          monthSpent: 0,
          weekSpent: const {},
          usualDay: 0,
        ),
      );
      expect(t.usualDay, isNull);
    });

    test('an answer without a week is a bad response', () {
      expect(
        () => Overview.fromJson({'today': '2026-11-19'}),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('OverviewHero', () {
    final trend = _trend(_overview(monthSpent: 123400));
    const summary = Summary(
      stats: MonthlyStats(income: 8000000, expense: 123400),
    );

    Widget hero({
      required bool month,
      bool hidden = false,
      SpendTrend? t,
      ValueChanged<bool>? onMonth,
    }) => Center(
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
      testWidgets('fits without overflow (${b.name}, ${scale}x)', (
        tester,
      ) async {
        usePhone(tester);
        await tester.pumpWidget(
          harness(
            screen: Scaffold(body: hero(month: false, t: trend)),
            brightness: b,
            textScale: scale,
          ),
        );
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);
        expect(find.text('Spent this week'), findsOneWidget);
      });
    }

    testWidgets('switching to Month calls back and the label follows', (
      tester,
    ) async {
      usePhone(tester);
      bool? asked;
      await tester.pumpWidget(
        harness(
          screen: Scaffold(
            body: hero(month: false, t: trend, onMonth: (m) => asked = m),
          ),
          brightness: Brightness.dark,
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(find.text('Month'));
      expect(asked, isTrue);
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: hero(month: true, t: trend)),
          brightness: Brightness.dark,
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Spent this month'), findsOneWidget);
    });

    testWidgets('hidden amounts never show a figure', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: hero(month: true, hidden: true, t: trend)),
          brightness: Brightness.light,
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('1,234'), findsNothing);
      expect(find.textContaining('80,000'), findsNothing);
      expect(find.textContaining('••••'), findsWidgets);
    });

    testWidgets(
      'without day figures the month still shows from the summary and the week waits',
      (tester) async {
        usePhone(tester);
        await tester.pumpWidget(
          harness(
            screen: Scaffold(body: hero(month: true)),
            brightness: Brightness.dark,
          ),
        );
        await tester.pump(const Duration(seconds: 2));
        expect(find.textContaining('1,234'), findsOneWidget);
        await tester.pumpWidget(
          harness(
            screen: Scaffold(body: hero(month: false)),
            brightness: Brightness.dark,
          ),
        );
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('—'), findsWidgets);
      },
    );

    testWidgets(
      'holding a day bar reads that day and does not press the whole page in',
      (tester) async {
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
        expect(
          find.textContaining(RegExp(r': .+ spent$')),
          findsOneWidget,
          reason: 'the held day is written under the figure',
        );
        final scale = tester.widget<AnimatedScale>(
          find
              .ancestor(
                of: find.text('Spent this week'),
                matching: find.byType(AnimatedScale),
              )
              .first,
        );
        expect(
          scale.scale,
          1,
          reason: 'the page stays put while a bar is held',
        );
        await g.up();
        await tester.pump(const Duration(seconds: 1));
      },
    );
  });
}
