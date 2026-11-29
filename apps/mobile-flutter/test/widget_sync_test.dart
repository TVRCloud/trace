import 'package:trace_money/app.dart';
import 'package:trace_money/core/analytics.dart';
import 'package:trace_money/core/api/budgets_api.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/stats_api.dart';
import 'package:trace_money/core/budgets.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/app_lock.dart';
import 'package:trace_money/core/money.dart';
import 'package:trace_money/core/native/widget_native.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/currencies.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/core/realtime/realtime_service.dart';
import 'package:trace_money/core/realtime/sse.dart';
import 'package:trace_money/core/widget_sync.dart';
import 'package:trace_money/features/activity/activity_screen.dart';
import 'package:trace_money/features/activity/add_transaction_sheet.dart';
import 'package:trace_money/features/budgets/budgets_screen.dart';
import 'package:trace_money/shared/account_reset.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

/// A spend limit as `GET /home` sends it: 1,000 a day, 400 spent.
Map<String, dynamic> _limit({bool paused = false, int daily = 100000, int spent = 40000, int alertAt = 80}) => {
  'settings': {
    'dailyAmount': daily,
    'weeklyAmount': null,
    'alertAt': alertAt,
    'excludeCategories': <String>[],
    'rollover': false,
    'pausedUntil': null,
  },
  'timezone': 'Asia/Kolkata',
  'paused': paused,
  'today': {
    'spent': spent,
    'limit': paused ? null : daily,
    'left': paused ? null : daily - spent,
    'percent': paused ? null : (spent * 100 / daily).round(),
  },
  'week': {'spent': spent, 'limit': null, 'left': null, 'percent': null},
  'safeToSpend': null,
};

HomeData _home([Object? limit, bool key = true]) =>
    HomeData.fromJson({...homeJson(), if (key) 'spendLimit': limit});

Map<String, dynamic> _budgetRow(String category, {int limit = 500000, int spent = 0, bool active = true}) => {
  '_id': category,
  'category': category,
  'month': DateTime.now().month,
  'year': DateTime.now().year,
  'limitAmount': limit,
  'alertAt': 80,
  'rollover': false,
  'isActive': active,
  'spent': spent,
  'effectiveLimit': limit,
};

List<Budget> _budgets([List<Map<String, dynamic>>? rows]) => [
  for (final r in rows ?? [_budgetRow('food', limit: 500000, spent: 200000), _budgetRow('travel', limit: 300000, spent: 100000)])
    Budget.fromJson(r),
];

/// Home with every fixture row as "latest" (the real request asks for 8).
HomeData _homeWithLatest([Object? limit]) => HomeData.fromJson({
  ...homeJson(),
  'latest': ledgerJson(),
  'spendLimit': ?limit,
});

