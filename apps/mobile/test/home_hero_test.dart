import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/overview_api.dart';
import 'package:trace_money/core/month_pace.dart';
import 'package:trace_money/features/home/home_hero.dart';
import 'package:trace_money/features/home/home_hero_parts.dart';
import 'package:trace_money/theme/tokens.dart';

import 'contrast_test.dart' show contrast;
import 'helpers/harness.dart';

/// `GET /api/overview` for a fixed Friday, 18 December 2026 (day 18 of 31, 14 days left with today), the numbers of the
/// design mock: plan 26,000, spent 14,470 so 11,530 left; own daily amount 1,000 with 390 spent today.
Map<String, dynamic> _overview({int monthSpent = 1447000, int week = 154000, int weekPrev = 180000, int todaySpent = 39000}) {
  final monday = DateTime(2026, 12, 14);
  String ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  const spends = [26000, 56000, 12000, 21000, 39000, 0, 0];
  return {
    'today': '2026-12-18',
    'week': {
      'from': '2026-12-14',
      'spent': week,
      'income': 0,
      'previousSpent': weekPrev,
      'days': [
        for (var i = 0; i < 7; i++)
          {'date': ymd(monday.add(Duration(days: i))), 'spent': i == 4 ? todaySpent : spends[i], 'future': i > 4},
      ],
    },
    'month': {'from': '2026-12-01', 'spent': monthSpent, 'income': 0, 'previousSpent': 0, 'days': <Object>[]},
    'byCategory': <Object>[],
    'recent': <Object>[],
    'budgets': {'count': 0, 'limit': 0, 'spent': 0},
    'reviewCount': 0,
  };
}

Overview heroOv({
  bool plan = true,
  int monthSpent = 1447000,
  int left = 1153000,
  int? today = 61000,
  int? perDay = 100000,
  int days = 14,
  int? over,
  int? ownLimit,
  int week = 154000,
  int weekPrev = 180000,
}) => Overview.fromJson({
  ..._overview(monthSpent: monthSpent, week: week, weekPrev: weekPrev),
  if (plan)
    'plan': {
      'usesDailyLimit': ownLimit != null,
      'leftToSpend': left,
      'perDay': perDay,
      'leftToday': today,
      'daysLeft': days,
      'overBy': ?over,
    },
  if (ownLimit != null) 'limits': {'daily': {'limit': ownLimit, 'spent': ownLimit - 61000, 'left': 61000}},
});

Widget heroUnderTest(Overview o, {bool hidden = false, VoidCallback? onTap, VoidCallback? onToggle, VoidCallback? onPlan}) => Center(
  child: SingleChildScrollView(
    child: HomeHero(overview: o, hidden: hidden, onToggleHidden: onToggle ?? () {}, onTap: onTap, onPlan: onPlan),
  ),
);

