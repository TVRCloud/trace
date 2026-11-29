import 'dart:async';

import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/budgets_api.dart' show isOldServer;
import 'package:trace_money/core/api/forecast_api.dart';
import 'package:trace_money/core/forecast.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/forecast/forecast_chart.dart';
import 'package:trace_money/features/forecast/forecast_screen.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/shared/haptics.dart';
import 'package:trace_money/shared/widgets.dart' show Skeleton;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

/// A forecast answer for [days] days starting on 1 Nov 2026, built the way the
/// server builds it: a balance per day, the known payments, the totals.
Map<String, Object?> forecastDoc({
  int days = 30,
  int start = 12450000,
  int dailySpend = 90000,
  List<(int, String, String, int)> events = const [
    (3, 'recurring', 'Rent', -2500000),
    (6, 'card', 'Axis Magnus statement', -1850000),
    (9, 'subscription', 'Netflix', -64900),
    (14, 'loan', 'Loan EMI', -900000),
    (17, 'recurring', 'Salary', 7500000),
    (22, 'recurring', 'Electricity', -240000),
  ],
  int accounts = 2,
  List<String> assumptions = const [
    'Starts from your bank, cash and wallet balances.',
    'Everyday spending is about the same as the last 30 days.',
  ],
}) {
  String d(int i) =>
      DateTime(2026, 11, 1 + i).toIso8601String().substring(0, 10);
  var bal = start;
  final points = <Map<String, Object?>>[];
  for (var i = 0; i < days; i++) {
    var change = i == 0 ? 0 : -dailySpend;
    for (final e in events) {
      if (e.$1 == i) change += e.$4;
    }
    bal += change;
    points.add({'date': d(i), 'balance': bal, 'change': change});
  }
  final low = points.reduce(
    (a, b) => (b['balance']! as int) < (a['balance']! as int) ? b : a,
  );
  final neg = points.where((p) => (p['balance']! as int) < 0).toList();
  final inWindow = events.where((e) => e.$1 < days).toList();
  return {
    'days': days,
    'generatedAt': '2026-11-01T06:00:00.000Z',
    'timeZone': 'Asia/Kolkata',
    'currency': 'INR',
    'startingBalance': start,
    'endBalance': bal,
    'lowest': {'date': low['date'], 'balance': low['balance']},
    'goesNegative': neg.isNotEmpty,
    'firstNegativeDate': neg.isEmpty ? null : neg.first['date'],
    'points': points,
    'events': [
      for (final e in inWindow)
        {'date': d(e.$1), 'kind': e.$2, 'label': e.$3, 'amount': e.$4},
    ],
    'totals': {
      'inflows': inWindow
          .where((e) => e.$4 > 0)
          .fold<int>(0, (s, e) => s + e.$4),
      'outflows': -inWindow
          .where((e) => e.$4 < 0)
          .fold<int>(0, (s, e) => s + e.$4),
      'dailySpendTotal': dailySpend * (days - 1),
    },
    'inputs': {
      'accounts': accounts,
      'lookbackDays': 30,
      'dailyAverageSpend': dailySpend,
      'recurringCount': 3,
      'billCount': 2,
      'subscriptionCount': 1,
      'assumptions': assumptions,
    },
  };
}

/// Dips under zero on 12 Nov (day 11), recovers when the salary lands on day 24.
Map<String, Object?> shortDoc() => forecastDoc(
  start: 3200000,
  dailySpend: 110000,
  events: const [
    (3, 'recurring', 'Rent', -2500000),
    (6, 'card', 'Axis Magnus statement', -1850000),
    (24, 'recurring', 'Salary', 7500000),
  ],
);

class FakeForecastServer {
  FakeForecastServer([this.doc]);
  Map<String, Object?>? doc;
  final paths = <String>[];
  Object? failWith;
  Completer<Object?>? hold;

  Future<Object?> call(
    String method,
    String path, {
    Object? body,
    String? idempotencyKey,
  }) async {
    expect(method, 'GET', reason: 'the forecast only reads');
    paths.add(path);
    final h = hold;
    if (h != null) return h.future;
    final f = failWith;
    if (f != null) throw f;
    final days = int.parse(Uri.parse(path).queryParameters['days']!);
    // The server answers for the days asked; rebuild the doc for that window.
    final base = doc ?? forecastDoc(days: days);
    if (doc == null) return base;
    return days == (base['days'] as int)
        ? base
        : forecastDoc(
            days: days,
            accounts: (base['inputs']! as Map)['accounts']! as int,
          );
  }
}

