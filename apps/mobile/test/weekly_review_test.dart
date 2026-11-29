import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/budgets_api.dart' show isOldServer;
import 'package:trace_money/core/api/notifications_api.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/weekly_review_api.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/core/weekly_review.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/features/weekly_review/weekly_review_screen.dart';
import 'package:trace_money/shared/widgets.dart' show ErrorState;
import 'package:trace_money/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

class _Auth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => (baseUrl: 'https://x.test', authorization: 'Bearer k');
}

class _Call {
  _Call(this.method, this.path, this.query, this.body, this.key);
  final String method;
  final String path;
  final String query;
  final Object? body;
  final String? key;
}

/// Records every request and answers from [respond].
class _Recorder implements HttpClientAdapter {
  _Recorder(this.respond);
  final (int, Object?) Function(String method, String path, String query) respond;
  final calls = <_Call>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    Object? body;
    if (requestStream != null) {
      final bytes = await requestStream.expand((b) => b).toList();
      body = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
    }
    calls.add(_Call(o.method, o.uri.path, o.uri.query, body, o.headers['Idempotency-Key']?.toString()));
    final (status, data) = respond(o.method, o.uri.path, o.uri.query);
    final envelope = status < 300 ? {'success': true, 'data': data, 'requestId': 'r'} : data;
    return ResponseBody.fromString(jsonEncode(envelope), status, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

/// The server's answer for the week starting [start] (a Monday).
Map<String, Object?> review({
  String start = '2026-10-12',
  bool complete = true,
  bool quiet = false,
  int unreviewed = 4,
  bool enabled = false,
  int day = 1,
}) {
  final first = DateTime.parse(start);
  final last = first.add(const Duration(days: 6));
  String d(DateTime x) => '${x.year}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';
  final spend = quiet ? List.filled(7, 0) : [124000, 0, 86000, 210000, 54000, 389000, 132000];
  final total = spend.fold<int>(0, (a, b) => a + b);
  return {
    'week': {'start': '${d(first)}T00:00:00+05:30', 'end': '${d(last)}T23:59:59+05:30', 'startDate': d(first), 'endDate': d(last), 'timeZone': 'Asia/Kolkata', 'isComplete': complete},
    'totals': {
      'spent': total,
      'income': quiet ? 0 : 4500000,
      'net': quiet ? 0 : 4500000 - total,
      'previousSpent': quiet ? 0 : 1250000,
      'change': {'amount': quiet ? 0 : total - 1250000, 'percent': quiet ? null : -20},
    },
    'topCategories': quiet
        ? []
        : [
            {'category': 'food', 'total': 412000, 'share': 40},
            {'category': 'shopping', 'total': 289000, 'share': 28},
          ],
    'topMerchants': quiet
        ? []
        : [
            {'merchant': 'Swiggy', 'total': 198000, 'count': 5},
            {'merchant': 'Amazon', 'total': 289000, 'count': 1},
          ],
    'biggestExpense': quiet ? null : {'id': 'x1', 'amount': 289000, 'description': 'Amazon order', 'category': 'shopping', 'date': '${d(first.add(const Duration(days: 5)))}T14:20:00+05:30'},
    'days': [for (var i = 0; i < 7; i++) {'date': d(first.add(Duration(days: i))), 'spent': spend[i]}],
    'noSpendDays': quiet ? 7 : 1,
    'budgets': quiet
        ? null
        : {
            'month': 10,
            'year': 2026,
            'asOf': '2026-10-24T00:00:00+05:30',
            'total': 3,
            'over': 1,
            'near': 1,
            'items': [
              {'category': 'shopping', 'spent': 910000, 'limit': 800000, 'percent': 114},
              {'category': 'food', 'spent': 1010000, 'limit': 1200000, 'percent': 84},
            ],
          },
    'spendLimit': quiet ? null : {'dailyAmount': 200000, 'daysWithin': 5, 'daysOver': 2, 'daysTracked': 7},
    'unreviewed': unreviewed,
    'highlights': quiet ? [] : ['You spent 20% less than the week before.', 'Food was 40% of your spending.'],
    'settings': {'enabled': enabled, 'day': day},
  };
}

(int, Object?) Function(String, String, String) serve({Object? Function(String query)? data, (int, Object?)? settings, (int, Object?)? get}) =>
    (method, path, query) {
      if (method == 'GET') return get ?? (200, data?.call(query) ?? review());
      return settings ?? (200, {'enabled': true, 'day': 5});
    };

(_Recorder, WeeklyReviewApi) api((int, Object?) Function(String, String, String) respond) {
  final rec = _Recorder(respond);
  final dio = Dio()..httpClientAdapter = rec;
  return (rec, WeeklyReviewApi(ReviewApi(auth: _Auth(), dio: dio)));
}

final _today = DateTime(2026, 10, 24, 10);

Widget screen(
  WeeklyReviewApi a, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool noAnimations = false,
  Widget? child,
  List<Override> extra = const [],
}) => harness(
  screen: child ?? const WeeklyReviewScreen(),
  brightness: brightness,
  textScale: scale,
  disableAnimations: noAnimations,
  native: FakeNative(),
  extra: [weeklyReviewApiProvider.overrideWithValue(a), weeklyReviewTodayProvider.overrideWithValue(_today), ...extra],
);

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

void main() {
  group('models', () {
    test('a review is read as the server sends it', () {
      final r = WeeklyReview.fromJson(review());
      expect(r.week.startDate, '2026-10-12');
      expect(r.week.endDate, '2026-10-18');
      expect(r.week.isComplete, isTrue);
      expect(r.totals.spent, 995000);
      expect(r.totals.changePercent, -20);
      expect(r.topCategories.map((c) => c.category), ['food', 'shopping']);
      expect(r.topMerchants.first.merchant, 'Swiggy');
      expect(r.biggestExpense!.amount, 289000);
      expect(r.days, hasLength(7));
      expect(r.days.first.date, DateTime(2026, 10, 12));
      expect(r.budgets!.over, 1);
      expect(r.spendLimit!.daysWithin, 5);
      expect(r.unreviewed, 4);
      expect(r.highlights, hasLength(2));
      expect(r.settings, const WeeklySettings(enabled: false, day: 1));
      expect(r.quiet, isFalse);
    });

    test('a week with nothing in it is quiet, and missing parts are left out', () {
      final q = WeeklyReview.fromJson(review(quiet: true));
      expect(q.quiet, isTrue);
      expect(q.biggestExpense, isNull);
      expect(q.budgets, isNull);
      expect(q.spendLimit, isNull);
      final bare = WeeklyReview.fromJson({
        'week': {'startDate': '2026-10-12', 'endDate': '2026-10-18'},
        'totals': {'spent': 5000},
      });
      expect(bare.days, hasLength(7), reason: 'the strip always has a bar per day');
      expect(bare.days.first.date, DateTime(2026, 10, 12));
      expect(bare.days.last.date, DateTime(2026, 10, 18));
      expect(bare.topCategories, isEmpty);
      expect(bare.settings.enabled, isFalse);
      expect(bare.week.isComplete, isTrue);
    });

    test('something that is not a review is refused, not crashed on', () {
      expect(() => WeeklyReview.fromJson('nope'), throwsA(isA<ApiException>()));
      expect(() => WeeklyReview.fromJson({'totals': {}}), throwsA(isA<ApiException>()));
      expect(() => WeeklyReview.fromJson({'week': {'startDate': 'x', 'endDate': 'y'}, 'totals': {}}), throwsA(isA<ApiException>()));
    });

    test('settings default to off on Monday and clamp the day', () {
      expect(WeeklySettings.fromJson(null), const WeeklySettings());
      expect(WeeklySettings.fromJson({'enabled': true, 'day': 9}).day, 6);
      expect(WeeklySettings.fromJson({'enabled': true, 'day': 0}).day, 0);
    });
  });

  group('helpers', () {
    test('weeks move by seven days and never into the future', () {
      expect(shiftWeek('2026-10-12', -1), '2026-10-05');
      expect(shiftWeek('2026-10-26', 1), '2026-11-02');
      expect(shiftWeek('2026-12-28', 1), '2027-01-04');
      final last = WeeklyReview.fromJson(review()).week;
      final now = WeeklyReview.fromJson(review(start: '2026-10-19', complete: false)).week;
      expect(canGoNext(last, _today), isTrue, reason: 'this week has started');
      expect(canGoNext(now, _today), isFalse, reason: 'next week has not');
      expect(canGoNext(now, DateTime(2026, 10, 26)), isTrue);
    });

    test('week titles are short, and carry the year only when needed', () {
      WeekInfo w(String a, String b) => WeekInfo(start: DateTime.parse(a), startDate: a, endDate: b, timeZone: '', isComplete: true);
      expect(weekTitle(w('2026-10-12', '2026-10-18'), _today), '12 to 18 Oct');
      expect(weekTitle(w('2026-09-28', '2026-10-04'), _today), '28 Sep to 4 Oct');
      expect(weekTitle(w('2025-12-29', '2026-01-04'), _today), '29 Dec 2025 to 4 Jan 2026');
    });

    test('the strip has seven bars, the biggest day is found, future days are not counted', () {
      final r = WeeklyReview.fromJson(review());
      final pts = dayPoints(r, _today);
      expect(pts.map((p) => p.label).join(), 'MTWTFSS');
      expect(pts[5].longLabel, 'Sat 17 Oct');
      expect(peakDay(pts), 5);
      final live = WeeklyReview.fromJson(review(start: '2026-10-19', complete: false));
      final lp = dayPoints(live, _today);
      expect(lp.where((p) => p.future).length, 1, reason: 'only Sunday 25 Oct is still to come');
      expect(lp.last.future, isTrue);
      final quiet = dayPoints(WeeklyReview.fromJson(review(quiet: true)), _today);
      expect(peakDay(quiet), isNull);
    });

    test('the change against the week before says which way it went', () {
      WeekTotals t(int spent, int prev, double? pct) =>
          WeekTotals(spent: spent, income: 0, net: 0, previousSpent: prev, changeAmount: spent - prev, changePercent: pct);
      final down = WeekChange.of(t(800, 1000, -20));
      expect((down.trend, down.amount, down.percent), (Trend.down, 200, 20));
      final up = WeekChange.of(t(1500, 1000, 50));
      expect((up.trend, up.amount, up.percent), (Trend.up, 500, 50));
      expect(WeekChange.of(t(1000, 1000, 0)).trend, Trend.same);
      expect(WeekChange.of(t(1000, 0, null)).trend, Trend.none);
    });

    test('weekdays are listed Monday first with the server value, Sunday being 0', () {
      expect(reviewDays.first.value, 1);
      expect(reviewDays.last.value, 0);
      expect(reviewDays.map((d) => d.value).toSet(), {0, 1, 2, 3, 4, 5, 6});
      expect(reviewDayName(5), 'Friday');
      expect(reviewDayName(0), 'Sunday');
    });
  });

  group('API', () {
    test('get asks for the last completed week, or the week that holds a day', () async {
      final (rec, a) = api(serve());
      await a.get();
      expect(rec.calls.single.method, 'GET');
      expect(rec.calls.single.path, '/api/integrations/weekly-review');
      expect(rec.calls.single.query, '');
      await a.get(week: '2026-10-05');
      expect(rec.calls.last.query, 'week=2026-10-05');
    });

    test('saving settings sends only what changed, with the key it was given', () async {
      final (rec, a) = api(serve());
      final saved = await a.saveSettings(enabled: true, idempotencyKey: 'k1');
      expect(rec.calls.single.method, 'PATCH');
      expect(rec.calls.single.path, '/api/integrations/weekly-review/settings');
      expect(rec.calls.single.body, {'enabled': true});
      expect(rec.calls.single.key, 'k1');
      expect(saved.enabled, isTrue);
      await a.saveSettings(day: 5, idempotencyKey: 'k2');
      expect(rec.calls.last.body, {'day': 5});
    });

    test('a plain 404 means an older server', () async {
      final (_, a) = api((m, p, q) => (404, <String, Object?>{}));
      Object? err;
      try {
        await a.get();
      } catch (e) {
        err = e;
      }
      expect(err, isA<ApiException>());
      expect(isOldServer(err!), isTrue);
    });
  });

  group('realtime', () {
    test('a transactions event reloads an open review', () async {
      var loads = 0;
      final c = ProviderContainer(
        overrides: [
          weeklyReviewProvider.overrideWith((ref, week) async {
            loads++;
            return WeeklyReview.fromJson(review());
          }),
        ],
      );
      addTearDown(c.dispose);
      c.listen(weeklyReviewProvider(null), (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(loads, 1);
      final d = c.read(realtimeDispatcherProvider);
      d.request([Resource.transactions], delay: const Duration(milliseconds: 5));
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(loads, 2);
      d.request([Resource.goals], delay: const Duration(milliseconds: 5));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(loads, 2, reason: 'goals do not move a weekly review');
    });
  });

  group('screen', () {
    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('tells the week in ${b.name} at ${scale}x text without overflow', (tester) async {
          usePhone(tester, logical: const Size(360, 800));
          final (_, a) = api(serve());
          await tester.pumpWidget(screen(a, brightness: b, scale: scale));
          await tester.pumpAndSettle();
          expect(find.text('Weekly review'), findsWidgets);
          expect(find.text('12 to 18 Oct'), findsOneWidget);
          expect(find.text('You spent'), findsOneWidget);
          expect(find.text('₹9,950'), findsOneWidget);
          expect(find.textContaining('₹2,550 less than the week before'), findsOneWidget);
          expect(find.text('Day by day'), findsOneWidget);
          await tester.scrollUntilVisible(find.text('Weekly nudge off'), 400, scrollable: find.byType(Scrollable).first);
          for (final s in ['Where it went', 'Top places', 'Biggest expense', 'Budgets', 'Daily limit', '4 to review']) {
            expect(find.text(s), findsOneWidget, reason: s);
          }
          expect(find.text('Weekly nudge off'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('the highlights, no-spend days and budget words are written out', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final (_, a) = api(serve());
      await tester.pumpWidget(screen(a));
      await tester.pumpAndSettle();
      expect(find.text('Food was 40% of your spending.'), findsOneWidget);
      expect(find.text('1 no-spend day.'), findsOneWidget);
      expect(find.text('1 budget is over'), findsOneWidget);
      expect(find.text('This month so far, as of 24 Oct'), findsOneWidget);
      expect(find.text('Inside your daily limit on 5 of 7 days'), findsOneWidget);
      expect(find.text('Limit ₹2,000 a day, 2 days over'), findsOneWidget);
      expect(find.text('Amazon order'), findsOneWidget);
    });

    testWidgets('hidden balances show dots, not figures', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final (_, a) = api(serve());
      await tester.pumpWidget(screen(a, extra: [balanceHiddenProvider.overrideWith(_Hidden.new)]));
      await tester.pumpAndSettle();
      expect(find.text('₹9,950'), findsNothing);
      expect(find.text('₹2,890'), findsNothing);
      expect(find.text('••••'), findsWidgets);
    });

    testWidgets('a quiet week says so and drops the empty cards', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      final (_, a) = api(serve(data: (_) => review(quiet: true, unreviewed: 0)));
      await tester.pumpWidget(screen(a));
      await tester.pumpAndSettle();
      expect(find.text('A quiet week'), findsOneWidget);
      expect(find.text('Day by day'), findsNothing);
      expect(find.text('Where it went'), findsNothing);
      expect(find.text('Nothing is waiting in Review.'), findsOneWidget);
      expect(find.text('Weekly nudge off'), findsOneWidget);
    });

    testWidgets('a week in progress says so and cannot go forward', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      final (_, a) = api(serve(data: (_) => review(start: '2026-10-19', complete: false)));
      await tester.pumpWidget(screen(a));
      await tester.pumpAndSettle();
      expect(find.text('19 to 25 Oct'), findsOneWidget);
      expect(find.text('In progress, finished days only'), findsOneWidget);
      expect(find.text('Spent so far this week'), findsOneWidget);
      final next = tester.widget<IconButton>(find.ancestor(of: find.byTooltip('Next week'), matching: find.byType(IconButton)));
      expect(next.onPressed, isNull);
    });

    testWidgets('the arrows move a week at a time and ask the server for that week', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      final (rec, a) = api(serve(data: (q) => q.isEmpty ? review() : review(start: q.replaceFirst('week=', '')..toString())));
      await tester.pumpWidget(screen(a));
      await tester.pumpAndSettle();
      expect(find.text('12 to 18 Oct'), findsOneWidget);
      await tester.tap(find.byTooltip('Previous week'));
      await tester.pumpAndSettle();
      expect(rec.calls.last.query, 'week=2026-10-05');
      expect(find.text('5 to 11 Oct'), findsOneWidget);
      await tester.tap(find.byTooltip('Next week'));
      await tester.pumpAndSettle();
      expect(rec.calls.last.query, 'week=2026-10-12');
      expect(find.text('12 to 18 Oct'), findsOneWidget);
    });

    testWidgets('the content is still readable with animations removed', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      final (_, a) = api(serve());
      await tester.pumpWidget(screen(a, noAnimations: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('₹9,950'), findsOneWidget);
    });

    testWidgets('loading shows the shape of the page', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      final never = Completer<WeeklyReview>();
      await tester.pumpWidget(screen(api(serve()).$2, extra: [weeklyReviewProvider.overrideWith((ref, week) => never.future)]));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(WeeklySkeleton), findsOneWidget);
      expect(find.text('You spent'), findsNothing);
    });

    testWidgets('an error offers to try again, and an old server is told to update', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      var fail = true;
      final (_, a) = api((m, p, q) => fail ? (500, {'success': false, 'error': {'code': 'SERVER', 'message': 'boom'}, 'requestId': 'r'}) : (200, review()));
      await tester.pumpWidget(screen(a));
      await tester.pumpAndSettle();
      expect(find.byType(ErrorState), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('₹9,950'), findsOneWidget);

      final (_, old) = api((m, p, q) => (404, <String, Object?>{}));
      await tester.pumpWidget(screen(old));
      await tester.pumpAndSettle();
      expect(find.textContaining('Update the server'), findsOneWidget);
    });

    testWidgets('"to review" opens Review', (tester) async {
      usePhone(tester, logical: const Size(360, 2600));
      final (_, a) = api(serve());
      final router = GoRouter(
        initialLocation: '/screen',
        routes: [
          GoRoute(path: '/screen', builder: (_, _) => const WeeklyReviewScreen()),
          GoRoute(path: '/review', builder: (_, _) => const Scaffold(body: Text('the review inbox'))),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [...defaultOverrides(FakeNative()), weeklyReviewApiProvider.overrideWithValue(a), weeklyReviewTodayProvider.overrideWithValue(_today)],
          child: MaterialApp.router(theme: buildTheme(Brightness.light), routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('4 to review'));
      await tester.pumpAndSettle();
      expect(find.text('the review inbox'), findsOneWidget);
    });
  });

  group('settings sheet', () {
    Future<void> open(WidgetTester tester, WeeklyReviewApi a) async {
      usePhone(tester, logical: const Size(360, 800));
      await tester.pumpWidget(screen(a));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Weekly nudge settings'));
      await tester.pumpAndSettle();
    }

    testWidgets('turning it on and choosing Friday saves both with one key and says so', (tester) async {
      final (rec, a) = api(serve(settings: (200, {'enabled': true, 'day': 5})));
      await open(tester, a);
      expect(find.text('Weekly nudge'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('weekly-switch')));
      await tester.pump();
      await tester.tap(find.text('Fri'));
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      final patch = rec.calls.where((c) => c.method == 'PATCH').single;
      expect(patch.body, {'enabled': true, 'day': 5});
      expect(patch.key, isNotNull);
      expect(find.text('Weekly nudge on, Fridays'), findsOneWidget);
    });

    testWidgets('Save waits for a change, and Cancel sends nothing', (tester) async {
      final (rec, a) = api(serve());
      await open(tester, a);
      final save = tester.widget<FilledButton>(find.ancestor(of: find.text('Save'), matching: find.byType(FilledButton)));
      expect(save.onPressed, isNull);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(rec.calls.where((c) => c.method == 'PATCH'), isEmpty);
      expect(find.text('Weekly nudge'), findsNothing);
    });

    testWidgets('an older server is told to update, and the sheet stays open', (tester) async {
      final (rec, a) = api((m, p, q) => m == 'GET' ? (200, review()) : (404, <String, Object?>{}));
      await open(tester, a);
      await tester.tap(find.byKey(const ValueKey('weekly-switch')));
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Update the server'), findsOneWidget);
      expect(find.text('Weekly nudge'), findsOneWidget);
      expect(rec.calls.where((c) => c.method == 'PATCH'), hasLength(1));
    });
  });

  group('Plan tile', () {
    testWidgets('shows last week\'s spend and which way it moved', (tester) async {
      usePhone(tester, logical: const Size(360, 2400));
      final (_, a) = api(serve());
      await tester.pumpWidget(screen(a, child: const PlanScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Weekly review'), findsOneWidget);
      expect(find.text('down 20%'), findsOneWidget);
      expect(find.text('₹9,950'), findsWidgets);
    });

    test('the Plan entry opens the screen', () {
      final e = planGroups.expand((g) => g.entries).firstWhere((e) => e.section == PlanSection.weeklyReview);
      expect(e.route, '/plan/weekly-review');
      expect(e.ready, isTrue);
    });
  });

  group('alerts', () {
    test('a system alert marked weekly_review is the weekly kind', () {
      final n = AppNotification.fromJson({
        '_id': 'n1',
        'type': 'system',
        'title': 'Your week',
        'body': 'You spent less.',
        'isRead': false,
        'createdAt': DateTime.now().toIso8601String(),
        'meta': {'kind': 'weekly_review', 'weekStart': '2026-10-12'},
      });
      expect(n.kind, NotificationKind.weekly);
      expect(n.metaKind, 'weekly_review');
      expect(n.withRead(true).kind, NotificationKind.weekly);
      final plain = AppNotification.fromJson({'_id': 'n2', 'type': 'system', 'title': 'Hello', 'createdAt': DateTime.now().toIso8601String()});
      expect(plain.kind, NotificationKind.system);
      expect(plain.metaKind, isNull);
    });
  });

  test('icons used are real', () {
    expect(LucideIcons.calendarRange, isNotNull);
  });
}