void main() {
  group('periodOf and monthPace (pure)', () {
    test('the period is the calendar month of today', () {
      final p = periodOf('2026-12-18');
      expect(p.start, DateTime(2026, 12));
      expect(p.end, DateTime(2026, 12, 31));
      expect(p.day, 18);
      expect(p.length, 31);
      expect(periodOf('2028-02-29').length, 29);
      expect(periodOf('2027-02-01').length, 28);
    });

    test('under pace: spent less than an even pace', () {
      final pace = monthPace(period: periodOf('2026-12-18'), monthSpent: 1447000, leftToSpend: 1153000);
      expect(pace.spentFraction, closeTo(0.5565, 0.0001));
      expect(pace.todayFraction, closeTo(18 / 31, 0.0001));
      // An even pace by the end of today is 2,600,000 x 18 / 31 = 1,509,677 paise; 62,677 paise (about 627) under.
      expect(pace.state, PaceState.under);
      expect(pace.rupees, 627);
    });

    test('over pace: spent more than an even pace', () {
      final pace = monthPace(period: periodOf('2026-12-18'), monthSpent: 1700000, leftToSpend: 900000);
      expect(pace.state, PaceState.over);
      expect(pace.rupees, 1903);
    });

    test('over the month: the track is full, never past it, and over pace', () {
      final pace = monthPace(period: periodOf('2026-12-18'), monthSpent: 2700000, leftToSpend: -100000);
      expect(pace.spentFraction, 1);
      expect(pace.state, PaceState.over);
    });

    test('spending with no total: full track, over pace, no amount', () {
      final pace = monthPace(period: periodOf('2026-12-18'), monthSpent: 500000, leftToSpend: -500000);
      expect(pace.state, PaceState.over);
      expect(pace.rupees, isNull);
      expect(pace.spentFraction, 1);
    });

    test('zero month: no words, empty track, the tick still at today', () {
      final pace = monthPace(period: periodOf('2026-12-18'), monthSpent: 0, leftToSpend: 0);
      expect(pace.state, PaceState.none);
      expect(pace.spentFraction, 0);
      expect(pace.todayFraction, closeTo(18 / 31, 1e-9));
      expect(HomeHeroText.paceSpoken(pace, hidden: false), isNull);
    });

    test('spoken: direction only when hidden', () {
      final under = monthPace(period: periodOf('2026-12-18'), monthSpent: 1447000, leftToSpend: 1153000);
      expect(HomeHeroText.paceSpoken(under, hidden: false), '627 rupees under pace');
      expect(HomeHeroText.paceSpoken(under, hidden: true), 'under pace');
      final over = monthPace(period: periodOf('2026-12-18'), monthSpent: 1700000, leftToSpend: 900000);
      expect(HomeHeroText.paceSpoken(over, hidden: true), 'over pace');
    });

    test('the first and last day of the month', () {
      expect(monthPace(period: periodOf('2026-12-01'), monthSpent: 0, leftToSpend: 3100000).todayFraction, closeTo(1 / 31, 1e-9));
      expect(monthPace(period: periodOf('2026-12-31'), monthSpent: 0, leftToSpend: 3100000).todayFraction, 1);
    });
  });

  group('HomeHeroText', () {
    test('on track: figure, "of" the day amount, the month and the pace', () {
      final t = HomeHeroText.of(heroOv(), hidden: false);
      expect(t.label, 'Left to spend today');
      expect(t.figure, 61000);
      expect(t.ofAmount, 100000);
      expect(t.over, isFalse);
      expect(t.monthAmount, 1153000);
      expect(t.monthSuffix, 'left this month');
      expect(t.daysLine, '14 days to go');
      expect(t.weekLine, '₹260 less than last week');
      expect(t.weekNote?.less, isTrue);
      expect(t.summary, contains('627 rupees under pace'));
      expect(t.summary, startsWith('Left to spend today, 610 rupees of 1,000 rupees.'));
    });

    test('over today: "₹240 over", the label changes, no "of"', () {
      final t = HomeHeroText.of(heroOv(today: -24000, left: 1068000, monthSpent: 1532000, week: 239000), hidden: false);
      expect(t.label, "Past today's amount");
      expect(t.figure, 24000);
      expect(t.over, isTrue);
      expect(t.ofAmount, isNull);
      expect(t.monthAmount, 1068000);
      expect(t.weekLine, '₹590 more than last week');
      expect(t.weekNote?.less, isFalse);
    });

    test('over the month: the month line says over, the pace is over', () {
      final t = HomeHeroText.of(heroOv(left: -230000, today: null, perDay: null, over: 230000, monthSpent: 2830000), hidden: false);
      expect(t.label, 'More than planned this month');
      expect(t.figure, 230000);
      expect(t.hasMonth, isTrue);
      expect(t.daysLine, 'Next month starts in 14 days.');
      expect(t.pace?.spentFraction, 1);
      expect(t.summary, contains('over pace'));
    });

    test('no per-day figure: the month figure leads', () {
      final t = HomeHeroText.of(heroOv(today: null, perDay: null), hidden: false);
      expect(t.label, 'Left to spend this month');
      expect(t.figure, 1153000);
      expect(t.monthAmount, isNull);
      expect(t.daysLine, '14 days to go');
    });

    test('an own daily amount sets left today and the "of" amount', () {
      final t = HomeHeroText.of(heroOv(ownLimit: 100000, today: 99000), hidden: false);
      expect(t.figure, 61000);
      expect(t.ofAmount, 100000);
      final lower = HomeHeroText.of(heroOv(ownLimit: 50000), hidden: false);
      expect(lower.ofAmount, 50000);
    });

    test('last day and the day count', () {
      expect(HomeHeroText.of(heroOv(days: 1), hidden: false).daysLine, 'Last day');
      expect(HomeHeroText.of(heroOv(days: 0), hidden: false).daysLine, isNull);
    });

    test('hidden: no figure anywhere, the pace keeps only its direction', () {
      final t = HomeHeroText.of(heroOv(), hidden: true);
      expect(t.summary, isNot(matches(RegExp(r'\d{3}'))));
      expect(t.summary, contains('hidden'));
      expect(t.summary, contains('under pace'));
      expect(t.weekLine, 'Less than last week');
    });

    test('without a plan: the week against this time last week, with a Today line when a daily amount is set', () {
      final t = HomeHeroText.of(heroOv(plan: false), hidden: false);
      expect(t.label, 'Spent this week');
      expect(t.figure, 154000);
      expect(t.line, '₹260 less than this time last week');
      expect(t.note?.less, isTrue);
      expect(t.hasMonth, isFalse);
      expect(t.todayLine, isNull);
      final limits = Overview.fromJson({
        ..._overview(),
        'limits': {'daily': {'limit': 100000, 'spent': 39000, 'left': 61000}},
      });
      expect(HomeHeroText.of(limits, hidden: false).todayLine, 'Today: ₹610 left of ₹1,000');
      final over = Overview.fromJson({
        ..._overview(),
        'limits': {'daily': {'limit': 100000, 'spent': 120000, 'left': -20000}},
      });
      expect(HomeHeroText.of(over, hidden: false).todayLine, 'Today: ₹200 over ₹1,000');
      expect(HomeHeroText.of(limits, hidden: true).todayLine, allOf(contains('••••'), isNot(contains('610'))));
    });

    test('week edge cases are worded plainly', () {
      expect(HomeHeroText.of(heroOv(plan: false, weekPrev: 0), hidden: false).line, 'Nothing was spent this time last week');
      expect(HomeHeroText.of(heroOv(plan: false, weekPrev: 154000), hidden: false).line, 'Same as this time last week');
    });
  });

  group('HomeHero', () {
    for (final (b, scale) in variants) {
      for (final MapEntry(key: name, value: o) in {
        'on track': heroOv(),
        'over today': heroOv(today: -24000, left: 1068000, monthSpent: 1532000, week: 239000),
        'over the month': heroOv(left: -230000, today: null, perDay: null, over: 230000, monthSpent: 2830000),
        'no plan': heroOv(plan: false),
        'own daily amount': heroOv(ownLimit: 100000),
      }.entries) {
        testWidgets('$name fits without overflow (${b.name}, ${scale}x)', (tester) async {
          usePhone(tester);
          await tester.pumpWidget(harness(screen: Scaffold(body: heroUnderTest(o)), brightness: b, textScale: scale));
          await tester.pump(const Duration(seconds: 2));
          expect(tester.takeException(), isNull);
          final hasPlan = o.plan != null;
          expect(find.text('Plan your month'), hasPlan ? findsNothing : findsOneWidget);
          expect(find.byKey(const ValueKey('pace-tick')), hasPlan ? findsOneWidget : findsNothing);
          expect(find.byIcon(Icons.visibility_off_rounded), findsNothing);
        });
      }
    }

    testWidgets('on track draws the figure, "of", the month line and the week footer', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(harness(screen: Scaffold(body: heroUnderTest(heroOv())), brightness: Brightness.light));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Left to spend today'), findsOneWidget);
      expect(find.text('₹610'), findsOneWidget);
      expect(find.text('of ₹1,000'), findsOneWidget);
      expect(find.textContaining('₹11,530', findRichText: true), findsOneWidget);
      expect(find.text('14 days to go'), findsOneWidget);
      expect(find.textContaining('₹1,540', findRichText: true), findsOneWidget);
      expect(find.text('₹260 less than last week'), findsOneWidget);
    });

    testWidgets('the tick sits at today and the fill is left of it when on track', (tester) async {
      usePhone(tester, logical: const Size(390, 800));
      await tester.pumpWidget(harness(screen: Scaffold(body: heroUnderTest(heroOv())), brightness: Brightness.light));
      await tester.pump(const Duration(seconds: 2));
      final tick = tester.getCenter(find.byKey(const ValueKey('pace-tick'))).dx;
      final track = tester.getRect(find.byType(MonthTrack));
      expect((tick - track.left) / track.width, closeTo(18 / 31, 0.01));
    });

    testWidgets('over today says "over" beside the figure and never turns red', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(screen: Scaffold(body: heroUnderTest(heroOv(today: -24000, left: 1068000, monthSpent: 1532000))), brightness: Brightness.light),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.text("Past today's amount"), findsOneWidget);
      expect(find.text('₹240'), findsOneWidget);
      expect(find.text('over'), findsOneWidget);
      expect(find.textContaining('of ₹'), findsNothing);
      final red = AppColors.light.expense;
      for (final t in tester.widgetList<Text>(find.byType(Text))) {
        expect(t.style?.color, isNot(red));
      }
    });

    testWidgets('over the month reads as an invitation to wait, in the same shape', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(screen: Scaffold(body: heroUnderTest(heroOv(left: -230000, today: null, perDay: null, over: 230000, monthSpent: 2830000))), brightness: Brightness.dark),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('More than planned this month'), findsOneWidget);
      expect(find.text('₹2,300'), findsOneWidget);
      expect(find.text('Next month starts in 14 days.'), findsOneWidget);
    });

    testWidgets('no plan brings back the week bars and the Plan your month row with its reason', (tester) async {
      usePhone(tester);
      var planned = 0;
      await tester.pumpWidget(harness(screen: Scaffold(body: heroUnderTest(heroOv(plan: false), onPlan: () => planned++)), brightness: Brightness.light));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Spent this week'), findsOneWidget);
      expect(find.text('₹1,540'), findsOneWidget);
      expect(find.text('₹260 less than this time last week'), findsOneWidget);
      expect(find.byKey(const ValueKey('week-bar-2026-12-18')), findsOneWidget);
      expect(find.byKey(const ValueKey('week-bar-2026-12-20')), findsOneWidget);
      expect(find.text('See what you can spend each day'), findsOneWidget);
      await tester.tap(find.text('Plan your month'));
      expect(planned, 1);
    });

    testWidgets('no plan with a daily amount keeps the Today line, in the TalkBack sentence and masked when hidden', (tester) async {
      usePhone(tester);
      final handle = tester.ensureSemantics();
      final o = Overview.fromJson({
        ..._overview(),
        'limits': {'daily': {'limit': 100000, 'spent': 39000, 'left': 61000}},
      });
      await tester.pumpWidget(harness(screen: Scaffold(body: heroUnderTest(o)), brightness: Brightness.light));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Today: ₹610 left of ₹1,000'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'Today: ₹610 left of ₹1,000')), findsOneWidget);
      await tester.pumpWidget(harness(screen: Scaffold(body: heroUnderTest(o, hidden: true)), brightness: Brightness.light));
      await tester.pump(const Duration(seconds: 2));
      expect(find.textContaining('610'), findsNothing);
      expect(find.textContaining('Today:'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the card taps through to the breakdown, the eye only toggles', (tester) async {
      usePhone(tester);
      var opened = 0;
      var toggled = 0;
      await tester.pumpWidget(
        harness(screen: Scaffold(body: heroUnderTest(heroOv(), onTap: () => opened++, onToggle: () => toggled++)), brightness: Brightness.light),
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(find.text('Left to spend today'));
      expect(opened, 1);
      await tester.tap(find.byTooltip('Hide amounts'));
      expect(toggled, 1);
      expect(opened, 1);
      expect(find.byIcon(Icons.chevron_right), findsNothing);
    });

    testWidgets('a tap on the right of the figure row opens the card, not the eye', (tester) async {
      usePhone(tester);
      var opened = 0;
      var toggled = 0;
      await tester.pumpWidget(
        harness(screen: Scaffold(body: heroUnderTest(heroOv(), onTap: () => opened++, onToggle: () => toggled++)), brightness: Brightness.light),
      );
      await tester.pump(const Duration(seconds: 2));
      final card = tester.getRect(find.byType(HomeHero));
      final eye = tester.getRect(find.byTooltip('Hide amounts'));
      // The right edge of the figure row, just under the eye's 48 box.
      await tester.tapAt(Offset(card.right - 28, eye.bottom + 2));
      expect(opened, 1);
      expect(toggled, 0);
    });

    testWidgets('the label sits close over its figure, and the eye target stays clear of the figure text', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(harness(screen: Scaffold(body: heroUnderTest(heroOv())), brightness: Brightness.light));
      await tester.pump(const Duration(seconds: 2));
      final label = tester.getRect(find.text('Left to spend today'));
      final figure = tester.getRect(find.text('₹610'));
      // The audit measured about 31 dp here (the eye's 48 box sat in the label row); now the label's own height plus 12.
      expect(figure.top - label.bottom, lessThanOrEqualTo(12.5));
      final eye = tester.getRect(find.byTooltip('Hide amounts'));
      expect(eye.height, greaterThanOrEqualTo(48));
      expect(eye.top, closeTo(label.top - 0, 1.5));
      // The figure's text starts at the left; the eye is at the far right, so the 48 box never covers any of it.
      expect(eye.left, greaterThan(figure.right));
    });

    testWidgets('Hide balance blanks every figure, keeps the track, and crosses the eye', (tester) async {
      usePhone(tester);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(harness(screen: Scaffold(body: heroUnderTest(heroOv(), hidden: true)), brightness: Brightness.light));
      await tester.pump(const Duration(seconds: 2));
      for (final n in ['610', '1,000', '11,530', '1,540', '260']) {
        expect(find.textContaining(n, findRichText: true), findsNothing, reason: n);
      }
      expect(find.textContaining('••••', findRichText: true), findsWidgets);
      expect(find.byKey(const ValueKey('pace-tick')), findsOneWidget);
      expect(find.byTooltip('Show amounts'), findsOneWidget);
      expect(find.text('Less than last week'), findsOneWidget);
      // TalkBack: one sentence, masked, with only the pace direction.
      final node = tester.getSemantics(find.bySemanticsLabel(RegExp(r'^Left to spend today, hidden')));
      expect(node.label, isNot(matches(RegExp(r'\d{3}'))));
      expect(node.label, contains('under pace'));
      handle.dispose();
    });

    testWidgets('TalkBack reads one sentence for the hero, pace included, and the eye apart', (tester) async {
      usePhone(tester);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(harness(screen: Scaffold(body: heroUnderTest(heroOv(), onTap: () {})), brightness: Brightness.light));
      await tester.pump(const Duration(seconds: 2));
      expect(
        find.bySemanticsLabel(RegExp(r'^Left to spend today, 610 rupees of 1,000 rupees\. 11,530 rupees left this month, 14 days to go, 627 rupees under pace\. This week 1,540 rupees, ₹260 less than last week\.$')),
        findsOneWidget,
      );
      expect(find.byTooltip('Hide amounts'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('over pace is spoken as over', (tester) async {
      usePhone(tester);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(harness(screen: Scaffold(body: heroUnderTest(heroOv(monthSpent: 1700000, left: 900000))), brightness: Brightness.light));
      await tester.pump(const Duration(seconds: 2));
      expect(find.bySemanticsLabel(RegExp(r'over pace')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the skeleton has the hero shape and is one Loading node', (tester) async {
      usePhone(tester);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(harness(screen: const Scaffold(body: Center(child: HomeHeroSkeleton())), brightness: Brightness.dark, textScale: 2));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
      handle.dispose();
    });
  });

  // The hero's new pairs: text on the inset "Plan your month" row (ink at 7% light, 5% dark over the hero surface).
  for (final (name, c) in [('light', AppColors.light), ('dark', AppColors.dark)]) {
    test('$name: the Plan your month row keeps 4.5:1 for its title and reason', () {
      final over = name == 'dark' ? c.heroInk.withValues(alpha: 0.05) : Colors.white.withValues(alpha: 0.5);
      for (final s in [c.heroHomeStart, c.heroHomeEnd]) {
        final inset = Color.alphaBlend(over, s);
        expect(contrast(c.heroHomeLink, inset), greaterThanOrEqualTo(4.5), reason: 'link on inset');
        expect(contrast(c.heroInk2, inset), greaterThanOrEqualTo(4.5), reason: 'ink2 on inset');
      }
    });
  }
}