Widget app(
  FakeForecastServer server, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool hidden = false,
  Widget screen = const ForecastScreen(),
}) => harness(
  screen: screen,
  brightness: brightness,
  textScale: scale,
  native: FakeNative(),
  extra: [
    forecastApiProvider.overrideWithValue(ForecastApi(server.call)),
    if (hidden) balanceHiddenProvider.overrideWith(() => _Hidden()),
  ],
);

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

void main() {
  setUp(() => Haptics.onPlay = (_) {});
  tearDown(() => Haptics.onPlay = null);

  group('parsing and the API', () {
    test(
      'reads the days, the lowest point, the events and the assumptions',
      () {
        final d = ForecastData.fromJson(forecastDoc());
        expect(d.days, 30);
        expect(d.points, hasLength(30));
        expect(
          d.points.first.date,
          DateTime(2026, 11, 1),
          reason: 'a calendar day, not an instant',
        );
        expect(d.startingBalance, 12450000);
        expect(
          d.lowest.balance,
          d.points.map((p) => p.balance).reduce((a, b) => a < b ? a : b),
        );
        expect(d.goesNegative, isFalse);
        expect(d.firstNegativeDate, isNull);
        expect(d.events.first.kind, ForecastKind.recurring);
        expect(d.events[1].kind, ForecastKind.card);
        expect(d.events[1].amount, -1850000, reason: 'money out is negative');
        expect(d.inflows, 7500000);
        expect(d.outflows, 5554900, reason: 'both totals are positive numbers');
        expect(d.hasAccounts, isTrue);
        expect(d.assumptions, hasLength(2));
      },
    );

    test('a dip under zero is flagged with the first day it happens', () {
      final d = ForecastData.fromJson(shortDoc());
      expect(d.goesNegative, isTrue);
      expect(d.firstNegativeDate, isNotNull);
      expect(d.lowest.balance, isNegative);
    });

    test('no day list means an older server', () {
      expect(
        () => ForecastData.fromJson({'days': 30}),
        throwsA(predicate<Object>((e) => isOldServer(e))),
      );
    });

    test('something that is not a map is a bad response', () {
      expect(
        () => ForecastData.fromJson('x'),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'BAD_RESPONSE'),
        ),
      );
    });

    test('a missing lowest point is found from the days', () {
      final doc = forecastDoc()..remove('lowest');
      final d = ForecastData.fromJson(doc);
      expect(
        d.lowest.balance,
        d.points.map((p) => p.balance).reduce((a, b) => a < b ? a : b),
      );
    });

    test(
      'blank assumptions are dropped and unknown kinds count as repeating',
      () {
        final doc = forecastDoc(assumptions: ['  ', 'Real line']);
        (doc['events']! as List<Object?>).add({
          'date': '2026-11-05',
          'kind': 'mystery',
          'label': 'X',
          'amount': -100,
        });
        final d = ForecastData.fromJson(doc);
        expect(d.assumptions, ['Real line']);
        expect(d.events.last.kind, ForecastKind.recurring);
      },
    );

    test('the request names the window and is a plain GET', () async {
      final s = FakeForecastServer();
      final data = await ForecastApi(s.call).forecast(60);
      expect(s.paths.single, '/api/integrations/forecast?days=60');
      expect(data.points, hasLength(60));
    });
  });

  group('chart maths', () {
    test('the scale takes in zero once a day dips under it', () {
      final s = ChartScale.of([500000, -200000, 100000]);
      expect(s.showsZero, isTrue);
      expect(s.fractionFromTop(500000), lessThan(s.fractionFromTop(100000)));
      expect(s.fractionFromTop(-200000), greaterThan(s.fractionFromTop(0)));
    });

    test('an all positive series does not draw zero', () {
      expect(ChartScale.of([100, 200, 300]).showsZero, isFalse);
    });

    test('an all negative series reaches up to zero', () {
      final s = ChartScale.of([-300, -200, -100]);
      expect(s.showsZero, isTrue);
      expect(s.fractionFromTop(0), lessThan(s.fractionFromTop(-100)));
    });

    test('a flat line and an empty list still have a height', () {
      final flat = ChartScale.of([5000, 5000, 5000]);
      expect(flat.high, greaterThan(flat.low));
      expect(
        ChartScale.of(const []).high,
        greaterThan(ChartScale.of(const []).low),
      );
      expect(flat.fractionFromTop(5000), inInclusiveRange(0.0, 1.0));
    });

    test('the first day sits on the left edge and the last on the right', () {
      expect(dayIndexAt(0, 300, 30), 0);
      expect(dayIndexAt(300, 300, 30), 29);
      expect(dayIndexAt(150, 300, 30), 15);
      expect(dayIndexAt(-20, 300, 30), 0);
      expect(dayIndexAt(900, 300, 30), 29);
      expect(dayIndexAt(10, 300, 1), 0);
      expect(dayIndexAt(10, 300, 0), isNull);
      expect(dayIndexAt(10, 0, 5), isNull);
    });

    test(
      'axis labels include the first and last day and are evenly spread',
      () {
        expect(axisLabelIndexes(30, 3), [0, 15, 29]);
        expect(axisLabelIndexes(30, 2), [0, 29]);
        expect(axisLabelIndexes(7, 3), [0, 3, 6]);
        expect(axisLabelIndexes(2, 3), [0, 1]);
        expect(axisLabelIndexes(1, 3), [0]);
        expect(axisLabelIndexes(0, 3), isEmpty);
        expect(axisLabelIndexes(30, 1), [0]);
      },
    );

    test('events are found by calendar day', () {
      final d = ForecastData.fromJson(forecastDoc());
      expect(eventsOn(d.events, DateTime(2026, 11, 4)).map((e) => e.label), [
        'Rent',
      ]);
      expect(eventsOn(d.events, DateTime(2026, 11, 5)), isEmpty);
    });

    test('the headline leads with the balance, or with the day the money may run out', () {
      String money(int p) => '₹$p';
      final ok = headlineOf(ForecastData.fromJson(forecastDoc()), money);
      expect(ok.short, isFalse);
      expect(ok.label, 'Balance on 30 Nov');
      expect(ok.paise, ForecastData.fromJson(forecastDoc()).endBalance);
      expect(ok.detail, startsWith('Lowest ₹'));
      final short = headlineOf(ForecastData.fromJson(shortDoc()), money);
      expect(short.short, isTrue);
      expect(short.label, startsWith('You may run short on '));
      expect(short.paise, isNegative);
    });

    test('the Plan tile shows the shortfall, the end balance, or nothing', () {
      expect(tileOf(ForecastData.fromJson(forecastDoc(accounts: 0))), isNull);
      final ok = tileOf(ForecastData.fromJson(forecastDoc()))!;
      expect(ok.short, isFalse);
      expect(ok.caption, 'in 30 days');
      final short = tileOf(ForecastData.fromJson(shortDoc()))!;
      expect(short.short, isTrue);
      expect(
        short.paise,
        isPositive,
        reason:
            'the tile says "short by", so the figure is the size of the gap',
      );
      expect(short.caption, startsWith('short by '));
    });
  });

  group('screen', () {
    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
          'shows the hero, the chart, the payments and the totals in ${b.name} at ${scale}x',
          (tester) async {
            usePhone(tester, logical: Size(360, scale > 1 ? 4200 : 2000));
            await tester.pumpWidget(
              app(FakeForecastServer(), brightness: b, scale: scale),
            );
            await tester.pumpAndSettle();
            expect(find.text('Forecast'), findsOneWidget);
            expect(find.text('Balance on 30 Nov'), findsOneWidget);
            expect(find.text('Day by day'), findsOneWidget);
            expect(find.byType(ForecastChart), findsOneWidget);
            expect(find.text('Coming up'), findsOneWidget);
            expect(find.text('Rent'), findsOneWidget);
            expect(find.text('Salary'), findsOneWidget);
            expect(find.text('In and out'), findsOneWidget);
            expect(find.text('Money in'), findsOneWidget);
            expect(find.text('Money out'), findsOneWidget);
            expect(find.text('How this is worked out'), findsOneWidget);
            expect(tester.takeException(), isNull, reason: 'no overflow');
          },
        );
      }
    }

    testWidgets('a dip under zero is said in words, with the day', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 2000));
      await tester.pumpWidget(app(FakeForecastServer(shortDoc())));
      await tester.pumpAndSettle();
      expect(find.textContaining('You may run short on '), findsOneWidget);
      expect(find.textContaining('Lowest point on '), findsOneWidget);
      expect(
        find.text('₹0'),
        findsOneWidget,
        reason: 'the zero line is labelled',
      );
    });

    testWidgets('the window switch asks the server for that many days', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 2000));
      final s = FakeForecastServer();
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(s.paths, ['/api/integrations/forecast?days=30']);
      await tester.tap(find.text('7 days'));
      await tester.pumpAndSettle();
      expect(s.paths.last, '/api/integrations/forecast?days=7');
      expect(find.text('Balance on 7 Nov'), findsOneWidget);
      await tester.tap(find.text('60 days'));
      await tester.pumpAndSettle();
      expect(s.paths.last, '/api/integrations/forecast?days=60');
      expect(find.text('Balance on 30 Dec'), findsOneWidget);
    });

    testWidgets(
      'pressing a day reads it, with a tick, and tapping it again lets go',
      (tester) async {
        usePhone(tester, logical: const Size(360, 2000));
        final played = <String>[];
        Haptics.onPlay = played.add;
        await tester.pumpWidget(app(FakeForecastServer()));
        await tester.pumpAndSettle();
        expect(find.textContaining('Lowest point, '), findsOneWidget);
        final box = tester.getRect(find.byType(ForecastChart));
        // The chart is as wide as the card's inner width; day 4 of 30 (index 3, 4 Nov) is Rent day.
        final w = box.width;
        final at = Offset(box.left + w * (3 / 29), box.top + 120);
        await tester.tapAt(at);
        await tester.pump(const Duration(milliseconds: 100));
        final inChart = find.descendant(
          of: find.byType(ForecastChart),
          matching: find.text('Wed 4 Nov'),
        );
        expect(inChart, findsOneWidget);
        expect(
          find.textContaining('Rent −'),
          findsOneWidget,
          reason: 'the day names its known payment',
        );
        expect(played, contains('select'));
        await tester.tapAt(at);
        await tester.pump(const Duration(milliseconds: 100));
        expect(inChart, findsNothing);
        expect(find.textContaining('Lowest point, '), findsOneWidget);
      },
    );

    testWidgets('dragging along the chart moves from day to day', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 2000));
      final played = <String>[];
      Haptics.onPlay = played.add;
      await tester.pumpWidget(app(FakeForecastServer()));
      await tester.pumpAndSettle();
      final box = tester.getRect(find.byType(ForecastChart));
      final g = await tester.startGesture(Offset(box.left + 4, box.top + 120));
      await tester.pump(const Duration(milliseconds: 50));
      for (var i = 0; i < 8; i++) {
        await g.moveBy(const Offset(18, 0));
        await tester.pump(const Duration(milliseconds: 20));
      }
      await g.up();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        played.where((p) => p == 'select').length,
        greaterThan(1),
        reason: 'a tick per day crossed',
      );
    });

    testWidgets('the chart is one adjustable element for a screen reader', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      usePhone(tester, logical: const Size(360, 2000));
      await tester.pumpWidget(app(FakeForecastServer()));
      await tester.pumpAndSettle();
      final label = RegExp(
        r'30 day forecast\. Balance on 30 Nov, .* rupees\. Lowest .* rupees on .*\. 6 known payments',
      );
      expect(find.bySemanticsLabel(label), findsOneWidget);
      final node = tester.getSemantics(find.bySemanticsLabel(label));
      expect(
        node.getSemanticsData().hasAction(SemanticsAction.increase),
        isTrue,
      );
      expect(
        node.getSemanticsData().hasAction(SemanticsAction.decrease),
        isTrue,
      );
      tester.semantics.increase(find.semantics.byLabel(label));
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.text('Sun 1 Nov'),
        findsOneWidget,
        reason: 'stepping forward from nothing lands on the first day',
      );
      tester.semantics.increase(find.semantics.byLabel(label));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Mon 2 Nov'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('hidden balances mask every figure and the axis', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 2000));
      await tester.pumpWidget(app(FakeForecastServer(), hidden: true));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('₹'),
        findsNothing,
        reason: 'no amount is shown anywhere',
      );
      expect(find.text('••••'), findsWidgets);
    });

    testWidgets('the rest of the payments are one tap away', (tester) async {
      usePhone(tester, logical: const Size(360, 2000));
      await tester.pumpWidget(app(FakeForecastServer()));
      await tester.pumpAndSettle();
      expect(find.text('Electricity'), findsNothing);
      await tester.tap(find.text('Show 1 more'));
      await tester.pumpAndSettle();
      expect(find.text('Electricity'), findsOneWidget);
      expect(find.text('Show fewer'), findsOneWidget);
    });

    testWidgets('the assumptions open and close', (tester) async {
      usePhone(tester, logical: const Size(360, 2000));
      await tester.pumpWidget(app(FakeForecastServer()));
      await tester.pumpAndSettle();
      expect(
        find.text('Everyday spending is about the same as the last 30 days.'),
        findsNothing,
      );
      await tester.tap(find.text('How this is worked out'));
      await tester.pumpAndSettle();
      expect(
        find.text('Everyday spending is about the same as the last 30 days.'),
        findsOneWidget,
      );
      expect(find.textContaining('It is an estimate'), findsOneWidget);
      await tester.tap(find.text('How this is worked out'));
      await tester.pumpAndSettle();
      expect(
        find.text('Everyday spending is about the same as the last 30 days.'),
        findsNothing,
      );
    });

    testWidgets('with no assumptions sent, a line is made from the inputs', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 2000));
      await tester.pumpWidget(
        app(FakeForecastServer(forecastDoc(assumptions: const []))),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('How this is worked out'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Starts from 2 accounts'), findsOneWidget);
    });

    testWidgets('no accounts means nothing to forecast, with a way forward', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1000));
      await tester.pumpWidget(
        app(FakeForecastServer(forecastDoc(accounts: 0))),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nothing to forecast from yet'), findsOneWidget);
      expect(find.text('Add an account'), findsOneWidget);
      expect(find.byType(ForecastChart), findsNothing);
    });

    testWidgets('an older server says to update it', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final s = FakeForecastServer()
        ..failWith = const ApiException(
          code: 'ROUTE',
          message: '',
          status: 404,
        );
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.text('Update the server'), findsOneWidget);
    });

    testWidgets('a server without the day list also says to update it', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1000));
      await tester.pumpWidget(
        app(FakeForecastServer({'days': 30, 'startingBalance': 1})),
      );
      await tester.pumpAndSettle();
      expect(find.text('Update the server'), findsOneWidget);
    });

    testWidgets('a failure can be retried', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final s = FakeForecastServer()
        ..failWith = const ApiException(code: 'NETWORK', message: 'x');
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
      s.failWith = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Balance on 30 Nov'), findsOneWidget);
    });

    testWidgets('loading shows the shape of the screen', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final s = FakeForecastServer()..hold = Completer<Object?>();
      await tester.pumpWidget(app(s));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(Skeleton), findsWidgets);
      expect(find.text('Day by day'), findsNothing);
    });

    testWidgets('animations removed: the screen is complete at once', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 2000));
      await tester.pumpWidget(
        harness(
          screen: const ForecastScreen(),
          brightness: Brightness.light,
          disableAnimations: true,
          native: FakeNative(),
          extra: [
            forecastApiProvider.overrideWithValue(
              ForecastApi(FakeForecastServer().call),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Balance on 30 Nov'), findsOneWidget);
      await tester.tap(find.text('How this is worked out'));
      await tester.pumpAndSettle();
      expect(find.textContaining('It is an estimate'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Plan tab', () {
    testWidgets('the forecast tile shows the shortfall, with its day', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 2400));
      await tester.pumpWidget(
        app(FakeForecastServer(shortDoc()), screen: const PlanScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Forecast'), findsOneWidget);
      expect(find.textContaining('short by '), findsOneWidget);
    });

    testWidgets(
      'the forecast tile shows the balance in 30 days when all is well',
      (tester) async {
        usePhone(tester, logical: const Size(360, 2400));
        await tester.pumpWidget(
          app(FakeForecastServer(), screen: const PlanScreen()),
        );
        await tester.pumpAndSettle();
        expect(find.text('in 30 days'), findsOneWidget);
      },
    );

    test('the Plan list has a Forecast entry with its route', () {
      final e = planGroups
          .expand((g) => g.entries)
          .firstWhere((e) => e.title == 'Forecast');
      expect(e.route, '/plan/forecast');
      expect(e.section, PlanSection.forecast);
    });
  });
}
