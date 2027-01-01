import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:trace_money/core/api/models.dart' show Settings;
import 'package:trace_money/core/currencies.dart';
import 'package:trace_money/core/dates.dart';
import 'package:trace_money/shared/widgets/rows.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/overview_api.dart';
import 'package:trace_money/core/api/weekly_review_api.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/weekly_review.dart';
import 'package:trace_money/features/weekly_review/weekly_review_screen.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

Map<String, dynamic> weeklyJson({
  bool running = false,
  int spent = 120000,
  int previous = 150000,
  int? daysOver = 2,
  bool near = true,
  bool empty = false,
}) => {
  'from': '2026-11-02',
  'to': '2026-11-08',
  'running': running,
  'spent': empty ? 0 : spent,
  'income': empty ? 0 : 500000,
  'previousSpent': previous,
  'topCategories': empty
      ? []
      : [
          {'categoryId': 'cat-food', 'spent': 80000},
          {'categoryId': null, 'spent': 40000},
        ],
  'biggest': empty
      ? []
      : [
          {
            'id': 't1',
            'payee': 'Swiggy',
            'categoryId': 'cat-food',
            'amount': 60000,
            'localDate': '2026-11-03',
          },
        ],
  'daysOverLimit': daysOver,
  'budgetsNearLimit': near
      ? [
          {
            'categoryId': 'cat-food',
            'spent': 90000,
            'limit': 100000,
            'over': false,
          },
        ]
      : [],
};

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

class _Settings extends SettingsController {
  _Settings(this.initial);
  final Settings initial;
  @override
  Future<Settings?> build() async => initial;
}

