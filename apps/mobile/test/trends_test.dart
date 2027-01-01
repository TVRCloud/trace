// Trends (wave 3a): the API client, the chart's geometry, the words, and the screen in every state.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/trends_api.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/trends/trends_chart.dart';
import 'package:trace_money/features/trends/trends_geometry.dart';
import 'package:trace_money/features/trends/trends_provider.dart';
import 'package:trace_money/features/trends/trends_screen.dart';
import 'package:trace_money/features/trends/trends_text.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';
import 'money_plan_test.dart' show expectNoFigures;

/// `GET /api/insights/trends` for [months] periods ending 2026-11 (the current one, partial), income 95,000 a month.
Map<String, dynamic> trendsJson({int months = 6, bool split = true, int startDay = 1, String? selected}) {
  Map<String, dynamic> period(int i, bool current) {
    // The current period is 2026-11; earlier ones count back across the year end (12 months reach Dec 2025).
    String ym(int back) {
      final n = 2026 * 12 + 10 - back;
      return '${n ~/ 12}-${(n % 12 + 1).toString().padLeft(2, '0')}';
    }

    final back = months - 1 - i;
    final key = ym(back);
    final prev = ym(back + 1);
    final f = current ? 0.6 : 1.0;
    final needs = ((3600000 + i * 150000) * f).round();
    final wants = ((1800000 + (i.isEven ? 400000 : 0)) * f).round();
    return {
      'key': key,
      'start': startDay == 1 ? '$key-01' : '$prev-$startDay',
      'end': startDay == 1 ? '$key-28' : '$key-${startDay - 1}',
      'current': current,
      if (current) 'daysLeft': 11,
      'income': 9500000,
      'refunds': 0,
      'spent': split
          ? {'needs': needs, 'wants': wants, 'unsorted': current ? 90000 : 180000}
          : needs + wants + 180000,
      'saved': current ? 500000 : 1900000,
      'savingsRate': current ? null : 20,
    };
  }

  return {
    'monthStartsOn': startDay,
    'basis': split ? 'split' : 'plain',
    'periods': [for (var i = 0; i < months; i++) period(i, i == months - 1)],
    'selected': selected ?? '2026-11',
    'categories': [
      {
        'categoryId': 'cat-rent',
        'bucket': 'need',
        'spent': 1500000,
        'average': 1500000,
        'change': 0,
        'history': [1500000, 1500000, 1500000, 1500000, 1500000, 1500000],
      },
      {
        'categoryId': 'cat-food',
        'bucket': 'want',
        'spent': 820000,
        'average': 640000,
        'change': 180000,
        'history': [600000, 710000, 580000, 690000, 620000, 820000],
      },
      {
        'categoryId': 'cat-groceries',
        'bucket': 'need',
        'spent': -20000,
        'average': 80000,
        'change': -100000,
        'history': [90000, 80000, 70000, 85000, 75000, -20000],
      },
    ],
    'payees': [
      {'name': 'Swiggy', 'count': 14, 'amount': 410000},
      {'name': 'Amazon', 'count': 3, 'amount': 220000},
    ],
    'firstDate': '2026-05-02',
    'calendarNote': null,
  };
}

/// Every node under [n], itself included.
List<SemanticsNode> _nodes(SemanticsNode n) {
  final out = <SemanticsNode>[n];
  n.visitChildren((c) {
    out.addAll(_nodes(c));
    return true;
  });
  return out;
}

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

Widget _screen({
  Map<String, dynamic> Function(TrendsQuery q)? json,
  Object? error,
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool hidden = false,
  List<TrendsQuery>? asked,
}) => harness(
  screen: const TrendsScreen(),
  brightness: brightness,
  textScale: scale,
  disableAnimations: true,
  native: FakeNative(),
  extra: [
    trendsProvider.overrideWith((ref, q) async {
      asked?.add(q);
      if (error != null) throw error;
      return Trends.fromJson((json ?? (q) => trendsJson(months: q.months, selected: q.period))(q));
    }),
    if (hidden) balanceHiddenProvider.overrideWith(_Hidden.new),
  ],
);