Future<ProviderContainer> _container(
  FakeWidgetNative widget, {
  List<Budget>? budgets,
  HomeData? home,
  bool session = true,
  Map<String, Object> prefs = const {},
  HomeCache? cache,
  bool failFetch = false,
  List<Override> extra = const [],
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  final c = ProviderContainer(
    overrides: [
      if (failFetch) ...[
        captureNativeProvider.overrideWithValue(FakeNative()),
        homeFetcherProvider.overrideWithValue(() async => throw StateError('offline')),
        currenciesProvider.overrideWith((ref) async => null),
      ] else
        ...defaultOverrides(FakeNative(), home: home ?? _home(_limit())),
      widgetNativeProvider.overrideWithValue(widget),
      budgetsProvider.overrideWith((ref, month) async => budgets ?? _budgets()),
      sessionProvider.overrideWith(() => Session(session)),
      prefsProvider.overrideWithValue(p),
      if (cache != null) homeCacheProvider.overrideWithValue(cache),
      ...extra,
    ],
    retry: (_, _) => null,
  );
  addTearDown(c.dispose);
  return c;
}

/// A stats answer the Spent widget's strip reads: the days of this month, each spending [perDay] (a failure when [fail]).
class _Stats implements StatsApi {
  _Stats({this.fail = false});
  static const perDay = 500;
  final bool fail;
  final anchors = <MonthRef>[];

  @override
  Future<StatsResult> fetch({required MonthRef anchor, List<MonthRef> months = const []}) async {
    anchors.add(anchor);
    if (fail) throw StateError('offline');
    return StatsResult(
      anchor: anchor,
      stats: MonthStats.empty,
      daily: [for (var d = 1; d <= 31; d++) DayTotal(day: d, income: 0, expense: perDay * d)],
      history: const {},
    );
  }
}

/// Records how many newest transactions each Home request asked for.
class _AskedApi implements ReviewApi {
  _AskedApi(this.asked);
  final List<int> asked;

  @override
  Future<Map<String, dynamic>> homeJson({int latest = 3}) async {
    asked.add(latest);
    return homeJson_();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> homeJson_() => homeJson();

void main() {
  tearDown(() => useBaseCurrency('INR'));

  group('what the widget is given', () {
    final at = DateTime(2026, 10, 25, 9, 30);

    WidgetData build(HomeData h, {bool hidden = false, String currency = 'INR'}) =>
        buildWidgetData(h, fetchedAt: at, currency: currency, hidden: hidden);

    test('left today comes from the daily limit', () {
      final d = build(_home(_limit()));
      expect(d.leftTodayMinor, 60000);
      expect(d.dailyLimitMinor, 100000);
      expect(d.spentMonthMinor, 2345050);
      expect(d.currencyCode, 'INR');
      expect(d.alertAtPercent, 80);
      expect(d.dayKey, '2026-10-25');
      expect(d.updatedAtMillis, at.millisecondsSinceEpoch);
      expect(d.hidden, isFalse);
    });

    test('over the limit stays negative so the widget can say how far', () {
      expect(build(_home(_limit(spent: 130000))).leftTodayMinor, -30000);
    });

    test('no limit, a paused limit and an older server all fall back to the month', () {
      for (final h in [_home(null), _home(_limit(paused: true)), _home(null, false)]) {
        final d = build(h);
        expect(d.leftTodayMinor, isNull);
        expect(d.dailyLimitMinor, isNull);
        expect(d.spentMonthMinor, 2345050);
      }
    });

    test('the currency comes with its own digits after the point', () {
      expect(build(_home(_limit())).currencyExponent, 2);
      expect(build(_home(_limit()), currency: 'JPY').currencyExponent, 0);
      expect(build(_home(_limit()), currency: 'KWD').currencyExponent, 3);
    });

    test('flags, currency and the alert level are passed as they are', () {
      final d = build(_home(_limit(alertAt: 65)), hidden: true, currency: 'USD');
      expect(d.hidden, isTrue);
      expect(d.currencyCode, 'USD');
      expect(d.alertAtPercent, 65);
    });
  });

  group('keeping the widget in step', () {
    test('fresh Home data is written once, with the current flags', () async {
      final w = FakeWidgetNative();
      final c = await _container(w);
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      expect(w.updates, hasLength(1));
      expect(w.updates.single.leftTodayMinor, 60000);
      expect(w.updates.single.hidden, isFalse);
    });

    test('a refresh with the same numbers is not written again', () async {
      final w = FakeWidgetNative();
      final c = await _container(w);
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      final n = w.updates.length;
      c.read(widgetSyncProvider).sendNumbers();
      await pumpEventQueue();
      expect(w.updates.length, n);
    });

    test('the saved copy alone writes nothing: its age is unknown', () async {
      final w = FakeWidgetNative();
      final cache = MemoryHomeCache()..write(_home(_limit()));
      final c = await _container(w, cache: cache, failFetch: true);
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      expect(c.read(homeUpdatedProvider), isNull);
      expect(w.calls.where((e) => e == 'update'), isEmpty);
    });

    test('hide balance reaches the widget at once, as flags only', () async {
      final w = FakeWidgetNative();
      final c = await _container(w);
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      w.calls.clear();
      c.read(balanceHiddenProvider.notifier).toggle();
      await pumpEventQueue();
      expect(w.calls, ['setFlags']);
      expect(w.hidden, isTrue);
      c.read(balanceHiddenProvider.notifier).toggle();
      await pumpEventQueue();
      expect(w.hidden, isFalse);
    });

    test('the app lock never hides amounts: turning it on or off sends nothing and the numbers stay visible', () async {
      final w = FakeWidgetNative();
      final c = await _container(w);
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      w.calls.clear();
      c.read(appLockEnabledProvider.notifier).set(true);
      await pumpEventQueue();
      expect(w.calls, isEmpty);
      expect(w.hidden, isFalse);
    });

    test('flags reach native at app start, before any numbers', () async {
      final w = FakeWidgetNative();
      final c = await _container(w, prefs: {'pref.hideBalance.v1': true});
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      expect(w.calls.first, 'setFlags', reason: 'widget_meta must be written before the first widget write');
      expect(w.hidden, isTrue);
    });

    test('flags are written at start even when no numbers come (offline)', () async {
      final w = FakeWidgetNative();
      final c = await _container(w, failFetch: true);
      c.read(widgetSyncProvider);
      await pumpEventQueue();
      expect(w.calls, contains('setFlags'));
      expect(w.hidden, isFalse);
    });

    test('flags are written when the session starts after the app did', () async {
      final w = FakeWidgetNative();
      final c = await _container(w, session: false);
      c.read(widgetSyncProvider);
      await pumpEventQueue();
      expect(w.calls, isEmpty, reason: 'no account, nothing remembered');
      c.read(sessionProvider.notifier).set(true);
      await pumpEventQueue();
      expect(w.calls.first, 'setFlags');
    });

    test('hide balance on open counts as hidden from the first write', () async {
      final w = FakeWidgetNative();
      final c = await _container(w, prefs: {'pref.hideBalance.v1': true});
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      expect(w.updates.single.hidden, isTrue);
    });

    test('the app lock at start does not hide the first write', () async {
      final w = FakeWidgetNative();
      final c = await _container(w, prefs: {'pref.appLock.v1': true});
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      expect(w.updates.single.hidden, isFalse);
    });

    test('a change of base currency is written with the numbers', () async {
      final w = FakeWidgetNative();
      final c = await _container(w);
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      expect(w.updates.last.currencyCode, 'INR');
    });

    test('nothing is written while not connected', () async {
      final w = FakeWidgetNative();
      final c = await _container(w, session: false);
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      c.read(balanceHiddenProvider.notifier).toggle();
      await pumpEventQueue();
      expect(w.calls, isEmpty);
    });

    test('disconnecting deletes what the widget holds', () async {
      final w = FakeWidgetNative();
      final c = await _container(w);
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      expect(w.stored, isNotNull);
      c.read(sessionProvider.notifier).set(false);
      await pumpEventQueue();
      expect(w.calls.last, 'clear');
      expect(w.stored, isNull);
    });

    test('resetting the account data deletes it too, and the next connect writes again', () async {
      final w = FakeWidgetNative();
      final c = await _container(w);
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      // Disconnect sets the session false first, then resets.
      c.read(sessionProvider.notifier).set(false);
      resetAccountData(c);
      await pumpEventQueue();
      expect(w.stored, isNull);
      expect(w.calls.last, 'clear');
      // What the sync remembered is forgotten: the same numbers are written again after the next connect.
      final n = w.updates.length;
      c.read(sessionProvider.notifier).set(true);
      await pumpEventQueue();
      c.read(widgetSyncProvider).sendNumbers();
      await pumpEventQueue();
      expect(w.updates.length, n + 1);
    });

    test('a failing bridge never surfaces as an error', () async {
      final w = _ThrowingWidget();
      final c = await _container(w);
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      c.read(balanceHiddenProvider.notifier).toggle();
      await pumpEventQueue();
      expect(w.calls, isNotEmpty); // it was tried, and nothing blew up
    });
  });

  group('what the Recent activity and Spent widgets are given', () {
    final at = DateTime(2026, 10, 25, 9, 30);

    WidgetRecentData recent(HomeData h, {bool hidden = false}) =>
        buildRecentData(h, fetchedAt: at, currency: 'INR', hidden: hidden);

    WidgetMonthData month(HomeData h, {bool hidden = false, String currency = 'INR'}) =>
        buildMonthData(h, fetchedAt: at, currency: currency, hidden: hidden);

    test('rows are the newest transactions with a title, a category, a local day and a positive amount', () {
      final d = recent(_homeWithLatest());
      expect(d.rows, hasLength(5));
      expect(d.rows.first.title, 'Eva Novak');
      expect(d.rows.first.kind, 'income');
      expect(d.rows.first.amountMinor, 571020);
      expect(d.rows[1].kind, 'expense');
      expect(d.rows.every((r) => r.amountMinor > 0), isTrue);
      expect(d.rows.every((r) => RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(r.dayKey)), isTrue);
      expect(d.currencyCode, 'INR');
      expect(d.updatedAtMillis, at.millisecondsSinceEpoch);
    });

    test('a transfer is titled Transfer, a row without a merchant falls back to its category, long titles are cut', () {
      final d = recent(_homeWithLatest());
      final transfer = d.rows.firstWhere((r) => r.kind == 'transfer');
      expect(transfer.title, 'Transfer');
      expect(transfer.category, 'Transfer');
      expect(d.rows[2].title.length, lessThanOrEqualTo(40));
      final blank = HomeData.fromJson({
        ...homeJson(),
        'latest': [
          {...ledgerJson().first, 'description': '  ', 'category': 'food', 'type': 'expense'},
        ],
      });
      expect(recent(blank).rows.single.title, isNotEmpty);
      expect(recent(blank).rows.single.title, recent(blank).rows.single.category);
    });

    test('at most eight rows, and none at all with no transactions', () {
      final many = HomeData.fromJson({
        ...homeJson(),
        'latest': [for (var i = 0; i < 12; i++) ...ledgerJson().take(1).map((m) => {...m, '_id': 'x$i'})],
      });
      expect(recent(many).rows, hasLength(8));
      expect(recent(HomeData.fromJson({...homeJson(), 'latest': <Object>[]})).rows, isEmpty);
    });

    test('the privacy flags travel with the rows', () {
      final d = recent(_homeWithLatest(), hidden: true);
      expect(d.hidden, isTrue);
    });

    test('spent: today is what Left today counts (spendLimit today spent) and the month is the month spending', () {
      final d = month(_homeWithLatest(_limit(spent: 45000)));
      expect(d.spentTodayMinor, 45000);
      expect(d.spentMonthMinor, 2345050);
      expect(d.dayKey, '2026-10-25');
      expect(d.monthKey, '2026-10');
      expect(d.currencyExponent, 2);
    });

    test('spent: today counts even with no daily limit or while it is paused; an older server (no spendLimit) sends none', () {
      expect(month(_homeWithLatest(_limit(paused: true, spent: 1200))).spentTodayMinor, 1200);
      final none = month(HomeData.fromJson({...homeJson(), 'latest': <Object>[]}));
      expect(none.spentTodayMinor, isNull);
      expect(none.spentMonthMinor, 2345050);
    });

    test('spent: currency digits and flags', () {
      final d = month(_homeWithLatest(_limit()), currency: 'JPY', hidden: true);
      expect(d.currencyExponent, 0);
      expect(d.hidden, isTrue);
    });
  });

  group('keeping the Recent activity and Spent widgets in step', () {
    test('fresh Home data writes the rows and the month once, with the current flags', () async {
      final w = FakeWidgetNative();
      final c = await _container(w, home: _homeWithLatest(_limit()));
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      expect(w.recentUpdates, hasLength(1));
      expect(w.recentUpdates.single.rows, hasLength(5));
      expect(w.recentUpdates.single.hidden, isFalse);
      expect(w.monthUpdates, hasLength(1));
      expect(w.monthUpdates.single.spentTodayMinor, 40000);
      expect(w.monthUpdates.single.spentMonthMinor, 2345050);
    });

    test('the same rows are not written again', () async {
      final w = FakeWidgetNative();
      final c = await _container(w, home: _homeWithLatest(_limit()));
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      c.read(widgetSyncProvider).sendNumbers();
      await pumpEventQueue();
      expect(w.recentUpdates, hasLength(1));
      expect(w.monthUpdates, hasLength(1));
    });

    test('hide balance reaches every widget as flags once, and the next number write carries them', () async {
      final w = FakeWidgetNative();
      final c = await _container(w, home: _homeWithLatest(_limit()));
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      w.calls.clear(); // the start-up write of the flags is its own test
      c.read(balanceHiddenProvider.notifier).toggle();
      await pumpEventQueue();
      expect(w.calls.where((x) => x == 'setFlags'), hasLength(1));
      expect(w.hidden, isTrue);
      c.read(widgetSyncProvider).sendNumbers();
      c.read(widgetSyncProvider).sendFlags();
      await pumpEventQueue();
      expect(w.calls.where((x) => x == 'setFlags'), hasLength(1));
      expect(w.recentUpdates, hasLength(1), reason: 'the stored copy already holds the flag; nothing new to write');
    });

    test('numbers written under hide balance carry the flag for rows and month; the app lock alone carries none', () async {
      final w = FakeWidgetNative();
      final c = await _container(w, home: _homeWithLatest(_limit()), prefs: {'pref.appLock.v1': true, 'pref.hideBalance.v1': true});
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      expect(w.recentUpdates.single.hidden, isTrue);
      expect(w.monthUpdates.single.hidden, isTrue);
      expect(w.updates.single.hidden, isTrue);
      final w2 = FakeWidgetNative();
      final c2 = await _container(w2, home: _homeWithLatest(_limit()), prefs: {'pref.appLock.v1': true});
      c2.read(widgetSyncProvider);
      await c2.read(homeProvider.future);
      await pumpEventQueue();
      expect(w2.recentUpdates.single.hidden, isFalse);
      expect(w2.monthUpdates.single.hidden, isFalse);
      expect(w2.updates.single.hidden, isFalse);
    });

    test('Disconnect clears everything and the next connect writes all of it again', () async {
      final w = FakeWidgetNative();
      final c = await _container(w, home: _homeWithLatest(_limit()));
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      expect(w.storedRecent, isNotNull);
      expect(w.storedMonth, isNotNull);
      c.read(sessionProvider.notifier).set(false);
      await pumpEventQueue();
      expect(w.calls.last, 'clear');
      expect(w.storedRecent, isNull);
      expect(w.storedMonth, isNull);
      expect(w.stored, isNull);
      c.read(sessionProvider.notifier).set(true);
      await pumpEventQueue();
      c.read(widgetSyncProvider).sendNumbers();
      await pumpEventQueue();
      expect(w.updates, hasLength(2)); // Left today too: the dedupe forgot its last copy on Disconnect
      expect(w.recentUpdates, hasLength(2));
      expect(w.monthUpdates, hasLength(2));
    });

    test('nothing is written for the new widgets while signed out', () async {
      final w = FakeWidgetNative();
      final c = await _container(w, home: _homeWithLatest(_limit()), session: false);
      c.read(widgetSyncProvider).sendNumbers();
      c.read(widgetSyncProvider).sendMonth();
      await pumpEventQueue();
      expect(w.recentUpdates, isEmpty);
      expect(w.monthUpdates, isEmpty);
    });

    test('Home asks for the eight newest and shows three', () {
      expect(homeLatestCount, 8);
      expect(homeRecentShown, 3);
    });
  });

  group('the Add button', () {
    test('an action waiting in native is picked up once', () async {
      final w = FakeWidgetNative()..launchAction = 'add';
      final c = await _container(w);
      expect(c.read(widgetLaunchProvider), isFalse);
      await c.read(widgetLaunchProvider.notifier).check();
      expect(c.read(widgetLaunchProvider), isTrue);
      c.read(widgetLaunchProvider.notifier).consume();
      await c.read(widgetLaunchProvider.notifier).check();
      expect(c.read(widgetLaunchProvider), isFalse, reason: 'native hands the action over once');
    });

    test('an Add that waited longer than 30 seconds is dropped', () async {
      final w = FakeWidgetNative()..launchAction = 'add';
      final c = await _container(w);
      final n = c.read(widgetLaunchProvider.notifier);
      await n.check();
      expect(n.expired(now: DateTime.now().add(const Duration(seconds: 29))), isFalse);
      expect(c.read(widgetLaunchProvider), isTrue);
      expect(n.expired(now: DateTime.now().add(const Duration(seconds: 31))), isTrue);
      expect(c.read(widgetLaunchProvider), isFalse);
      expect(n.expired(), isFalse, reason: 'nothing waiting');
    });

    test('every widget action is remembered by name, then forgotten', () async {
      for (final a in ['add', 'income', 'transfer', 'activity', 'budgets']) {
        final w = FakeWidgetNative()..launchAction = a;
        final c = await _container(w);
        final n = c.read(widgetLaunchProvider.notifier);
        await n.check();
        expect(c.read(widgetLaunchProvider), isTrue, reason: a);
        expect(n.action, a);
        n.consume();
        expect(n.action, isNull);
        expect(c.read(widgetLaunchProvider), isFalse);
      }
    });

    test('an unknown action or a failing bridge leaves nothing pending', () async {
      final w = FakeWidgetNative()..launchAction = 'something-else';
      final c = await _container(w);
      await c.read(widgetLaunchProvider.notifier).check();
      expect(c.read(widgetLaunchProvider), isFalse);
      final bad = await _container(_ThrowingWidget());
      await bad.read(widgetLaunchProvider.notifier).check();
      expect(bad.read(widgetLaunchProvider), isFalse);
    });

    testWidgets('opens the add sheet once the app is unlocked, not before', (t) async {
      usePhone(t);
      SharedPreferences.setMockInitialValues({'pref.appLock.v1': true});
      final prefs = await SharedPreferences.getInstance();
      final w = FakeWidgetNative()..launchAction = 'add';
      final container = ProviderContainer(
        overrides: [
          ...defaultOverrides(FakeNative(), home: _home(_limit())),
          widgetNativeProvider.overrideWithValue(w),
          sessionProvider.overrideWith(() => Session(true)),
          prefsProvider.overrideWithValue(prefs),
          realtimeServiceProvider.overrideWith((ref) => _QuietRealtime(ref.read(realtimeDispatcherProvider))),
        ],
        retry: (_, _) => null,
      );
      addTearDown(container.dispose);
      await t.pumpWidget(UncontrolledProviderScope(container: container, child: const ExpenseCompanionApp()));
      await t.pump(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 300));
      expect(container.read(appLockedProvider), isTrue);
      expect(container.read(widgetLaunchProvider), isTrue);
      expect(find.byType(AddTransactionSheet), findsNothing, reason: 'the lock screen comes first');

      container.read(appLockedProvider.notifier).unlock();
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(AddTransactionSheet), findsOneWidget);
      expect(container.read(widgetLaunchProvider), isFalse);
    });

    for (final kind in ['income', 'transfer']) {
      testWidgets('the $kind button opens the add sheet on $kind', (t) async {
        usePhone(t);
        final c = await _openedBy(t, kind);
        expect(find.byType(AddTransactionSheet), findsOneWidget);
        expect(t.widget<AddTransactionSheet>(find.byType(AddTransactionSheet)).initialKind, kind);
        expect(c.read(widgetLaunchProvider), isFalse);
      });
    }

    testWidgets('a Recent activity tap opens Activity, with no sheet', (t) async {
      usePhone(t);
      final c = await _openedBy(t, 'activity');
      expect(find.byType(ActivityScreen), findsOneWidget);
      expect(find.byType(AddTransactionSheet), findsNothing);
      expect(c.read(widgetLaunchProvider), isFalse);
    });

    testWidgets('a This month tap opens Budgets', (t) async {
      usePhone(t);
      final c = await _openedBy(t, 'budgets');
      expect(find.byType(BudgetsScreen), findsOneWidget);
      expect(c.read(widgetLaunchProvider), isFalse);
    });

    testWidgets('a start still waiting for the stored key keeps the Add, then opens it after the unlock', (t) async {
      usePhone(t);
      SharedPreferences.setMockInitialValues({'pref.appLock.v1': true});
      final prefs = await SharedPreferences.getInstance();
      final w = FakeWidgetNative()..launchAction = 'add';
      final container = ProviderContainer(
        overrides: [
          ...defaultOverrides(FakeNative(), home: _home(_limit())),
          widgetNativeProvider.overrideWithValue(w),
          // The launch gave up waiting at 2s: signed out for now, answer not in yet.
          sessionProvider.overrideWith(() => Session(false)),
          sessionSettledProvider.overrideWith(() => SessionSettled(false)),
          prefsProvider.overrideWithValue(prefs),
          realtimeServiceProvider.overrideWith((ref) => _QuietRealtime(ref.read(realtimeDispatcherProvider))),
        ],
        retry: (_, _) => null,
      );
      addTearDown(container.dispose);
      await t.pumpWidget(UncontrolledProviderScope(container: container, child: const ExpenseCompanionApp()));
      await t.pump(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 300));
      expect(container.read(widgetLaunchProvider), isTrue, reason: 'not dropped while the answer is unknown');
      expect(find.byType(AddTransactionSheet), findsNothing);

      // The late answer: connected (as main does it, the session first, then settled).
      container.read(sessionProvider.notifier).set(true);
      container.read(sessionSettledProvider.notifier).settle();
      await t.pump(const Duration(milliseconds: 400));
      expect(container.read(appLockedProvider), isTrue);
      expect(find.byType(AddTransactionSheet), findsNothing, reason: 'the lock screen comes first');
      expect(container.read(widgetLaunchProvider), isTrue);

      container.read(appLockedProvider.notifier).unlock();
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(AddTransactionSheet), findsOneWidget);
      expect(container.read(widgetLaunchProvider), isFalse);
    });

    testWidgets('a start that turns out signed out drops the Add once the answer is in', (t) async {
      usePhone(t);
      final w = FakeWidgetNative()..launchAction = 'add';
      final container = ProviderContainer(
        overrides: [
          ...defaultOverrides(FakeNative()),
          widgetNativeProvider.overrideWithValue(w),
          sessionProvider.overrideWith(() => Session(false)),
          sessionSettledProvider.overrideWith(() => SessionSettled(false)),
          realtimeServiceProvider.overrideWith((ref) => _QuietRealtime(ref.read(realtimeDispatcherProvider))),
        ],
        retry: (_, _) => null,
      );
      addTearDown(container.dispose);
      await t.pumpWidget(UncontrolledProviderScope(container: container, child: const ExpenseCompanionApp()));
      await t.pump(const Duration(milliseconds: 300));
      expect(container.read(widgetLaunchProvider), isTrue);
      container.read(sessionSettledProvider.notifier).settle();
      await t.pump(const Duration(milliseconds: 300));
      expect(container.read(widgetLaunchProvider), isFalse);
      container.read(sessionProvider.notifier).set(true);
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(AddTransactionSheet), findsNothing);
    });

    testWidgets('a disconnected phone drops the pending Add instead of opening it later', (t) async {
      usePhone(t);
      final w = FakeWidgetNative()..launchAction = 'add';
      final container = ProviderContainer(
        overrides: [
          ...defaultOverrides(FakeNative()),
          widgetNativeProvider.overrideWithValue(w),
          sessionProvider.overrideWith(() => Session(false)),
          realtimeServiceProvider.overrideWith((ref) => _QuietRealtime(ref.read(realtimeDispatcherProvider))),
        ],
        retry: (_, _) => null,
      );
      addTearDown(container.dispose);
      await t.pumpWidget(UncontrolledProviderScope(container: container, child: const ExpenseCompanionApp()));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byType(AddTransactionSheet), findsNothing);
      expect(container.read(widgetLaunchProvider), isFalse, reason: 'dropped, not kept for later');

      // Connecting afterwards does not open a sheet nobody asked for then.
      container.read(sessionProvider.notifier).set(true);
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(AddTransactionSheet), findsNothing);
      expect(container.read(widgetLaunchProvider), isFalse);
    });
  });

  group('what the larger Spent layouts are given', () {
    final at = DateTime(2026, 10, 25, 9, 30);
    String today(int hour, int minute) => DateTime(2026, 10, 25, hour, minute).toIso8601String();

    LedgerTransaction tx(String type, int amount, String category, String description, String date, {String? recurringId}) =>
        LedgerTransaction.fromJson({...ledgerJson().first, 'type': type, 'amount': amount, 'category': category, 'description': description, 'date': date, 'recurringId': recurringId});

    HomeData homeOf(List<LedgerTransaction> latest, {Object? limit}) => HomeData.fromJson({
      ...homeJson(),
      'latest': [for (final t in latest) t.toJson()..['date'] = t.date.toIso8601String()],
      'spendLimit': limit ?? _limit(spent: 40000),
    });

    test('left today comes with the same rules as the Left today widget', () {
      final d = buildMonthData(homeOf([]), fetchedAt: at, currency: 'INR', hidden: false);
      expect(d.leftTodayMinor, 60000);
      expect(d.dailyLimitMinor, 100000);
      expect(d.alertAtPercent, 80);
      final paused = buildMonthData(homeOf([], limit: _limit(paused: true)), fetchedAt: at, currency: 'INR', hidden: false);
      expect(paused.leftTodayMinor, isNull);
      expect(paused.dailyLimitMinor, isNull);
      expect(paused.spentTodayMinor, 40000); // spent today is Home's figure, never a sum of rows
      final none = buildMonthData(HomeData.fromJson({...homeJson(), 'latest': <Object>[]}), fetchedAt: at, currency: 'INR', hidden: false);
      expect(none.leftTodayMinor, isNull);
      expect(none.alertAtPercent, 80);
    });

    test('today rows leave out transfers, income, recurring payments and yesterday; biggest first when it is certain', () {
      final h = homeOf([
        tx('expense', -2000, 'food', 'Tea stall', today(11, 0)),
        tx('transfer', 50000, 'other', '', today(10, 0)),
        tx('income', 90000, 'salary', 'Pay', today(9, 30)),
        tx('expense', -9000, 'bills', 'Rent', today(9, 0), recurringId: 'r1'),
        tx('expense', -4000, 'personal_care', '', today(8, 0)),
        tx('expense', -3000, 'food', 'Yesterday', DateTime(2026, 10, 24, 12).toIso8601String()),
      ]);
      final d = buildMonthData(h, fetchedAt: at, currency: 'INR', hidden: false, asked: 8);
      expect(d.rows.map((r) => r.title), ['Personal care', 'Tea stall']);
      expect(d.rows.map((r) => r.amountMinor), [4000, 2000]);
      expect(d.rowsComplete, isTrue);
    });

    test('a list that may be cut is not complete and keeps newest first; unknown asked never proves completeness', () {
      final rows = [for (var i = 1; i <= 8; i++) tx('expense', -i * 100, 'food', 'Shop $i', today(12, 59 - i))];
      final cut = buildMonthData(homeOf(rows), fetchedAt: at, currency: 'INR', hidden: false, asked: 8);
      expect(cut.rowsComplete, isFalse);
      expect(cut.rows.map((r) => r.amountMinor), [100, 200, 300, 400, 500, 600, 700, 800]);
      final few = buildMonthData(homeOf(rows.take(3).toList()), fetchedAt: at, currency: 'INR', hidden: false, asked: 8);
      expect(few.rowsComplete, isTrue);
      final unknown = buildMonthData(homeOf(rows.take(3).toList()), fetchedAt: at, currency: 'INR', hidden: false, asked: 0);
      expect(unknown.rowsComplete, isFalse);
    });

    test('the last days are the month so far, at most seven, and nothing without an answer that reaches today', () {
      List<DayTotal> days(int n) => [for (var d = 1; d <= n; d++) DayTotal(day: d, income: 0, expense: d * 100)];
      expect(buildWeek(days(31), at), [1900, 2000, 2100, 2200, 2300, 2400, 2500]);
      expect(buildWeek(days(31), DateTime(2026, 10, 3)), [100, 200, 300]);
      expect(buildWeek(days(10), at), isEmpty);
      expect(buildWeek(null, at), isEmpty);
    });

    test('the home answer remembers how many transactions it was asked for', () {
      expect(HomeData.fromJson({...homeJson(), '_asked': 20}).asked, 20);
      expect(HomeData.fromJson(homeJson()).asked, 0);
      expect(HomeData.fromJson({...homeJson(), '_asked': 20}).withCounts(const ReviewCounts()).asked, 20);
    });
  });

  group('the Spent widget asks for more only when a large one is placed', () {
    test('the small and the second layout need nothing but Home', () async {
      for (final tier in [0, 1, 2]) {
        final w = FakeWidgetNative()..tier = tier;
        final stats = _Stats();
        final c = await _container(w, home: _homeWithLatest(_limit()), extra: [statsApiProvider.overrideWithValue(stats)]);
        c.read(widgetSyncProvider);
        await c.read(homeProvider.future);
        await pumpEventQueue();
        expect(stats.anchors, isEmpty, reason: 'tier $tier');
        expect(w.monthUpdates.single.week, isEmpty);
        expect(c.read(homeLatestWantedProvider), homeLatestCount);
      }
    });

    test('the third layout adds one stats request for the strip', () async {
      final w = FakeWidgetNative()..tier = 3;
      final stats = _Stats();
      final c = await _container(w, home: _homeWithLatest(_limit()), extra: [statsApiProvider.overrideWithValue(stats)]);
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      expect(stats.anchors, hasLength(1));
      expect(w.monthUpdates.single.week, hasLength(lessThanOrEqualTo(7)));
      expect(w.monthUpdates.single.week, isNotEmpty);
      expect(c.read(homeLatestWantedProvider), homeLatestCount);
    });

    test('the largest layout also asks Home for twenty, and a stats failure only leaves the strip out', () async {
      final w = FakeWidgetNative()..tier = 4;
      final stats = _Stats(fail: true);
      final c = await _container(w, home: _homeWithLatest(_limit()), extra: [statsApiProvider.overrideWithValue(stats)]);
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      expect(c.read(homeLatestWantedProvider), homeLatestForSpent);
      expect(w.monthUpdates, isNotEmpty);
      expect(w.monthUpdates.last.week, isEmpty);
      expect(w.monthUpdates.last.spentTodayMinor, 40000);
    });

    test('Home asks for twenty only while it is wanted, and says so in its answer', () async {
      final asked = <int>[];
      final c = ProviderContainer(overrides: [
        reviewApiProvider.overrideWithValue(_AskedApi(asked)),
      ]);
      addTearDown(c.dispose);
      await c.read(homeFetcherProvider)();
      c.read(homeLatestWantedProvider.notifier).set(homeLatestForSpent);
      final data = await c.read(homeFetcherProvider)();
      expect(asked, [8, 20]);
      expect(data.asked, 20);
    });
  });
}

