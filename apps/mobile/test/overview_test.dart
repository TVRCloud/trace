import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/overview_api.dart';
import 'package:trace_money/core/spend_trend.dart';
import 'package:trace_money/features/home/home_hero.dart';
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

  group('HomeHero', () {
    Overview ov({Map<String, dynamic>? plan, int weekPrev = 10000, Map<String, dynamic>? limits}) {
      return Overview.fromJson({..._overview(weekPrev: weekPrev), 'plan': ?plan, 'limits': ?limits});
    }

    Map<String, dynamic> plan({int left = 940000, int? today = 61000, int? over, bool own = false}) => {
      'usesDailyLimit': own,
      'leftToSpend': left,
      'perDay': 99000,
      'leftToday': today,
      'daysLeft': 11,
      'overBy': ?over,
    };

    Widget hero(Overview o, {bool hidden = false}) => Center(
      child: SingleChildScrollView(
        child: HomeHero(overview: o, hidden: hidden, onToggleHidden: () {}),
      ),
    );

    test('with a plan the hero is what is left today, then the month', () {
      final t = HomeHeroText.of(ov(plan: plan()), hidden: false);
      expect(t.label, 'Left to spend today');
      expect(t.figure, 61000);
      expect(t.line, '₹9,400 left this month');
    });

    test('past today\'s amount, over plan and no per-day figure', () {
      final past = HomeHeroText.of(ov(plan: plan(today: -20000)), hidden: false);
      expect(past.label, "Past today's amount");
      expect(past.figure, 20000);
      final over = HomeHeroText.of(ov(plan: plan(left: -230000, today: null, over: 230000)), hidden: false);
      expect(over.label, 'More than planned this month');
      expect(over.figure, 230000);
      final none = HomeHeroText.of(ov(plan: plan(today: null)), hidden: false);
      expect(none.label, 'Left to spend this month');
      expect(none.figure, 940000);
    });

    test('an own daily amount sets left today and is the amount the line quotes', () {
      final limits = {
        'daily': {'limit': 50000, 'spent': 20000, 'left': 30000},
      };
      final t = HomeHeroText.of(ov(plan: plan(own: true), limits: limits), hidden: false);
      expect(t.label, 'Left to spend today');
      expect(t.figure, 30000);
      expect(t.line, '₹9,400 left this month · your ₹500 a day');
      expect(HomeHeroText.of(ov(plan: plan(own: true), limits: limits), hidden: true).line, isNot(contains('500')));
      // Not used when the plan's own per-day figure is the one in use.
      expect(HomeHeroText.of(ov(plan: plan(), limits: limits), hidden: false).figure, 61000);
    });

    test('without a plan, a daily amount adds a Today line, masked when hidden', () {
      final limits = {
        'daily': {'limit': 100000, 'spent': 39000, 'left': 61000},
      };
      expect(HomeHeroText.of(ov(limits: limits), hidden: false).todayLine, 'Today: ₹610 left of ₹1,000');
      final over = {
        'daily': {'limit': 100000, 'spent': 120000, 'left': -20000},
      };
      expect(HomeHeroText.of(ov(limits: over), hidden: false).todayLine, 'Today: ₹200 over ₹1,000');
      expect(HomeHeroText.of(ov(limits: limits), hidden: true).todayLine, allOf(contains('••••'), isNot(contains('610'))));
      expect(HomeHeroText.of(ov(), hidden: false).todayLine, isNull);
    });

    test('without a plan it is the week against last week', () {
      final t = HomeHeroText.of(ov(), hidden: false);
      expect(t.label, 'Spent this week');
      expect(t.figure, 3500);
      expect(t.line, '₹65 less than by now last week');
      expect(t.note?.less, isTrue);
      expect(HomeHeroText.of(ov(), hidden: true).line, 'Less than by now last week');
    });

    for (final (b, scale) in variants) {
      for (final withPlan in [true, false]) {
        testWidgets('fits without overflow (${b.name}, ${scale}x, plan: $withPlan)', (tester) async {
          usePhone(tester);
          await tester.pumpWidget(
            harness(
              screen: Scaffold(body: hero(ov(plan: withPlan ? plan() : null))),
              brightness: b,
              textScale: scale,
            ),
          );
          await tester.pump(const Duration(seconds: 2));
          expect(tester.takeException(), isNull);
          expect(find.text(withPlan ? 'Left to spend today' : 'Spent this week'), findsWidgets);
          expect(find.text('Plan your month'), withPlan ? findsNothing : findsOneWidget);
        });
      }
    }

    testWidgets('hidden amounts never show a figure', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: hero(ov(plan: plan()), hidden: true)),
          brightness: Brightness.light,
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('610'), findsNothing);
      expect(find.textContaining('9,400'), findsNothing);
      expect(find.textContaining('••••'), findsWidgets);
    });
  });
}