class _Adapter implements HttpClientAdapter {
  final seen = <Uri>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    seen.add(options.uri);
    return ResponseBody.fromString(jsonEncode(trendsJson()), 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('API', () {
    test('reads the periods, categories and payees of the example shape', () {
      final t = Trends.fromJson(trendsJson());
      expect(t.monthStartsOn, 1);
      expect(t.split, isTrue);
      expect(t.periods, hasLength(6));
      expect(t.periods.last.current, isTrue);
      expect(t.periods.last.daysLeft, 11);
      expect(t.periods.last.savingsRate, isNull);
      expect(t.periods.first.savingsRate, 20);
      expect(t.periods.first.income, 9500000);
      expect(t.periods.first.spent, t.periods.first.needs + t.periods.first.wants + t.periods.first.unsorted);
      expect(t.selectedPeriod!.key, '2026-11');
      expect(t.fullPeriods, 5);
      expect(t.categories.first.history, hasLength(6));
      expect(t.categories[1].change, 180000);
      expect(t.payees.first.name, 'Swiggy');
      expect(t.firstDate, '2026-05-02');
      expect(t.hasHistory, isTrue);
    });

    test('a plain basis with one spent figure counts it as not sorted; nothing at all reads as empty', () {
      final plain = Trends.fromJson(trendsJson(split: false));
      expect(plain.split, isFalse);
      expect(plain.periods.first.needs, 0);
      expect(plain.periods.first.unsorted, plain.periods.first.spent);
      final none = Trends.fromJson({});
      expect(none.periods, isEmpty);
      expect(none.selectedPeriod, isNull);
      expect(none.hasHistory, isFalse);
      expect(Trends.fromJson({'periods': [{'key': '2026-11'}]}).hasHistory, isFalse);
      expect(Trends.fromJson(null).monthStartsOn, 1);
    });

    test('asks for months and the picked period', () async {
      final a = _Adapter();
      final api = TrendsApi(ReviewApi(auth: FixedAuth('https://x', 'c'), dio: Dio()..httpClientAdapter = a));
      await api.get();
      await api.get(months: 12, period: '2026-10');
      expect(a.seen[0].path, '/api/insights/trends');
      expect(a.seen[0].queryParameters, {'months': '6'});
      expect(a.seen[1].queryParameters, {'months': '12', 'period': '2026-10'});
    });
  });

  group('chart geometry (pure)', () {
    final periods = Trends.fromJson(trendsJson()).periods;
    const size = Size(300, 160);

    test('equal columns, bars stand on the baseline and stack needs, not sorted, wants, saved', () {
      final l = layoutTrendBars(size: size, periods: periods, topPad: 0);
      expect(l.bars, hasLength(6));
      expect(l.bars.first.slot, const Rect.fromLTRB(0, 0, 50, 160));
      expect(l.bars.last.slot.right, 300);
      for (final b in l.bars) {
        expect(b.needs.bottom, l.baseline);
        expect(b.unsorted.bottom, b.needs.top);
        expect(b.wants.bottom, b.unsorted.top);
        expect(b.saved.bottom, b.wants.top);
        expect(b.bar.top, b.saved.top);
        expect(b.bar.width, lessThanOrEqualTo(48));
        expect(b.bar.center.dx, closeTo(b.slot.center.dx, 0.001));
      }
    });

    test('heights are proportional to one scale, and income sets the scale when it is the biggest', () {
      final l = layoutTrendBars(size: size, periods: periods, topPad: 0);
      // Income 95,000 is bigger than any stack, so its tick sits at the top and a bar is its share of 160.
      expect(l.bars.first.incomeY, closeTo(0, 0.001));
      final p = periods.first;
      expect(l.bars.first.needs.height, closeTo(160 * p.needs / p.income, 0.001));
      expect(l.bars.first.saved.height, closeTo(160 * p.saved / p.income, 0.001));
      expect(trendMax(periods), 9500000);
    });

    test('progress grows from the baseline; at 0 nothing has height', () {
      final l = layoutTrendBars(size: size, periods: periods, progress: 0);
      for (final b in l.bars) {
        expect(b.bar.height, 0);
        expect(b.incomeY, l.baseline);
      }
    });

    test('a negative or empty part has no height (refunds bigger than spend)', () {
      final l = layoutTrendBars(
        size: size,
        periods: const [TrendsPeriod(key: '2026-11', needs: -500, wants: 1000, income: 2000)],
      );
      expect(l.bars.single.needs.height, 0);
      expect(l.bars.single.wants.height, greaterThan(0));
      expect(layoutTrendBars(size: size, periods: const [TrendsPeriod(key: '2026-11')]).bars.single.bar.height, 0);
    });

    test('plain basis draws the whole spend as one part', () {
      final plain = Trends.fromJson(trendsJson(split: false)).periods;
      final l = layoutTrendBars(size: size, periods: plain, split: false);
      expect(l.bars.first.needs.height, 0);
      expect(l.bars.first.wants.height, 0);
      expect(l.bars.first.unsorted.height, greaterThan(0));
    });

    test('hit picks the column and clamps to the ends; twelve bars never get thinner than 3', () {
      final l = layoutTrendBars(size: size, periods: periods);
      expect(l.hit(0), 0);
      expect(l.hit(49.9), 0);
      expect(l.hit(50), 1);
      expect(l.hit(299), 5);
      expect(l.hit(-20), 0);
      expect(l.hit(900), 5);
      expect(layoutTrendBars(size: size, periods: const []).hit(10), isNull);
      final narrow = layoutTrendBars(size: const Size(40, 100), periods: [...periods, ...periods]);
      expect(narrow.bars.first.bar.width, greaterThanOrEqualTo(3));
    });
  });

  group('words', () {
    final t = Trends.fromJson(trendsJson());

    test('range, summary and the partial note', () {
      final cur = t.periods.last;
      expect(shortMonth(cur), 'Nov');
      expect(longMonth(cur), 'November');
      expect(periodRange(cur), '1 Nov – 28 Nov');
      expect(partialNote(cur), 'so far, 11 days left');
      expect(partialNote(t.periods.first), isNull);
      expect(summaryLine(t.periods.first, hidden: false), contains('Received ₹95,000 · Spent '));
      expect(summaryLine(t.periods.first, hidden: false), endsWith('Saved ₹19,000 (20%)'));
      expect(summaryLine(cur, hidden: false), endsWith('Saved ₹5,000'));
      expect(summaryLine(cur, hidden: true), isNot(contains(RegExp(r'₹\s?\d'))));
      const out = TrendsPeriod(key: '2026-11', income: 0, needs: 300000, saved: -300000);
      expect(summaryLine(out, hidden: false), 'Spent ₹3,000 · Took out ₹3,000 from savings');
      expect(summaryLine(out, hidden: true), isNot(contains(RegExp(r'₹\s?\d'))));
      expect(barSpoken(out, split: false, hidden: false), isNot(contains('Received')));
      expect(barSpoken(out, split: false, hidden: false), contains('Took out 3,000 rupees from savings'));
      expect(barSpoken(out, split: false, hidden: true), contains('Took out hidden from savings'));
      expect(monthStartNote(25), 'Months start on the 25th');
      expect(monthStartNote(1), 'Months start on the 1st');
      expect(monthStartNote(22), 'Months start on the 22nd');
      expect(monthStartNote(13), 'Months start on the 13th');
    });

    test('change in words, never red or alarmed', () {
      expect(changeWords(180000, hidden: false), '₹1,800 more than usual');
      expect(changeWords(-60000, hidden: false), '₹600 less than usual');
      expect(changeWords(0, hidden: false), 'About the usual');
      expect(changeWords(null, hidden: false), isNull);
      expect(changeWords(180000, hidden: true), 'More than usual');
      expect(categoryFigure(-20000, hidden: false), '−₹200 (refunds)');
      expect(usualLabel(3), 'usual (3 months)');
      expect(usualLabel(1), 'usual (1 month)');
    });

    test('the spoken bar and chart', () {
      final said = barSpoken(t.periods.last, split: true, hidden: false);
      expect(said, startsWith('November, so far, 11 days left. Received 95,000 rupees. Spent '));
      expect(said, contains('needs '));
      expect(barSpoken(t.periods.last, split: true, hidden: true), isNot(contains('rupee')));
      expect(chartSpoken(t.periods, hidden: false), contains('Spent'));
      expect(chartSpoken(t.periods, hidden: true), isNot(contains('rupee')));
    });
  });

  group('months before the first payment', () {
    Trends since(String? first, {int months = 6}) => Trends.fromJson({...trendsJson(months: months), 'firstDate': first});

    test('are left out of the chart sentence and the usual', () {
      // The periods are 2026-06 to 2026-11.
      final t = since('2026-10-05');
      expect(t.recordedPeriods.map((p) => p.key), ['2026-10', '2026-11']);
      expect(t.fullPeriods, 1);
      expect(chartSpoken(t.recordedPeriods, hidden: false), contains('in October to'));
      expect(chartSpoken(t.recordedPeriods, hidden: false), isNot(contains('June')));
    });

    test('one month of data makes no comparison', () {
      final t = since('2026-11-02');
      expect(t.recordedPeriods, hasLength(1));
      expect(t.fullPeriods, 0);
      expect(chartSpoken(t.recordedPeriods, hidden: false), startsWith('Spending, November: '));
    });

    test('with no first date every month counts', () {
      expect(since(null).recordedPeriods, hasLength(6));
    });

    testWidgets('the card says next month will compare when only this one has data', (tester) async {
      usePhone(tester, logical: const Size(390, 2400));
      await tester.pumpWidget(_screen(json: (q) => {...trendsJson(months: q.months), 'firstDate': '2026-11-02'}));
      await tester.pumpAndSettle();
      expect(find.text("Next month you'll see how it compares."), findsOneWidget);
    });
  });

  group('screen', () {
    testWidgets('chart, summary, table and payees, with the current month selected', (tester) async {
      usePhone(tester, logical: const Size(390, 2400));
      await tester.pumpWidget(_screen());
      await tester.pumpAndSettle();
      expect(find.text('Trends'), findsWidgets);
      expect(find.text('6 months'), findsOneWidget);
      expect(find.text('12 months'), findsOneWidget);
      expect(find.textContaining('(so far, 11 days left)'), findsOneWidget);
      expect(find.textContaining('Received ₹95,000'), findsOneWidget);
      expect(find.text('By category'), findsOneWidget);
      expect(find.text('usual (5 months)'), findsNothing, reason: 'the header is gone: each row says usual');
      expect(find.textContaining('usual ₹'), findsWidgets);
      expect(find.text('Rent'), findsOneWidget);
      expect(find.text('₹1,800 more than usual'), findsOneWidget);
      expect(find.text('About the usual'), findsOneWidget);
      expect(find.text('−₹200 (refunds)'), findsOneWidget);
      expect(find.text('Top places you paid'), findsOneWidget);
      expect(find.text('Swiggy'), findsOneWidget);
      expect(find.text('14 payments'), findsOneWidget);
      expect(find.text('Months start on the 1st'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a custom month start day is said above the chart', (tester) async {
      usePhone(tester, logical: const Size(390, 2400));
      await tester.pumpWidget(_screen(json: (q) => trendsJson(months: q.months, startDay: 25)));
      await tester.pumpAndSettle();
      expect(find.text('Months start on the 25th'), findsOneWidget);
    });

    testWidgets('tapping a bar selects that month and asks for it; the chart stays', (tester) async {
      usePhone(tester, logical: const Size(390, 2400));
      final asked = <TrendsQuery>[];
      await tester.pumpWidget(_screen(asked: asked));
      await tester.pumpAndSettle();
      expect(asked.single, (months: 6, period: null));
      final chart = find.byType(CustomPaint).evaluate().map((e) => e.renderObject! as RenderBox).where((b) => b.size.height == 168).first;
      final origin = chart.localToGlobal(Offset.zero);
      // The first column.
      await tester.tapAt(origin + const Offset(10, 80));
      await tester.pumpAndSettle();
      expect(asked.last, (months: 6, period: '2026-06'));
      expect(find.textContaining('1 Jun – 28 Jun'), findsOneWidget);
      expect(find.textContaining('so far'), findsNothing);
      expect(find.text('Swiggy'), findsOneWidget);
    });

    testWidgets('each bar is a TalkBack node with its spoken summary, and selecting it works', (tester) async {
      usePhone(tester, logical: const Size(390, 2400));
      final semantics = tester.ensureSemantics();
      final asked = <TrendsQuery>[];
      await tester.pumpWidget(_screen(asked: asked));
      await tester.pumpAndSettle();
      final chart = tester.getSemantics(find.byType(TrendsChart));
      expect(chart.label, startsWith('Spent fell from 59,800 rupees in June to 37,800 rupees in November'));
      final bars = _nodes(chart).where((n) => n.label.contains('. Received ')).toList();
      expect(bars, hasLength(6));
      expect(bars.last.label, startsWith('November, so far, 11 days left. Received 95,000 rupees'));
      expect(bars.first.label, startsWith('June. Received 95,000 rupees'));
      expect(bars.last.flagsCollection.isSelected.name, 'isTrue');
      expect(bars.first.flagsCollection.isSelected.name, 'isFalse');
      bars[2].owner!.performAction(bars[2].id, SemanticsAction.tap);
      await tester.pumpAndSettle();
      expect(asked.last.period, '2026-08');
      semantics.dispose();
    });

    testWidgets('6 and 12 months: the toggle asks again', (tester) async {
      usePhone(tester, logical: const Size(390, 2400));
      final asked = <TrendsQuery>[];
      await tester.pumpWidget(_screen(asked: asked));
      await tester.pumpAndSettle();
      await tester.tap(find.text('12 months'));
      await tester.pumpAndSettle();
      expect(asked.last, (months: 12, period: null));
      expect(find.bySemanticsLabel(RegExp(r'^December\.')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a category opens its months', (tester) async {
      usePhone(tester, logical: const Size(390, 2400));
      await tester.pumpWidget(_screen());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Food'));
      await tester.pumpAndSettle();
      expect(find.text('₹6,000'), findsOneWidget);
      expect(find.text('₹8,200'), findsWidgets);
    });

    testWidgets('loading shows a skeleton region', (tester) async {
      usePhone(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        harness(
          screen: const TrendsScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [trendsProvider.overrideWith((ref, q) => Future<Trends>.delayed(const Duration(seconds: 30), Trends.new))],
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.bySemanticsLabel('Loading trends'), findsOneWidget);
      semantics.dispose();
      await tester.pump(const Duration(seconds: 31));
    });

    testWidgets('error offers Retry, and Retry asks again', (tester) async {
      usePhone(tester);
      var calls = 0;
      await tester.pumpWidget(
        harness(
          screen: const TrendsScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            trendsProvider.overrideWith((ref, q) async {
              calls++;
              if (calls == 1) throw const ApiException(code: 'INTERNAL_ERROR', message: 'boom', status: 500);
              return Trends.fromJson(trendsJson());
            }),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text("Couldn't load your trends"), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('By category'), findsOneWidget);
    });

    testWidgets('an older server says to update it', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(_screen(error: const ApiException(code: 'HTTP_404', message: 'nf', status: 404)));
      await tester.pumpAndSettle();
      expect(find.text('Update the server'), findsOneWidget);
    });

    testWidgets('too little history: the empty state with New entry', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(_screen(json: (_) => {'periods': [], 'categories': [], 'payees': []}));
      await tester.pumpAndSettle();
      expect(find.text('Trends fill in after your first month.'), findsOneWidget);
      expect(find.text('New entry'), findsOneWidget);
      expect(find.text('By category'), findsNothing);
    });

    testWidgets('one period only: one bar, a note, and no usual column', (tester) async {
      usePhone(tester, logical: const Size(390, 2000));
      final json = jsonDecode(jsonEncode(trendsJson(months: 1))) as Map<String, dynamic>;
      for (final c in json['categories'] as List) {
        (c as Map)
          ..['average'] = null
          ..['change'] = null;
      }
      await tester.pumpWidget(_screen(json: (_) => json));
      await tester.pumpAndSettle();
      expect(find.text("Next month you'll see how it compares."), findsOneWidget);
      expect(find.textContaining('usual'), findsNothing);
      expect(find.textContaining('more than usual'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('plain basis: Spent and Saved in the legend, no Needs or Wants', (tester) async {
      usePhone(tester, logical: const Size(390, 2400));
      await tester.pumpWidget(_screen(json: (q) => trendsJson(months: q.months, split: false)));
      await tester.pumpAndSettle();
      expect(find.text('Spent'), findsOneWidget);
      expect(find.text('Needs'), findsNothing);
      expect(find.text('Not sorted'), findsNothing);
    });

    for (final (brightness, scale) in variants) {
      testWidgets('no overflow in ${brightness.name} at ${scale}x, twelve months', (tester) async {
        usePhone(tester, logical: const Size(360, 3200));
        await tester.pumpWidget(
          _screen(brightness: brightness, scale: scale, json: (q) => trendsJson(months: 12, selected: q.period)),
        );
        await tester.pumpAndSettle();
        expect(find.text('By category'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('Hide balance', () {
    testWidgets('no figure in text or TalkBack, in the table, the payees and a category sheet', (tester) async {
      usePhone(tester, logical: const Size(390, 2400));
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_screen(hidden: true));
      await tester.pumpAndSettle();
      expect(find.text('Rent'), findsOneWidget);
      expect(find.text('Swiggy'), findsOneWidget);
      expect(find.text('More than usual'), findsOneWidget);
      expectNoFigures(tester);
      final bars = _nodes(tester.getSemantics(find.byType(TrendsChart))).where((n) => n.label.contains('. Received '));
      expect(tester.getSemantics(find.byType(TrendsChart)).label, isNot(contains('rupee')));
      expect(bars, hasLength(6));
      for (final bar in bars) {
        expect(bar.label, contains('Received hidden'));
        expect(bar.label, isNot(contains('rupee')));
      }
      await tester.tap(find.text('Food'));
      await tester.pumpAndSettle();
      expectNoFigures(tester);
      semantics.dispose();
    });
  });
}
