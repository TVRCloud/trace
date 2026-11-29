import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/spend_limit.dart';
import 'package:trace_money/core/streak.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/features/home/spend_limit_card.dart';
import 'package:trace_money/features/home/spend_limit_sheet.dart';
import 'package:trace_money/features/home/streak_widgets.dart';
import 'package:trace_money/shared/haptics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_native.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'helpers/harness.dart';
import 'spend_limit_test.dart' show homeWith, limitJson;

// Saturday 24 Oct 2026, midday.
final _now = DateTime(2026, 10, 24, 12);
DateTime _back(int days, [int hour = 12]) => DateTime(2026, 10, 24 - days, hour);

LedgerTransaction _spend(int daysBack, int paise, {String category = 'food', String type = 'expense'}) => LedgerTransaction(
  id: 't$daysBack$paise$category',
  account: 'a',
  type: type,
  amount: paise,
  category: category,
  date: _back(daysBack),
);

Streak _streak(
  List<LedgerTransaction> txns, {
  int? limit = 100000,
  bool paused = false,
  DateTime? from,
  Set<String> excluded = const {},
}) => computeStreak(txns, today: _now, from: from ?? DateTime(2026, 10, 10), dailyLimit: limit, paused: paused, excluded: excluded);

class _NoAuth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => null;
}

class _Saves extends ReviewApi {
  _Saves() : super(auth: _NoAuth());
  final saved = <Map<String, Object?>>[];
  @override
  Future<Map<String, dynamic>> saveSpendLimit(Map<String, Object?> changes, {String? idempotencyKey}) async {
    saved.add(changes);
    return limitJson();
  }
}

SpendLimit _limit({bool paused = false, int spent = 40000}) => SpendLimit.fromJson(limitJson(spent: spent, paused: paused));