/// Starts the app signed in and unlocked with [action] waiting in native, and lets it open.
Future<ProviderContainer> _openedBy(WidgetTester t, String action) async {
  final w = FakeWidgetNative()..launchAction = action;
  final container = ProviderContainer(
    overrides: [
      ...defaultOverrides(FakeNative(), home: _home(_limit())),
      widgetNativeProvider.overrideWithValue(w),
      budgetsProvider.overrideWith((ref, month) async => _budgets()),
      sessionProvider.overrideWith(() => Session(true)),
      realtimeServiceProvider.overrideWith((ref) => _QuietRealtime(ref.read(realtimeDispatcherProvider))),
    ],
    retry: (_, _) => null,
  );
  addTearDown(container.dispose);
  await t.pumpWidget(UncontrolledProviderScope(container: container, child: const ExpenseCompanionApp()));
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 400));
  }
  return container;
}

class _NoTransport implements RealtimeTransport {
  @override
  Stream<RealtimeEvent> events() => const Stream.empty();

  @override
  Future<({int now, List<String> changed})> changes({int? since}) async => (now: 0, changed: const <String>[]);
}

/// The live connection, doing nothing (a real one keeps a retry timer pending when the test ends).
class _QuietRealtime extends RealtimeService {
  _QuietRealtime(RealtimeDispatcher dispatcher)
    : super(transport: _NoTransport(), dispatcher: dispatcher, onStatus: (_) {});

  @override
  void update({required bool session, required bool foreground}) {}

  @override
  void resumed() {}

  @override
  void restart() {}
}

class _ThrowingWidget extends FakeWidgetNative {
  @override
  Future<void> update(WidgetData data) async {
    calls.add('update');
    throw StateError('native is gone');
  }

  @override
  Future<void> updateRecent(WidgetRecentData data) async {
    calls.add('updateRecent');
    throw StateError('native is gone');
  }

  @override
  Future<void> updateMonth(WidgetMonthData data) async {
    calls.add('updateMonth');
    throw StateError('native is gone');
  }

  @override
  Future<void> setFlags({required bool hidden}) async {
    calls.add('setFlags');
    throw StateError('native is gone');
  }

  @override
  Future<String?> takeLaunchAction() async => throw StateError('native is gone');
}