void main() {
  group('models', () {
    test('weekly review parses every part', () {
      final r = WeeklyReview.fromJson(weeklyJson());
      expect(r.from, '2026-11-02');
      expect(r.spent, 120000);
      expect(r.topCategories.last.categoryId, isNull);
      expect(r.biggest.single.payee, 'Swiggy');
      expect(r.daysOverLimit, 2);
      expect(r.budgetsNearLimit.single.over, isFalse);
      expect(r.isEmpty, isFalse);
      expect(
        WeeklyReview.fromJson(weeklyJson(daysOver: null)).daysOverLimit,
        isNull,
      );
      expect(WeeklyReview.fromJson(weeklyJson(empty: true)).isEmpty, isTrue);
    });

    test('a bad body is BAD_RESPONSE', () {
      expect(
        () => WeeklyReview.fromJson({'spent': 1}),
        throwsA(isA<ApiException>()),
      );
    });

    test('overview limits: object or null, left negative when over', () {
      final base = overviewJson();
      final none = Overview.fromJson({
        ...base,
        'limits': {'daily': null, 'weekly': null},
      });
      expect(none.limits.any, isFalse);
      final o = Overview.fromJson({
        ...base,
        'limits': {
          'daily': {'limit': 100000, 'spent': 130000, 'left': -30000},
          'weekly': null,
        },
      });
      expect(o.limits.daily!.over, isTrue);
      expect(o.limits.daily!.used, 1.0);
      expect(o.limits.weekly, isNull);
      expect(Overview.fromJson(base).limits.any, isFalse);
    });

    test('week helpers', () {
      expect(shiftWeek('2026-11-02', -1), '2026-10-26');
      expect(shiftWeek('2026-12-28', 1), '2027-01-04');
      expect(weekRangeLabel('2026-11-02', '2026-11-08', now: DateTime(2026, 11, 10)), '2 Nov – 8 Nov');
      String m(int p) => '$p';
      final r = WeeklyReview.fromJson(weeklyJson());
      expect(weekChangeText(r, money: m), '30000 less than the week before');
      expect(
        weekChangeText(
          WeeklyReview.fromJson(weeklyJson(running: true, spent: 200000)),
          money: m,
        ),
        '50000 more than the week before so far',
      );
      expect(
        weekChangeText(
          WeeklyReview.fromJson(weeklyJson(previous: 120000)),
          money: m,
        ),
        'Same as the week before',
      );
    });
  });

  group('screen', () {
    Future<void> pump(
      WidgetTester tester,
      Future<WeeklyReview> Function(String? week) load, {
      bool hidden = false,
      double scale = 1,
      String? initialWeek,
      DateTime? now,
    }) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(
          screen: WeeklyReviewScreen(initialWeek: initialWeek),
          brightness: Brightness.light,
          textScale: scale,
          native: FakeNative(),
          extra: [
            weeklyReviewProvider.overrideWith((ref, week) => load(week)),
            if (hidden) balanceHiddenProvider.overrideWith(_Hidden.new),
            if (now != null) zonedNowProvider.overrideWith((ref) => now),
          ],
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows the week, change in words and every section', (
      tester,
    ) async {
      // A day in the fixture's year, so the range is written without it.
      await pump(tester, (_) async => WeeklyReview.fromJson(weeklyJson()), now: DateTime(2026, 11, 10, 12));
      expect(find.text('2 Nov – 8 Nov'), findsOneWidget);
      expect(find.textContaining('less than the week before'), findsOneWidget);
      expect(find.text('Top categories'), findsOneWidget);
      expect(find.text('Swiggy'), findsOneWidget);
      expect(find.text('Daily limit'), findsOneWidget);
      expect(find.text('Budgets close to the limit'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a budget over by under ₹0.50 keeps its paise; TalkBack reads the figures shown', (tester) async {
      final handle = tester.ensureSemantics();
      final json = weeklyJson(spent: 120040);
      json['budgetsNearLimit'] = [
        {'categoryId': 'cat-food', 'spent': 100040, 'limit': 100000, 'over': true},
      ];
      await pump(tester, (_) async => WeeklyReview.fromJson(json));
      expect(find.text('₹0.40 over'), findsOneWidget, reason: 'never "₹0 over"');
      expect(find.text('₹1,000 of ₹1,000'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('budget, 1,000 rupees of 1,000 rupees, over')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('1,200 rupees')), findsWidgets, reason: 'the spent figure is read whole, as shown');
      handle.dispose();
    });

    testWidgets('opens at the week it was given, and the running week without one', (tester) async {
      final asked = <String?>[];
      await pump(tester, (w) async {
        asked.add(w);
        return WeeklyReview.fromJson(weeklyJson());
      }, initialWeek: '2026-12-07');
      expect(asked.first, '2026-12-07');
      asked.clear();
      await pump(tester, (w) async {
        asked.add(w);
        return WeeklyReview.fromJson(weeklyJson());
      });
      expect(asked.first, isNull);
    });

    testWidgets('the split line shows with the split on, masked by Hide balance (ADR 0036)', (tester) async {
      Future<WeeklyReview> withSplit(String? _) async => WeeklyReview.fromJson({
        ...weeklyJson(),
        'split': {'needs': 320000, 'wants': 190000, 'wantsShare': 22, 'planWants': 30},
      });
      await pump(tester, withSplit);
      expect(
        find.text('This week: ₹3,200 on needs, ₹1,900 on wants. Wants are at 22% of take-home this month (plan 30%).'),
        findsOneWidget,
      );
    });

    testWidgets('the split line is masked by Hide balance', (tester) async {
      await pump(
        tester,
        (_) async => WeeklyReview.fromJson({
          ...weeklyJson(),
          'split': {'needs': 320000, 'wants': 190000, 'wantsShare': 22, 'planWants': 30},
        }),
        hidden: true,
      );
      expect(find.byKey(const Key('weeklySplit')), findsOneWidget);
      expect(find.textContaining('3,200'), findsNothing);
    });

    testWidgets('no split line while the split is off', (tester) async {
      await pump(tester, (_) async => WeeklyReview.fromJson(weeklyJson()));
      expect(find.byKey(const Key('weeklySplit')), findsNothing);
    });

    testWidgets('limit and budget sections hide when they have nothing', (
      tester,
    ) async {
      await pump(
        tester,
        (_) async =>
            WeeklyReview.fromJson(weeklyJson(daysOver: null, near: false)),
      );
      expect(find.text('Daily limit'), findsNothing);
      expect(find.text('Budgets close to the limit'), findsNothing);
    });

    testWidgets('a running week says so far and cannot go forward', (
      tester,
    ) async {
      await pump(
        tester,
        (_) async => WeeklyReview.fromJson(weeklyJson(running: true)),
      );
      expect(find.textContaining('so far'), findsWidgets);
      final next = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, LucideIcons.chevronRight),
      );
      expect(next.onPressed, isNull);
    });

    testWidgets('previous week asks for the week before', (tester) async {
      final asked = <String?>[];
      await pump(tester, (w) async {
        asked.add(w);
        return WeeklyReview.fromJson(weeklyJson());
      });
      await tester.tap(find.byTooltip('Previous week'));
      await tester.pumpAndSettle();
      expect(asked, [null, '2026-10-26']);
    });

    testWidgets('hidden balance masks the amounts', (tester) async {
      await pump(
        tester,
        (_) async => WeeklyReview.fromJson(weeklyJson()),
        hidden: true,
      );
      expect(find.textContaining('1,200'), findsNothing);
      expect(find.textContaining('••••'), findsWidgets);
    });

    testWidgets('loading shows skeletons', (tester) async {
      usePhone(tester);
      final c = Completer<WeeklyReview>();
      await tester.pumpWidget(
        harness(
          screen: const WeeklyReviewScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [weeklyReviewProvider.overrideWith((ref, week) => c.future)],
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.bySemanticsLabel('Loading this week'), findsOneWidget);
      c.complete(WeeklyReview.fromJson(weeklyJson()));
      await tester.pumpAndSettle();
    });

    testWidgets('an error offers Retry, which loads again', (tester) async {
      var calls = 0;
      await pump(tester, (_) async {
        calls++;
        if (calls == 1) throw const ApiException(code: 'NETWORK', message: '');
        return WeeklyReview.fromJson(weeklyJson());
      });
      expect(find.text('Retry'), findsOneWidget);
      // The arrows stay usable while the week failed.
      expect(tester.widget<RoundIconButton>(find.byWidgetPredicate((w) => w is RoundIconButton && w.tooltip == 'Previous week')).onPressed, isNotNull);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Top categories'), findsOneWidget);
    });

    testWidgets('an empty week says so', (tester) async {
      await pump(
        tester,
        (_) async => WeeklyReview.fromJson(
          weeklyJson(empty: true, daysOver: null, near: false),
        ),
      );
      expect(find.text('Nothing this week'), findsOneWidget);
    });

    testWidgets('survives 200% text', (tester) async {
      await pump(
        tester,
        (_) async => WeeklyReview.fromJson(weeklyJson()),
        scale: 2,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('weekly limit', () {
    testWidgets('the Weekly recap holds the weekly limit row', (tester) async {
      usePhone(tester, logical: const Size(400, 3000));
      await tester.pumpWidget(
        harness(
          screen: const WeeklyReviewScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [settingsProvider.overrideWith(() => _Settings(const Settings()))],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('weeklyLimit')), findsOneWidget);
    });
  });
}