void main() {
  setUp(() => Haptics.onPlay = (_) {});
  tearDown(() => Haptics.onPlay = null);

  group('computeStreak', () {
    test('counts the days in a row up to today, today included while it is kept', () {
      // Broken 3 days ago; yesterday, the day before and today are fine.
      final s = _streak([_spend(3, 250000), _spend(1, 50000)]);
      expect(s.current, 3, reason: '2 days ago, yesterday and today');
      expect(s.mode, StreakMode.underLimit);
    });

    test('a day exactly at the limit is kept, one paisa over is not', () {
      expect(_streak([_spend(0, 100000)]).current > 0, isTrue);
      expect(_streak([_spend(0, 100001)]).current, 0, reason: 'today is over, the run ends now');
    });

    test('going over today ends the run, going over earlier only cuts it there', () {
      final yesterdayOver = _streak([_spend(1, 200000)]);
      expect(yesterdayOver.current, 1, reason: 'only today');
      final todayOver = _streak([_spend(0, 200000)]);
      expect(todayOver.current, 0);
      expect(todayOver.best, greaterThan(0), reason: 'the run before is still the best');
    });

    test('best is the longest run in the window', () {
      // 1 Sep to 24 Oct is 54 days. Break on days 10 and 30 back.
      final s = _streak([_spend(10, 500000), _spend(30, 500000)], from: DateTime(2026, 9, 1));
      expect(s.current, 10, reason: '9..0 back');
      expect(s.best, 23, reason: '53..31 back (1 to 23 Sep) is the longest run');
    });

    test('no daily limit: only a day with no spending counts', () {
      final s = _streak([_spend(2, 100)], limit: null);
      expect(s.mode, StreakMode.noSpend);
      expect(s.current, 2, reason: 'yesterday and today');
      expect(_streak([_spend(0, 1)], limit: null).current, 0);
    });

    test('income and transfers do not break a streak', () {
      final s = _streak([_spend(1, 900000, type: 'income'), _spend(0, 900000, type: 'transfer')]);
      expect(s.days.last.spent, 0);
      expect(s.current, greaterThan(1));
    });

    test('categories the limit leaves out are not counted', () {
      final txns = [_spend(1, 900000, category: 'Rent')];
      expect(_streak(txns).current, 1, reason: 'rent broke it');
      expect(_streak(txns, excluded: {'rent'}).current, 15, reason: 'rent is excluded, case does not matter: every day since 10 Oct');
    });

    test('days before there is any history are not counted', () {
      final s = _streak(const [], from: _now);
      expect(s.current, 1, reason: 'only today exists');
      expect(s.days.where((d) => d.counted).length, 1);
      expect(s.hasHistory, isTrue);
      expect(s.days.first.counted, isFalse);
    });

    test('paused: today is left out, so a trip neither extends nor ends the run', () {
      final txns = [_spend(0, 900000), _spend(3, 500000)];
      final live = _streak(txns);
      final held = _streak(txns, paused: true);
      expect(live.current, 0);
      expect(held.current, 2, reason: '2 days ago and yesterday');
      expect(held.frozen, isTrue);
    });

    test('several expenses on one local day add up', () {
      final s = _streak([_spend(0, 60000), _spend(0, 50000)]);
      expect(s.current, 0, reason: '1,100 is over the 1,000 limit');
    });

    test('the calendar is five weeks ending today, oldest first', () {
      final s = _streak([_spend(4, 500000)], from: DateTime(2026, 9, 1));
      expect(s.days, hasLength(streakCalendarDays));
      expect(s.days.last.today, isTrue);
      expect(s.days.last.day, DateTime(2026, 10, 24));
      expect(s.days.first.day, DateTime(2026, 9, 20));
      expect(s.brokenInCalendar, 1);
      expect(s.keptInCalendar, 34);
    });

    test('milestones: next, reached and progress toward the next', () {
      final s = _streak([_spend(9, 500000)]); // run of 9
      expect(s.current, 9);
      expect(s.reachedMilestone, 7);
      expect(s.nextMilestone, 14);
      expect(s.progressToNext, closeTo((9 - 7) / (14 - 7), 1e-9));
      final zero = _streak([_spend(0, 500000)]);
      expect(zero.reachedMilestone, 0);
      expect(zero.nextMilestone, 7);
      expect(zero.progressToNext, 0);
      final long = computeStreak(const [], today: _now, from: DateTime(2026, 6, 1), dailyLimit: 1);
      expect(long.reachedMilestone, 90);
      expect(long.nextMilestone, isNull);
      expect(long.progressToNext, 1);
    });

    test('a DST-sized hour on the day boundary does not move a day', () {
      final s = _streak([
        LedgerTransaction(id: 'late', account: 'a', type: 'expense', amount: 500000, date: DateTime(2026, 10, 23, 23, 59)),
        LedgerTransaction(id: 'early', account: 'a', type: 'expense', amount: 500000, date: DateTime(2026, 10, 24, 0, 1)),
      ]);
      expect(s.days.last.spent, 500000);
      expect(s.days[s.days.length - 2].spent, 500000);
    });
  });

  group('streakProvider', () {
    ProviderContainer container({
      required HomeData home,
      required List<LedgerTransaction> txns,
      Map<String, Object> prefs = const {},
      SharedPreferences? sp,
    }) {
      final c = ProviderContainer(
        overrides: [
          homeFetcherProvider.overrideWithValue(() async => home),
          transactionFetcherProvider.overrideWithValue(({required skip, required limit, type, accountId, search, category, dateFrom, dateTo}) async {
            final page = txns.skip(skip).take(limit).toList();
            return TransactionPage(data: page, total: txns.length, skip: skip, limit: limit);
          }),
          streakClockProvider.overrideWithValue(() => _now),
          if (sp != null) prefsProvider.overrideWithValue(sp),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('is null without a spend limit', () async {
      final c = container(home: homeWith(null), txns: const []);
      await c.read(homeProvider.future);
      expect(await c.read(streakProvider.future), isNull);
    });

    test('is built from the expenses the server returns, from the oldest one', () async {
      final c = container(home: homeWith(limitJson()), txns: [_spend(12, 500000), _spend(2, 900000)]);
      await c.read(homeProvider.future);
      final s = (await c.read(streakProvider.future))!;
      expect(s.current, 2, reason: 'yesterday and today');
      expect(s.best, 9, reason: '11..3 back, the days between the two overspends');
    });

    test('a new account does not start with a long streak', () async {
      final c = container(home: homeWith(limitJson()), txns: const []);
      await c.read(homeProvider.future);
      final s = (await c.read(streakProvider.future))!;
      expect(s.current, 1, reason: 'today is the first day there is history');
    });

    test('remembers the best run and the first day it saw', () async {
      SharedPreferences.setMockInitialValues({'pref.streakBest.v1': 40});
      final sp = await SharedPreferences.getInstance();
      final c = container(home: homeWith(limitJson()), txns: [_spend(5, 500000)], sp: sp);
      await c.read(homeProvider.future);
      final s = (await c.read(streakProvider.future))!;
      expect(s.best, 40, reason: 'the stored best is higher than anything in the window');
      expect(sp.getString('pref.streakSince.v1'), isNotNull);
    });

    test('paused limit holds the streak', () async {
      final c = container(home: homeWith(limitJson(paused: true)), txns: [_spend(0, 900000), _spend(4, 500000)]);
      await c.read(homeProvider.future);
      final s = (await c.read(streakProvider.future))!;
      expect(s.frozen, isTrue);
      expect(s.current, 3);
    });

    test('pages through many expenses and only trusts what it loaded', () async {
      // 600 small expenses: more than the five pages of 100 it will read, newest first.
      final txns = [for (var i = 0; i < 600; i++) LedgerTransaction(id: 'e$i', account: 'a', type: 'expense', amount: 1, date: _back(i ~/ 20, 10 + i % 10))];
      final c = container(home: homeWith(limitJson()), txns: txns);
      await c.read(homeProvider.future);
      final s = (await c.read(streakProvider.future))!;
      expect(s.days.last.spent, greaterThan(0));
      expect(s.hasHistory, isTrue);
    });
  });

  group('the card', () {
    Widget card(Brightness b, SpendLimit? l, Streak? s, {double scale = 1, VoidCallback? onTap, VoidCallback? onStreak}) => harness(
      screen: Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [SpendLimitCard(limit: l, hidden: false, onTap: onTap ?? () {}, streak: s, onStreakTap: onStreak)],
        ),
      ),
      brightness: b,
      textScale: scale,
      native: FakeNative(),
    );

    testWidgets('shows the run and the best, and tapping it opens the streak, not the limit', (tester) async {
      usePhone(tester);
      var limit = 0;
      var streak = 0;
      await tester.pumpWidget(card(Brightness.light, _limit(), _streak([_spend(7, 500000)]), onTap: () => limit++, onStreak: () => streak++));
      await tester.pumpAndSettle();
      expect(find.text('7 days in a row'), findsOneWidget);
      expect(find.text('Best 7'), findsOneWidget);
      await tester.tap(find.text('7 days in a row'));
      await tester.pump();
      expect(streak, 1);
      expect(limit, 0);
      await tester.tap(find.text('Today'));
      await tester.pump();
      expect(limit, 1);
    });

    testWidgets('an empty streak says how to start one', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(card(Brightness.light, _limit(spent: 130000), _streak([_spend(0, 500000)]), onStreak: () {}));
      await tester.pumpAndSettle();
      expect(find.text('No streak yet'), findsOneWidget);
      expect(find.text('Stay within your limit today'), findsOneWidget);
    });

    testWidgets('no streak, no line', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(card(Brightness.light, _limit(), null));
      await tester.pumpAndSettle();
      expect(find.byType(StreakStrip), findsNothing);
    });

    testWidgets('paused: says when it is back and that the streak is held', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(card(Brightness.light, _limit(paused: true), _streak([_spend(3, 500000)], paused: true)));
      await tester.pumpAndSettle();
      expect(find.text('Spend limit paused'), findsOneWidget);
      expect(find.textContaining('Back on Fri 30 Oct'), findsOneWidget);
      expect(find.textContaining('streak held at 2'), findsOneWidget);
    });

    testWidgets('the whole card is read once, with the streak in it', (tester) async {
      usePhone(tester);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(card(Brightness.light, _limit(), _streak([_spend(7, 500000)]), onStreak: () {}));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('Streak: 7 days under your daily limit. Best 7')), findsOneWidget);
      handle.dispose();
    });

    for (final b in Brightness.values) {
      testWidgets('fits at 200% text in ${b.name}', (tester) async {
        usePhone(tester);
        await tester.pumpWidget(card(b, _limit(), _streak([_spend(7, 500000)]), scale: 2, onStreak: () {}));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a milestone plays one burst and one haptic, then never again', (tester) async {
      usePhone(tester);
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      final played = <String>[];
      Haptics.onPlay = played.add;
      Widget app() => harness(
        screen: Scaffold(
          body: ListView(children: [SpendLimitCard(limit: _limit(), hidden: false, onTap: () {}, streak: _streak([_spend(7, 500000)]), onStreakTap: () {})]),
        ),
        brightness: Brightness.light,
        native: FakeNative(),
        extra: [prefsProvider.overrideWithValue(sp)],
      );
      await tester.pumpWidget(app());
      await tester.pump(const Duration(milliseconds: 100));
      expect(played, ['success']);
      expect(sp.getInt('pref.streakCelebrated.v1'), 7);
      await tester.pump(const Duration(seconds: 3));
      played.clear();
      await tester.pumpWidget(Container());
      await tester.pumpWidget(app());
      await tester.pump(const Duration(milliseconds: 100));
      expect(played, isEmpty, reason: 'milestone 7 was already celebrated');
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('no burst while paused or below the first milestone', (tester) async {
      usePhone(tester);
      final played = <String>[];
      Haptics.onPlay = played.add;
      await tester.pumpWidget(card(Brightness.light, _limit(), _streak([_spend(3, 500000)]), onStreak: () {}));
      await tester.pump(const Duration(milliseconds: 200));
      expect(played, isEmpty);
    });

    testWidgets('animations removed: the capsules and the burst are skipped', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: ListView(children: [SpendLimitCard(limit: _limit(), hidden: false, onTap: () {}, streak: _streak([_spend(7, 500000)]), onStreakTap: () {})])),
          brightness: Brightness.light,
          disableAnimations: true,
          native: FakeNative(),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('7 days in a row'), findsOneWidget);
    });
  });

  group('the streak sheet', () {
    Widget sheet(Streak s, {Brightness b = Brightness.light, double scale = 1}) =>
        harness(screen: Scaffold(body: StreakSheet(streak: s)), brightness: b, textScale: scale, native: FakeNative());

    testWidgets('shows the run, the next milestone and the rule', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      await tester.pumpWidget(sheet(_streak([_spend(9, 500000)])));
      await tester.pumpAndSettle();
      expect(find.text('9'), findsOneWidget);
      expect(find.text('days'), findsOneWidget);
      expect(find.text('under your daily limit'), findsOneWidget);
      expect(find.textContaining('Best 9 days · 5 more to reach 14'), findsOneWidget);
      expect(find.textContaining('spend no more than your daily limit'), findsOneWidget);
    });

    testWidgets('with no daily limit it counts no-spend days and says so', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      await tester.pumpWidget(sheet(_streak([_spend(2, 100)], limit: null)));
      await tester.pumpAndSettle();
      expect(find.text('with no spending'), findsOneWidget);
      expect(find.textContaining('Set a daily limit to count days under it'), findsOneWidget);
    });

    testWidgets('an empty streak invites you to start one', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      await tester.pumpWidget(sheet(_streak([_spend(0, 500000)])));
      await tester.pumpAndSettle();
      expect(find.text('Stay within your limit today to start one'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
    });

    testWidgets('paused says the streak is held', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      await tester.pumpWidget(sheet(_streak([_spend(0, 900000), _spend(4, 500000)], paused: true)));
      await tester.pumpAndSettle();
      expect(find.textContaining('Held while your limit is paused'), findsOneWidget);
    });

    testWidgets('the calendar is described once, in words', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(sheet(_streak([_spend(4, 500000)], from: DateTime(2026, 9, 1))));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp(r'Last five weeks, 20 Sep to 24 Oct: 34 days kept, 1 over')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('tapping the ring plays a haptic and a burst', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      final played = <String>[];
      Haptics.onPlay = played.add;
      await tester.pumpWidget(sheet(_streak([_spend(9, 500000)])));
      await tester.pumpAndSettle();
      await tester.tap(find.text('9'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(played, ['success']);
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    });

    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('fits in ${b.name} at ${scale}x text', (tester) async {
          usePhone(tester, logical: const Size(360, 900));
          await tester.pumpWidget(sheet(_streak([_spend(9, 500000)]), b: b, scale: scale));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('pausing the limit', () {
    Future<_Saves> open(WidgetTester tester, SpendLimit? current, {double scale = 1}) async {
      usePhone(tester, logical: const Size(400, 1500));
      final api = _Saves();
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: SpendLimitSheet(current: current, suggestions: const ['Food'])),
          brightness: Brightness.light,
          textScale: scale,
          native: FakeNative(),
          extra: [reviewApiProvider.overrideWithValue(api), streakClockProvider.overrideWithValue(() => DateTime.now())],
        ),
      );
      await tester.pumpAndSettle();
      return api;
    }

    DateTime midnightIn(int days) {
      final n = DateTime.now();
      return DateTime(n.year, n.month, n.day + days);
    }

    testWidgets('3 days sends the limit back on at local midnight three days on', (tester) async {
      final api = await open(tester, _limit());
      await tester.tap(find.text('3 days'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Back on'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(api.saved, [
        {'pausedUntil': midnightIn(3).toUtc().toIso8601String()},
      ]);
    });

    testWidgets('1 day pauses through today only', (tester) async {
      final api = await open(tester, _limit());
      await tester.tap(find.text('1 day'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(api.saved.single['pausedUntil'], midnightIn(1).toUtc().toIso8601String());
    });

    testWidgets('tapping the chosen chip again takes the pause back, so nothing is sent', (tester) async {
      final api = await open(tester, _limit());
      await tester.tap(find.text('1 day'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1 day'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Back on'), findsNothing);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(api.saved, isEmpty, reason: 'nothing changed');
    });

    testWidgets('a paused limit shows when it is back, and Resume sends null', (tester) async {
      final api = await open(tester, _limit(paused: true));
      expect(find.text('Paused'), findsOneWidget);
      expect(find.text('Back on Fri 30 Oct'), findsOneWidget);
      await tester.tap(find.text('Resume'));
      await tester.pumpAndSettle();
      expect(find.text('Paused'), findsNothing);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(api.saved, [
        {'pausedUntil': null},
      ]);
    });

    testWidgets('picking a date pauses through the end of that day', (tester) async {
      final api = await open(tester, _limit());
      await tester.tap(find.text('Pick a date'));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Until'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      // The picker opens on tomorrow, so OK pauses through tomorrow.
      expect(api.saved.single['pausedUntil'], midnightIn(2).toUtc().toIso8601String());
    });

    testWidgets('cancelling the date picker changes nothing', (tester) async {
      final api = await open(tester, _limit());
      await tester.tap(find.text('Pick a date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(find.text('Pick a date'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(api.saved, isEmpty);
    });

    testWidgets('the pause section fits at 200% text', (tester) async {
      await open(tester, _limit(paused: true), scale: 2);
      expect(tester.takeException(), isNull);
    });
  });

  group('on Home and in Settings', () {
    Future<void> pumpHome(WidgetTester tester, {List<Override> extra = const [], double scale = 1}) async {
      usePhone(tester, logical: const Size(360, 1000));
      await tester.pumpWidget(
        harness(screen: const HomeScreen(), brightness: Brightness.light, textScale: scale, native: FakeNative(), home: homeWith(limitJson()), extra: extra),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Home shows the streak line under the limit', (tester) async {
      await pumpHome(tester, extra: [streakProvider.overrideWith((ref) async => _streak([_spend(3, 500000)]))]);
      expect(find.text('3 days in a row'), findsOneWidget);
    });

    testWidgets('turning the setting off removes it', (tester) async {
      SharedPreferences.setMockInitialValues({'pref.streakVisible.v1': false});
      final sp = await SharedPreferences.getInstance();
      await pumpHome(tester, extra: [prefsProvider.overrideWithValue(sp), streakProvider.overrideWith((ref) async => _streak([_spend(3, 500000)]))]);
      expect(find.text('3 days in a row'), findsNothing);
      expect(find.text('₹600 left'), findsOneWidget);
    });

    testWidgets('a streak that fails to load leaves the card alone', (tester) async {
      await pumpHome(tester, extra: [streakProvider.overrideWith((ref) async => throw StateError('boom'))]);
      expect(find.text('₹600 left'), findsOneWidget);
      expect(find.byType(StreakStrip), findsNothing);
    });

    testWidgets('tapping the streak line opens the streak sheet', (tester) async {
      await pumpHome(tester, extra: [streakProvider.overrideWith((ref) async => _streak([_spend(9, 500000)]))]);
      await tester.tap(find.text('9 days in a row'));
      await tester.pumpAndSettle();
      expect(find.byType(StreakSheet), findsOneWidget);
    });

    testWidgets('the limit sheet has a Streak row that opens the same sheet', (tester) async {
      usePhone(tester, logical: const Size(400, 1500));
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: SpendLimitSheet(current: _limit(), suggestions: const [])),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [streakProvider.overrideWith((ref) async => _streak([_spend(9, 500000)]))],
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('9 days in a row, best 9'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('9 days in a row, best 9'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Streak'), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Streak'));
      await tester.pumpAndSettle();
      expect(find.byType(StreakSheet), findsOneWidget);
    });

    test('the setting defaults on and remembers off', () async {
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(sp)]);
      addTearDown(c.dispose);
      expect(c.read(streakVisibleProvider), isTrue);
      c.read(streakVisibleProvider.notifier).set(false);
      expect(sp.getBool('pref.streakVisible.v1'), isFalse);
    });
  });
}
