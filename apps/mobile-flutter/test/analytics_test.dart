import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/money.dart';
import 'package:trace_money/core/analytics.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/budgets_api.dart' show isOldServer;
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/stats_api.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/analytics/analytics_screen.dart';
import 'package:trace_money/features/analytics/category_bars.dart';
import 'package:trace_money/features/analytics/spend_chart.dart';
import 'package:trace_money/shared/haptics.dart';
import 'package:trace_money/shared/widgets.dart' show SegmentedPills, Skeleton;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

final now = DateTime(2026, 10, 18);
final oct = MonthRef(2026, 10);

class _Auth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async =>
      (baseUrl: 'https://x.test', authorization: 'Bearer k');
}

class _Recorder implements HttpClientAdapter {
  _Recorder(this.respond);
  final (int, Object?) Function(RequestOptions) respond;
  final calls = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    final (status, body) = respond(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, Object?> envelope(Object? data) => {'success': true, 'data': data, 'requestId': 'r'};

Map<String, Object?> statsJson({
  int income = 100000,
  int expense = 60000,
  List<Map<String, Object?>>? cats,
  List<int>? days,
  List<Map<String, Object?>>? history,
}) => {
  'month': 10,
  'year': 2026,
  'income': income,
  'expense': expense,
  'net': income - expense,
  'byCategory':
      cats ??
      [
        {'category': 'food', 'total': 30000},
        {'category': 'rent', 'total': 20000},
      ],
  'dailyAverage': 0,
  'daily': [
    for (var i = 0; i < (days?.length ?? 31); i++) {'day': i + 1, 'income': 0, 'expense': days?[i] ?? 0},
  ],
  'history': ?history,
};

Map<String, Object?> hist(
  int year,
  int month, {
  int income = 0,
  int expense = 0,
  List<Map<String, Object?>> cats = const [],
}) => {
  'year': year,
  'month': month,
  'stats': {'income': income, 'expense': expense, 'net': income - expense, 'byCategory': cats, 'dailyAverage': 0},
};

StatsResult parse(Map<String, Object?> json, {MonthRef? anchor, bool history = false}) =>
    parseStats(json, anchor: anchor ?? oct, wantHistory: history);

/// A stats API that answers from functions, without a network.
class FakeStats extends StatsApi {
  FakeStats(this.answer) : super(ReviewApi(auth: _Auth()));
  final Future<StatsResult> Function(MonthRef anchor, List<MonthRef> months) answer;
  final asked = <(MonthRef, List<MonthRef>)>[];

  @override
  Future<StatsResult> fetch({required MonthRef anchor, List<MonthRef> months = const []}) {
    asked.add((anchor, months));
    return answer(anchor, months);
  }
}

LedgerTransaction tx(String name, int amount, {String type = 'expense'}) =>
    LedgerTransaction(id: '$name$amount$type', account: 'a', type: type, amount: amount, description: name, date: now);

/// October so far: day n spends n * 1000 paise up to the 18th.
StatsResult october() {
  final days = [for (var d = 1; d <= 31; d++) d <= 18 ? d * 1000 : 0];
  final spent = days.fold<int>(0, (a, b) => a + b);
  return parse(statsJson(income: 900000, expense: spent, days: days));
}

StatsResult september() {
  // 30 days at 2000 each = 60000.
  return parse(statsJson(expense: 60000, income: 900000, days: List.filled(30, 2000)), anchor: MonthRef(2026, 9));
}

Future<TransactionPage> fetchRows(List<LedgerTransaction> rows) async =>
    TransactionPage(data: rows, total: rows.length, skip: 0, limit: 100);

Widget screenWith(
  FakeStats stats, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  List<LedgerTransaction>? rows,
  bool hidden = false,
  Object? merchantsError,
}) {
  return harness(
    screen: const AnalyticsScreen(),
    brightness: brightness,
    textScale: scale,
    native: FakeNative(),
    fetcher: ({required skip, required limit, type, accountId, search, category, dateFrom, dateTo}) async {
      if (merchantsError != null) throw merchantsError;
      return fetchRows(rows ?? [tx('Swiggy', 42000), tx('Swiggy', 18000), tx('Amazon', 99000)]);
    },
    extra: [
      statsApiProvider.overrideWithValue(stats),
      analyticsNowProvider.overrideWithValue(now),
      if (hidden) balanceHiddenProvider.overrideWith(() => _Hidden()),
    ],
  );
}

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

FakeStats happy() => FakeStats((anchor, months) async {
  if (anchor == oct) return october();
  if (anchor == MonthRef(2026, 9)) {
    return months.isEmpty
        ? september()
        : parse(
            statsJson(
              expense: 60000,
              income: 900000,
              days: List.filled(30, 2000),
              history: [hist(2026, 8, expense: 50000), hist(2026, 9, expense: 60000, income: 900000)],
            ),
            anchor: anchor,
            history: true,
          );
  }
  return parse(
    statsJson(
      expense: 0,
      days: const [],
      history: [
        for (final m in months)
          hist(
            m.year,
            m.month,
            expense: 10000 * m.month,
            income: 200000,
            cats: [
              {'category': 'food', 'total': 5000 * m.month},
            ],
          ),
      ],
    ),
    anchor: anchor,
    history: true,
  );
});

void main() {
  setUp(() => Haptics.onPlay = (_) {});
  tearDown(() => Haptics.onPlay = null);

  group('MonthRef and the plan for each range', () {
    test('shift rolls over the year both ways', () {
      expect(MonthRef(2026, 1).shift(-1), MonthRef(2025, 12));
      expect(MonthRef(2026, 12).shift(1), MonthRef(2027, 1));
      expect(MonthRef(2026, 10).shift(-24), MonthRef(2024, 10));
      expect(MonthRef(2026, 10).wire, '2026-10');
      expect(MonthRef(2024, 2).daysIn, 29);
    });

    test('this month and last month compare with the month before', () {
      final a = planFor(AnalyticsRange.thisMonth, now);
      expect(a.current, [oct]);
      expect(a.previous, [MonthRef(2026, 9)]);
      final b = planFor(AnalyticsRange.lastMonth, now);
      expect(b.current, [MonthRef(2026, 9)]);
      expect(b.previous, [MonthRef(2026, 8)]);
    });

    test('3 months and year are whole months that have ended', () {
      final three = planFor(AnalyticsRange.threeMonths, now);
      expect(three.current, [MonthRef(2026, 7), MonthRef(2026, 8), MonthRef(2026, 9)]);
      expect(three.previous, [MonthRef(2026, 4), MonthRef(2026, 5), MonthRef(2026, 6)]);
      final year = planFor(AnalyticsRange.year, now);
      expect(year.current.length, 12);
      expect(year.current.first, MonthRef(2025, 10));
      expect(year.current.last, MonthRef(2026, 9));
      expect(year.previous.first, MonthRef(2024, 10));
      expect(year.previous.last, MonthRef(2025, 9));
      expect(year.current.length + year.previous.length, 24, reason: 'the server reads at most 24 months');
    });

    test('in January the plan crosses into last year', () {
      final p = planFor(AnalyticsRange.threeMonths, DateTime(2027, 1, 5));
      expect(p.current, [MonthRef(2026, 10), MonthRef(2026, 11), MonthRef(2026, 12)]);
    });

    test('pill labels name the months', () {
      expect(rangeLabel(AnalyticsRange.thisMonth, now), 'Oct');
      expect(rangeLabel(AnalyticsRange.lastMonth, now), 'Sep');
      expect(rangeLabel(AnalyticsRange.threeMonths, now), '3 months');
      expect(rangeLabel(AnalyticsRange.year, now), 'Year');
    });
  });

  group('stats API', () {
    test('asks for the month and the run of months, and reads the answer', () async {
      final rec = _Recorder((_) => (200, envelope(statsJson(history: [hist(2026, 9, expense: 5)]))));
      final api = StatsApi(ReviewApi(auth: _Auth(), dio: Dio()..httpClientAdapter = rec));
      final r = await api.fetch(anchor: oct, months: [MonthRef(2026, 9), oct]);
      expect(
        rec.calls.single.uri.toString(),
        'https://x.test/api/integrations/stats?month=10&year=2026&months=2026-9,2026-10',
      );
      expect(r.stats.expense, 60000);
      expect(r.stats.byCategory.first.category, 'food');
      expect(r.daily.length, 31);
      expect(r.history[MonthRef(2026, 9)]!.expense, 5);
    });

    test('without months it asks for the month alone', () async {
      final rec = _Recorder((_) => (200, envelope(statsJson())));
      final api = StatsApi(ReviewApi(auth: _Auth(), dio: Dio()..httpClientAdapter = rec));
      await api.fetch(anchor: oct);
      expect(rec.calls.single.uri.query, 'month=10&year=2026');
    });

    test('an answer with no daily list, or no history when asked for, is an old server', () {
      expect(
        () => parseStats({'income': 1, 'expense': 1}, anchor: oct),
        throwsA(isA<ApiException>().having(isOldServer, 'old server', isTrue)),
      );
      final noHistory = statsJson()..remove('history');
      expect(
        () => parseStats(noHistory, anchor: oct, wantHistory: true),
        throwsA(isA<ApiException>().having(isOldServer, 'old server', isTrue)),
      );
      expect(parseStats(noHistory, anchor: oct).history, isEmpty, reason: 'history is optional when not asked for');
    });

    test('something that is not an object is a bad response', () {
      expect(
        () => parseStats([1], anchor: oct),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'BAD_RESPONSE')),
      );
    });

    test('rows with the wrong shape are skipped, missing numbers are zero', () {
      final r = parseStats({
        'income': null,
        'expense': 'x',
        'byCategory': [
          {'category': 5, 'total': 1},
          {'category': 'food', 'total': 7},
        ],
        'daily': [
          {'day': 1},
          'junk',
        ],
      }, anchor: oct);
      expect(r.stats.income, 0);
      expect(r.stats.expense, 0);
      expect(r.stats.byCategory.map((c) => c.category), ['food']);
      expect(r.daily.length, 1);
      expect(r.daily.single.expense, 0);
    });
  });

  group('buildAnalytics', () {
    test('this month: days so far, the average over them, and the same days of last month', () {
      final d = buildAnalytics(range: AnalyticsRange.thisMonth, now: now, main: october(), previousMonth: september());
      final spent = [for (var i = 1; i <= 18; i++) i * 1000].fold<int>(0, (a, b) => a + b);
      expect(d.spent, spent);
      expect(d.income, 900000);
      expect(d.points.length, 31);
      expect(d.points[17].future, isFalse);
      expect(d.points[18].future, isTrue, reason: 'the 19th has not happened');
      expect(d.dayCount, 18);
      expect(d.averagePerDay, (spent / 18).round());
      expect(d.previousSpent, 18 * 2000, reason: 'the first 18 days of September, not all 30');
      expect(d.comparedWith, 'last month so far');
      expect(d.deltaPercent, ((spent - 36000) * 100 / 36000).round());
      expect(d.period, 'October 2026');
      expect(d.points[8].longLabel, 'Fri 9 Oct');
    });

    test('the peak is the biggest bar that has happened', () {
      final d = buildAnalytics(range: AnalyticsRange.thisMonth, now: now, main: october(), previousMonth: september());
      expect(d.peakIndex, 17);
      final flat = buildAnalytics(
        range: AnalyticsRange.thisMonth,
        now: now,
        main: parse(statsJson(expense: 0, days: List.filled(31, 0))),
      );
      expect(flat.peakIndex, isNull);
    });

    test('last month uses the whole month and the month before it', () {
      final main = parse(
        statsJson(
          expense: 60000,
          income: 900000,
          days: List.filled(30, 2000),
          history: [hist(2026, 8, expense: 40000)],
        ),
        anchor: MonthRef(2026, 9),
        history: true,
      );
      final d = buildAnalytics(range: AnalyticsRange.lastMonth, now: now, main: main);
      expect(d.spent, 60000);
      expect(d.dayCount, 30);
      expect(d.averagePerDay, 2000);
      expect(d.previousSpent, 40000);
      expect(d.deltaPercent, 50);
      expect(d.points.every((p) => !p.future), isTrue);
    });

    test('3 months adds the months and compares with the 3 before', () {
      final main = parse(
        statsJson(
          history: [
            hist(2026, 4, expense: 1000),
            hist(2026, 5, expense: 1000),
            hist(2026, 6, expense: 1000),
            hist(
              2026,
              7,
              expense: 2000,
              income: 10000,
              cats: [
                {'category': 'food', 'total': 1500},
                {'category': 'rent', 'total': 500},
              ],
            ),
            hist(
              2026,
              8,
              expense: 3000,
              income: 10000,
              cats: [
                {'category': 'food', 'total': 500},
                {'category': 'travel', 'total': 2500},
              ],
            ),
            hist(
              2026,
              9,
              expense: 4000,
              income: 10000,
              cats: [
                {'category': 'rent', 'total': 4000},
              ],
            ),
          ],
        ),
        anchor: MonthRef(2026, 9),
        history: true,
      );
      final d = buildAnalytics(range: AnalyticsRange.threeMonths, now: now, main: main);
      expect(d.spent, 9000);
      expect(d.income, 30000);
      expect(d.previousSpent, 3000);
      expect(d.deltaPercent, 200);
      expect(d.points.map((p) => p.label), ['Jul', 'Aug', 'Sep']);
      expect(d.points.map((p) => p.value), [2000, 3000, 4000]);
      expect(d.period, 'Jul to Sep 2026');
      expect(d.dayCount, 31 + 31 + 30);
      expect(d.categories.map((c) => (c.category, c.total)), [('rent', 4500), ('travel', 2500), ('food', 2000)]);
      expect(d.topCategoryShare, 50);
      expect(d.comparedWith, 'the 3 months before');
    });

    test('a year that crosses a calendar year says so in its period', () {
      final d = buildAnalytics(
        range: AnalyticsRange.year,
        now: now,
        main: parse(statsJson(history: const []), history: true, anchor: MonthRef(2026, 9)),
      );
      expect(d.period, 'Oct 2025 to Sep 2026');
      expect(d.points.length, 12);
      expect(d.points.first.label, 'Oct');
    });

    test('no earlier spending means no comparison', () {
      final d = buildAnalytics(range: AnalyticsRange.thisMonth, now: now, main: october());
      expect(d.previousSpent, 0);
      expect(d.deltaPercent, isNull);
    });

    test('saving rate and overspending', () {
      AnalyticsData make(int income, int expense) => buildAnalytics(
        range: AnalyticsRange.thisMonth,
        now: now,
        main: parse(statsJson(income: income, expense: expense, days: List.filled(31, 0), cats: const [])),
      );
      expect(make(100000, 25000).savedPercent, 75);
      expect(make(100000, 130000).savedPercent, -30);
      expect(make(0, 5000).savedPercent, isNull);
      expect(make(0, 0).isEmpty, isTrue);
      expect(make(0, 5000).isEmpty, isFalse);
    });

    test('a month the server did not return counts as nothing', () {
      final main = parse(statsJson(history: [hist(2026, 9, expense: 100)]), anchor: MonthRef(2026, 9), history: true);
      final d = buildAnalytics(range: AnalyticsRange.threeMonths, now: now, main: main);
      expect(d.points.map((p) => p.value), [0, 0, 100]);
    });
  });

  group('merchants and categories', () {
    test('group by name ignoring case and spacing, expenses only, biggest first', () {
      final top = topMerchants([
        tx('Swiggy', 400),
        tx('swiggy ', 300),
        tx('SWIGGY', 100),
        tx('Amazon', 900),
        tx('Salary', 99999, type: 'income'),
        tx('   ', 5000),
        tx('Uber', 50),
      ]);
      expect(top.map((m) => m.name), ['Amazon', 'Swiggy', 'Uber']);
      expect(top[1].total, 800);
      expect(top[1].count, 3);
      expect(top[1].name, 'Swiggy', reason: 'shown the way it was first written');
    });

    test('take limits the list', () {
      final rows = [for (var i = 0; i < 9; i++) tx('M$i', 100 + i)];
      expect(topMerchants(rows).length, 5);
      expect(topMerchants(rows, take: 2).map((m) => m.name), ['M8', 'M7']);
    });

    test('category rows fold the rest into Other so they add up', () {
      final cats = [for (var i = 0; i < 9; i++) CategoryTotal('c$i', (9 - i) * 100)];
      final spent = cats.fold<int>(0, (s, c) => s + c.total) + 40;
      final rows = categoryRows(cats, spent);
      expect(rows.length, 7);
      expect(rows.last.category, isNull);
      expect(rows.fold<int>(0, (s, r) => s + r.total), spent);
      expect(rows.first.share, (900 * 100 / spent).round());
      expect(categoryRows(cats, 0), isEmpty);
    });

    test('no Other row when the categories cover everything', () {
      final rows = categoryRows([CategoryTotal('food', 100), CategoryTotal('rent', 100)], 200);
      expect(rows.length, 2);
      expect(rows.every((r) => r.category != null), isTrue);
    });
  });

  group('chart maths', () {
    test('compactRupees', () {
      expect(compactRupees(0), '₹0');
      expect(compactRupees(99900), '₹999');
      expect(compactRupees(420000), '₹4.2k');
      expect(compactRupees(4000000), '₹40k');
      expect(compactRupees(15000000), '₹1.5L');
      expect(compactRupees(250000000), '₹25L');
      expect(compactRupees(2500000000), '₹2.5Cr');
      expect(compactRupees(-420000), '-₹4.2k');
    });

    test('compactRupees carries a value that rounds up to the next unit instead of writing 1000k', () {
      expect(compactRupees(99960), '₹1k', reason: '999.6 rupees');
      expect(compactRupees(99940), '₹999');
      expect(compactRupees(9994000), '₹1L', reason: '99.94k is 100k, which is a lakh');
      expect(compactRupees(9949000), '₹99k');
      expect(compactRupees(999999900), '₹1Cr');
      expect(compactRupees(-9994000), '-₹1L');
    });

    test('compactRupees on another base currency counts in thousands, millions and billions', () {
      addTearDown(() => useBaseCurrency('INR'));
      useBaseCurrency('USD');
      expect(compactRupees(0), r'$0');
      expect(compactRupees(99900), r'$999');
      expect(compactRupees(420000), r'$4.2k');
      expect(compactRupees(4000000), r'$40k');
      expect(compactRupees(15000000), r'$150k', reason: 'no lakh outside India');
      expect(compactRupees(250000000), r'$2.5M');
      expect(compactRupees(100000000000), r'$1B');
      expect(compactRupees(-420000), r'-$4.2k');
      expect(compactRupees(99960), r'$1k', reason: '999.6 dollars');
      expect(compactRupees(99940), r'$999');
      expect(compactRupees(99960000), r'$1M', reason: '999.6k is a million, not 1000k');
      expect(compactRupees(99940000), r'$999k');
      expect(compactRupees(-99960000), r'-$1M');
      expect(compactRupees(99996000000), r'$1B');
    });

    test('bar gap follows the count', () {
      expect(barGap(31), 2);
      expect(barGap(12), 6);
      expect(barGap(3), 14);
    });

    test('a few bars stay slim, many fill their slot', () {
      expect(barWidth(3, 296), 48);
      expect(barWidth(12, 296), closeTo(296 / 12 - 6, 0.001));
      expect(barWidth(31, 296), closeTo(296 / 31 - 2, 0.001));
      expect(barWidth(200, 296), 3, reason: 'never thinner than a hairline you can see');
      expect(barWidth(0, 296), 0);
    });

    test('a position falls on a bar, clamped to the ends', () {
      expect(barIndexAt(0, 300, 30), 0);
      expect(barIndexAt(299, 300, 30), 29);
      expect(barIndexAt(-20, 300, 30), 0);
      expect(barIndexAt(900, 300, 30), 29);
      expect(barIndexAt(150, 300, 30), 15);
      expect(barIndexAt(10, 300, 0), isNull);
      expect(barIndexAt(10, 0, 5), isNull);
    });

    test('labels thin out until they fit', () {
      expect(labelStep(12, 296, 24), 1);
      expect(labelStep(12, 296, 48), 2);
      expect(labelStep(31, 296, 22), 3);
      expect(labelStep(31, 296, 44), 5);
      expect(labelStep(1, 296, 44), 1);
    });
  });

  group('screen', () {
    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('this month in ${b.name} at ${scale}x text lays out without overflow', (tester) async {
          usePhone(tester, logical: const Size(360, 1800));
          await tester.pumpWidget(screenWith(happy(), brightness: b, scale: scale));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Spent in October 2026'), findsOneWidget);
          expect(find.text('Top merchants'), findsOneWidget);
          expect(find.text('Swiggy'), findsOneWidget);
          expect(find.text('Amazon'), findsOneWidget);
        });
      }
    }

    testWidgets('the hero says what was spent and how it compares', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(screenWith(happy()));
      await tester.pumpAndSettle();
      // 171000 paise spent in the first 18 days, 36000 in the same days of September.
      expect(find.text('₹1,710'), findsOneWidget);
      expect(find.textContaining('more than last month so far'), findsOneWidget);
      expect(find.text('Money in'), findsOneWidget);
      expect(find.text('Left over'), findsOneWidget);
      expect(find.text('Highest: Sun 18 Oct'), findsOneWidget);
      expect(find.text('Food took 100% of spending.'), findsNothing);
    });

    testWidgets('the pills switch range and fetch it', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final stats = happy();
      await tester.pumpWidget(screenWith(stats));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Year'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Spent in Oct 2025 to Sep 2026'), findsOneWidget);
      expect(find.text('Month by month'), findsOneWidget);
      final year = stats.asked.last;
      expect(year.$1, MonthRef(2026, 9));
      expect(year.$2.length, 24);
      await tester.tap(find.descendant(of: find.byType(SegmentedPills<AnalyticsRange>), matching: find.text('Oct')));
      await tester.pumpAndSettle();
      expect(find.text('Day by day'), findsOneWidget);
    });

    testWidgets('3 months draws three slim bars with a label under each, and the year all twelve', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(screenWith(happy()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('3 months'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final m in ['Jul', 'Aug', 'Sep']) {
        expect(find.descendant(of: find.byType(SpendChart), matching: find.text(m)), findsOneWidget);
      }
      expect(find.text('Highest: September 2026'), findsOneWidget);
      await tester.tap(find.text('Year'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.descendant(of: find.byType(SpendChart), matching: find.text('Dec')),
        findsOneWidget,
        reason: 'every month has room at normal text size',
      );
    });

    testWidgets('pressing a bar reads it, with a tick, and tapping it again lets go', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final played = <String>[];
      Haptics.onPlay = played.add;
      await tester.pumpWidget(screenWith(happy()));
      await tester.pumpAndSettle();
      final chart = find.byType(SpendChart);
      final box = tester.getRect(chart);
      // The chart's width is the card's inner width; the 9th of 31 bars sits at about 9/31 of it.
      final at = Offset(box.left + box.width * (8.5 / 31), box.top + 150);
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Fri 9 Oct'), findsOneWidget);
      expect(find.text('₹90'), findsOneWidget);
      expect(played, contains('select'));
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Fri 9 Oct'), findsNothing);
      expect(find.text('Highest: Sun 18 Oct'), findsOneWidget);
    });

    testWidgets('a day that has not happened cannot be selected', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(screenWith(happy()));
      await tester.pumpAndSettle();
      final box = tester.getRect(find.byType(SpendChart));
      await tester.tapAt(Offset(box.left + box.width * (25.5 / 31), box.top + 150));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Highest: Sun 18 Oct'), findsOneWidget, reason: 'still showing the peak');
    });

    testWidgets('the chart is one adjustable element for a screen reader, with a summary and a table', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(screenWith(happy()));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(
          RegExp(r'Spending per day in October 2026\. Total 1,710 rupees\. Highest 180 rupees on Sun 18 Oct'),
        ),
        findsOneWidget,
      );
      final node = tester.getSemantics(find.bySemanticsLabel(RegExp('Spending per day')));
      expect(node.getSemanticsData().hasAction(SemanticsAction.increase), isTrue);
      expect(node.getSemanticsData().hasAction(SemanticsAction.decrease), isTrue);
      tester.semantics.increase(find.semantics.byLabel(RegExp('Spending per day')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Thu 1 Oct'), findsOneWidget, reason: 'stepping forward from nothing lands on the first day');
      await tester.tap(find.text('Show values'));
      await tester.pumpAndSettle();
      expect(find.text('Hide values'), findsOneWidget);
      expect(find.text('Sun 18 Oct'), findsWidgets);
      handle.dispose();
    });

    testWidgets('tapping a category lights it and dims the others', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(screenWith(happy()));
      await tester.pumpAndSettle();
      expect(find.text('Food'), findsOneWidget);
      double opacityOf(String label) => tester
          .widget<AnimatedOpacity>(find.ancestor(of: find.text(label), matching: find.byType(AnimatedOpacity)).first)
          .opacity;
      expect(opacityOf('Food'), 1);
      expect(opacityOf('Rent'), 1);
      await tester.tap(find.text('Food'));
      await tester.pumpAndSettle();
      expect(opacityOf('Food'), 1);
      expect(opacityOf('Rent'), lessThan(1));
      await tester.tap(find.text('Food'));
      await tester.pumpAndSettle();
      expect(opacityOf('Rent'), 1);
    });

    testWidgets('hidden balances mask every figure', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(screenWith(happy(), hidden: true));
      await tester.pumpAndSettle();
      expect(find.text('₹1,710'), findsNothing);
      expect(find.text('••••'), findsWidgets);
      expect(find.textContaining('₹'), findsNothing);
    });

    testWidgets('a range with nothing in it says so and keeps the pills', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      final stats = FakeStats(
        (a, m) async => parse(
          statsJson(income: 0, expense: 0, days: List.filled(31, 0), cats: const []),
          anchor: a,
        ),
      );
      await tester.pumpWidget(screenWith(stats));
      await tester.pumpAndSettle();
      expect(find.text('Nothing in October 2026'), findsOneWidget);
      expect(find.text('Year'), findsOneWidget);
    });

    testWidgets('an old server gets "Update the server", not a crash', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      final stats = FakeStats(
        (a, m) async => throw const ApiException(code: 'SERVER_TOO_OLD', message: '', status: 404),
      );
      await tester.pumpWidget(screenWith(stats));
      await tester.pumpAndSettle();
      expect(find.text('Update the server'), findsOneWidget);
    });

    testWidgets('a failure offers Try again, which asks again', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      var calls = 0;
      final stats = FakeStats((a, m) async {
        calls++;
        if (calls <= 2) throw const ApiException(code: 'NETWORK', message: 'x');
        return october();
      });
      await tester.pumpWidget(screenWith(stats));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't load"), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Spent in October 2026'), findsOneWidget);
    });

    testWidgets('while loading the page shows placeholders, not a spinner', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      final stats = FakeStats((a, m) => Future<StatsResult>.delayed(const Duration(seconds: 5), october));
      await tester.pumpWidget(screenWith(stats));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(Skeleton), findsWidgets);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });

    testWidgets('merchants that fail to load say so inline and the rest of the page stays', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(
        screenWith(
          happy(),
          merchantsError: const ApiException(code: 'NETWORK', message: 'x'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text("Couldn't load merchants."), findsOneWidget);
      expect(find.text('Spent in October 2026'), findsOneWidget);
    });

    testWidgets('no named merchants', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(screenWith(happy(), rows: [tx('', 1000)]));
      await tester.pumpAndSettle();
      expect(find.text('No named merchants in this period.'), findsOneWidget);
    });

    testWidgets('a long window is read page by page up to five pages and says it was cut', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final skips = <int>[];
      Future<TransactionPage> fetcher({
        required int skip,
        required int limit,
        String? type,
        String? accountId,
        String? search,
        String? category,
        DateTime? dateFrom,
        DateTime? dateTo,
      }) async {
        skips.add(skip);
        expect(type, 'expense');
        expect(dateFrom, DateTime(2026, 10, 1));
        expect(dateTo, DateTime(2026, 10, 18), reason: 'this month stops today');
        return TransactionPage(
          data: [for (var i = 0; i < 100; i++) tx('Shop', 100)],
          total: 1000,
          skip: skip,
          limit: 100,
        );
      }

      await tester.pumpWidget(
        harness(
          screen: const AnalyticsScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          fetcher: fetcher,
          extra: [statsApiProvider.overrideWithValue(happy()), analyticsNowProvider.overrideWithValue(now)],
        ),
      );
      await tester.pumpAndSettle();
      expect(skips, [0, 100, 200, 300, 400]);
      expect(find.text('From the newest 500 expenses in this period.'), findsOneWidget);
    });
  });
}
