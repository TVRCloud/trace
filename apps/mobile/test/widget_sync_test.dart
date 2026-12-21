import 'package:trace_money/app.dart';
import 'package:trace_money/core/budgets.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/app_lock.dart';
import 'package:trace_money/core/money.dart';
import 'package:trace_money/core/native/widget_native.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/providers.dart';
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

HomeData _home() => HomeData.fromJson(homeJson());

/// Home with every fixture row as "latest" (the real request asks for 8).
HomeData _homeWithLatest() =>
    HomeData.fromJson({...homeJson(), 'latest': ledgerJson()});

Future<ProviderContainer> _container(
  FakeWidgetNative widget, {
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
        homeFetcherProvider.overrideWithValue(
          () async => throw StateError('offline'),
        ),
      ] else
        ...defaultOverrides(FakeNative(), home: home ?? _home()),
      widgetNativeProvider.overrideWithValue(widget),
      budgetsProvider.overrideWith((ref, month) async => const []),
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

void main() {
  tearDown(() => useBaseCurrency('INR'));

  group('keeping the widget in step', () {
    test(
      'fresh Home data writes the rows once, with the current flags',
      () async {
        final w = FakeWidgetNative();
        final c = await _container(w);
        c.read(widgetSyncProvider);
        await c.read(homeProvider.future);
        await pumpEventQueue();
        expect(w.recentUpdates, hasLength(1));
        expect(w.recentUpdates.single.hidden, isFalse);
      },
    );

    test('a refresh with the same numbers is not written again', () async {
      final w = FakeWidgetNative();
      final c = await _container(w);
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      final n = w.recentUpdates.length;
      c.read(widgetSyncProvider).sendNumbers();
      await pumpEventQueue();
      expect(w.recentUpdates.length, n);
    });

    test('the saved copy alone writes nothing: its age is unknown', () async {
      final w = FakeWidgetNative();
      final cache = MemoryHomeCache()..write(_home());
      final c = await _container(w, cache: cache, failFetch: true);
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      expect(c.read(homeUpdatedProvider), isNull);
      expect(w.calls.where((e) => e == 'updateRecent'), isEmpty);
    });

    test('the Today numbers go out with the Recent rows, once per change', () async {
      final w = FakeWidgetNative();
      final c = await _container(w);
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      expect(w.todayUpdates.length, 1);
      final t = w.storedToday!;
      expect(t.todayKey, _home().overview.today);
      expect(t.weekDates.length, 7);
      expect(t.hidden, isFalse);
      c.read(widgetSyncProvider).sendNumbers();
      await pumpEventQueue();
      expect(w.todayUpdates.length, 1);
    });

    test('hide balance reaches native as a flag and the same numbers are not rewritten', () async {
      final w = FakeWidgetNative();
      final c = await _container(w);
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      c.read(balanceHiddenProvider.notifier).toggle();
      await pumpEventQueue();
      expect(w.hidden, isTrue);
      final n = w.todayUpdates.length;
      c.read(widgetSyncProvider).sendNumbers();
      await pumpEventQueue();
      // Nothing new to say: the patched copy is what the sync remembers, so the same numbers are not rewritten.
      expect(w.todayUpdates.length, n);
      expect(w.hidden, isTrue);
    });

    test('a native failure on the Today write never reaches the app', () async {
      final w = _ThrowingWidget();
      final c = await _container(w);
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      expect(w.calls, contains('updateToday'));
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
      expect(
        w.calls.first,
        'setFlags',
        reason: 'widget_meta must be written before the first widget write',
      );
      expect(w.hidden, isTrue);
    });

    test(
      'flags are written at start even when no numbers come (offline)',
      () async {
        final w = FakeWidgetNative();
        final c = await _container(w, failFetch: true);
        c.read(widgetSyncProvider);
        await pumpEventQueue();
        expect(w.calls, contains('setFlags'));
        expect(w.hidden, isFalse);
      },
    );

    test(
      'flags are written when the session starts after the app did',
      () async {
        final w = FakeWidgetNative();
        final c = await _container(w, session: false);
        c.read(widgetSyncProvider);
        await pumpEventQueue();
        expect(w.calls, isEmpty, reason: 'no account, nothing remembered');
        c.read(sessionProvider.notifier).set(true);
        await pumpEventQueue();
        expect(w.calls.first, 'setFlags');
      },
    );

    test(
      'hide balance on open counts as hidden from the first write',
      () async {
        final w = FakeWidgetNative();
        final c = await _container(w, prefs: {'pref.hideBalance.v1': true});
        c.read(widgetSyncProvider);
        await c.read(homeProvider.future);
        await pumpEventQueue();
        expect(w.recentUpdates.single.hidden, isTrue);
      },
    );

    test('the app lock at start does not hide the first write', () async {
      final w = FakeWidgetNative();
      final c = await _container(w, prefs: {'pref.appLock.v1': true});
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      expect(w.recentUpdates.single.hidden, isFalse);
    });

    test('a change of base currency is written with the numbers', () async {
      final w = FakeWidgetNative();
      final c = await _container(w);
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      expect(w.recentUpdates.last.currencyCode, 'INR');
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
      expect(w.storedRecent, isNotNull);
      expect(w.storedToday, isNotNull);
      c.read(sessionProvider.notifier).set(false);
      await pumpEventQueue();
      expect(w.calls.last, 'clear');
      expect(w.storedRecent, isNull);
      expect(w.storedToday, isNull);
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
      expect(w.storedRecent, isNull);
      expect(w.calls.last, 'clear');
      // What the sync remembered is forgotten: the same numbers are written again after the next connect.
      final n = w.recentUpdates.length;
      c.read(sessionProvider.notifier).set(true);
      await pumpEventQueue();
      c.read(widgetSyncProvider).sendNumbers();
      await pumpEventQueue();
      expect(w.recentUpdates.length, n + 1);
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

  group('what the Recent activity widget is given', () {
    final at = DateTime(2026, 10, 25, 9, 30);

    WidgetRecentData recent(HomeData h, {bool hidden = false}) =>
        buildRecentData(h, fetchedAt: at, currency: 'INR', hidden: hidden);

    test('rows are the newest transactions with a title, a category, a local day and a positive amount', () {
      final d = recent(_homeWithLatest());
      expect(d.rows, hasLength(5));
      expect(d.rows.first.title, 'Eva Novak');
      expect(d.rows.first.kind, 'income');
      expect(d.rows.first.amountMinor, 571020);
      expect(d.rows[1].kind, 'expense');
      expect(d.rows.every((r) => r.amountMinor > 0), isTrue);
      expect(
        d.rows.every((r) => RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(r.dayKey)),
        isTrue,
      );
      expect(d.currencyCode, 'INR');
      expect(d.updatedAtMillis, at.millisecondsSinceEpoch);
    });

    test('a transfer is titled Transfer, a row without a merchant falls back to its category, long titles are cut', () {
      final d = recent(_homeWithLatest());
      final transfer = d.rows.firstWhere((r) => r.kind == 'transfer');
      expect(transfer.title, 'Moved');
      expect(transfer.category, 'Moved');
      expect(d.rows[2].title.length, lessThanOrEqualTo(40));
      final blank = HomeData.fromJson({
        ...homeJson(),
        'latest': [
          {
            ...ledgerJson().first,
            'payee': '  ',
            'note': null,
            'categoryId': 'cat-food',
            'type': 'expense',
          },
        ],
      });
      expect(recent(blank).rows.single.title, isNotEmpty);
      expect(
        recent(blank).rows.single.title,
        recent(blank).rows.single.category,
      );
    });

    test('at most eight rows, and none at all with no transactions', () {
      final many = HomeData.fromJson({
        ...homeJson(),
        'latest': [
          for (var i = 0; i < 12; i++)
            ...ledgerJson().take(1).map((m) => {...m, '_id': 'x$i'}),
        ],
      });
      expect(recent(many).rows, hasLength(8));
      expect(
        recent(HomeData.fromJson({...homeJson(), 'latest': <Object>[]})).rows,
        isEmpty,
      );
    });

    test('the privacy flags travel with the rows', () {
      final d = recent(_homeWithLatest(), hidden: true);
      expect(d.hidden, isTrue);
    });
  });

  group('Home and the widget rows', () {
    test('Home asks for the eight newest and shows three', () {
      expect(homeLatestCount, 8);
      expect(homeRecentShown, 3);
    });

    test('the same rows are not written again', () async {
      final w = FakeWidgetNative();
      final c = await _container(w, home: _homeWithLatest());
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      c.read(widgetSyncProvider).sendNumbers();
      await pumpEventQueue();
      expect(w.recentUpdates, hasLength(1));
      expect(w.recentUpdates.single.rows, hasLength(5));
    });

    test('numbers written under hide balance carry the flag; the app lock alone carries none', () async {
      final w = FakeWidgetNative();
      final c = await _container(
        w,
        home: _homeWithLatest(),
        prefs: {'pref.appLock.v1': true, 'pref.hideBalance.v1': true},
      );
      c.read(widgetSyncProvider);
      await c.read(homeProvider.future);
      await pumpEventQueue();
      expect(w.recentUpdates.single.hidden, isTrue);
      final w2 = FakeWidgetNative();
      final c2 = await _container(
        w2,
        home: _homeWithLatest(),
        prefs: {'pref.appLock.v1': true},
      );
      c2.read(widgetSyncProvider);
      await c2.read(homeProvider.future);
      await pumpEventQueue();
      expect(w2.recentUpdates.single.hidden, isFalse);
    });

    test(
      'Disconnect clears the rows and the next connect writes them again',
      () async {
        final w = FakeWidgetNative();
        final c = await _container(w, home: _homeWithLatest());
        c.read(widgetSyncProvider);
        await c.read(homeProvider.future);
        await pumpEventQueue();
        expect(w.storedRecent, isNotNull);
        c.read(sessionProvider.notifier).set(false);
        await pumpEventQueue();
        expect(w.calls.last, 'clear');
        expect(w.storedRecent, isNull);
        c.read(sessionProvider.notifier).set(true);
        await pumpEventQueue();
        c.read(widgetSyncProvider).sendNumbers();
        await pumpEventQueue();
        expect(w.recentUpdates, hasLength(2));
      },
    );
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
      expect(
        c.read(widgetLaunchProvider),
        isFalse,
        reason: 'native hands the action over once',
      );
    });

    test('an Add that waited longer than 30 seconds is dropped', () async {
      final w = FakeWidgetNative()..launchAction = 'add';
      final c = await _container(w);
      final n = c.read(widgetLaunchProvider.notifier);
      await n.check();
      expect(
        n.expired(now: DateTime.now().add(const Duration(seconds: 29))),
        isFalse,
      );
      expect(c.read(widgetLaunchProvider), isTrue);
      expect(
        n.expired(now: DateTime.now().add(const Duration(seconds: 31))),
        isTrue,
      );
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

    test(
      'an unknown action or a failing bridge leaves nothing pending',
      () async {
        final w = FakeWidgetNative()..launchAction = 'something-else';
        final c = await _container(w);
        await c.read(widgetLaunchProvider.notifier).check();
        expect(c.read(widgetLaunchProvider), isFalse);
        final bad = await _container(_ThrowingWidget());
        await bad.read(widgetLaunchProvider.notifier).check();
        expect(bad.read(widgetLaunchProvider), isFalse);
      },
    );

    testWidgets('opens the add sheet once the app is unlocked, not before', (
      t,
    ) async {
      usePhone(t);
      SharedPreferences.setMockInitialValues({'pref.appLock.v1': true});
      final prefs = await SharedPreferences.getInstance();
      final w = FakeWidgetNative()..launchAction = 'add';
      final container = ProviderContainer(
        overrides: [
          ...defaultOverrides(FakeNative(), home: _home()),
          widgetNativeProvider.overrideWithValue(w),
          sessionProvider.overrideWith(() => Session(true)),
          prefsProvider.overrideWithValue(prefs),
        ],
        retry: (_, _) => null,
      );
      addTearDown(container.dispose);
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TraceApp(),
        ),
      );
      await t.pump(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 300));
      expect(container.read(appLockedProvider), isTrue);
      expect(container.read(widgetLaunchProvider), isTrue);
      expect(
        find.byType(AddTransactionSheet),
        findsNothing,
        reason: 'the lock screen comes first',
      );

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
        expect(
          t
              .widget<AddTransactionSheet>(find.byType(AddTransactionSheet))
              .initialKind,
          kind,
        );
        expect(c.read(widgetLaunchProvider), isFalse);
      });
    }

    testWidgets('a Recent activity tap opens Activity, with no sheet', (
      t,
    ) async {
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

    testWidgets(
      'a start still waiting for the stored key keeps the Add, then opens it after the unlock',
      (t) async {
        usePhone(t);
        SharedPreferences.setMockInitialValues({'pref.appLock.v1': true});
        final prefs = await SharedPreferences.getInstance();
        final w = FakeWidgetNative()..launchAction = 'add';
        final container = ProviderContainer(
          overrides: [
            ...defaultOverrides(FakeNative(), home: _home()),
            widgetNativeProvider.overrideWithValue(w),
            // The launch gave up waiting at 2s: signed out for now, answer not in yet.
            sessionProvider.overrideWith(() => Session(false)),
            sessionSettledProvider.overrideWith(() => SessionSettled(false)),
            prefsProvider.overrideWithValue(prefs),
          ],
          retry: (_, _) => null,
        );
        addTearDown(container.dispose);
        await t.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const TraceApp(),
          ),
        );
        await t.pump(const Duration(milliseconds: 300));
        await t.pump(const Duration(milliseconds: 300));
        expect(
          container.read(widgetLaunchProvider),
          isTrue,
          reason: 'not dropped while the answer is unknown',
        );
        expect(find.byType(AddTransactionSheet), findsNothing);

        // The late answer: connected (as main does it, the session first, then settled).
        container.read(sessionProvider.notifier).set(true);
        container.read(sessionSettledProvider.notifier).settle();
        await t.pump(const Duration(milliseconds: 400));
        expect(container.read(appLockedProvider), isTrue);
        expect(
          find.byType(AddTransactionSheet),
          findsNothing,
          reason: 'the lock screen comes first',
        );
        expect(container.read(widgetLaunchProvider), isTrue);

        container.read(appLockedProvider.notifier).unlock();
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
        await t.pump(const Duration(milliseconds: 400));
        expect(find.byType(AddTransactionSheet), findsOneWidget);
        expect(container.read(widgetLaunchProvider), isFalse);
      },
    );

    testWidgets(
      'a start that turns out signed out drops the Add once the answer is in',
      (t) async {
        usePhone(t);
        final w = FakeWidgetNative()..launchAction = 'add';
        final container = ProviderContainer(
          overrides: [
            ...defaultOverrides(FakeNative()),
            widgetNativeProvider.overrideWithValue(w),
            sessionProvider.overrideWith(() => Session(false)),
            sessionSettledProvider.overrideWith(() => SessionSettled(false)),
          ],
          retry: (_, _) => null,
        );
        addTearDown(container.dispose);
        await t.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const TraceApp(),
          ),
        );
        await t.pump(const Duration(milliseconds: 300));
        expect(container.read(widgetLaunchProvider), isTrue);
        container.read(sessionSettledProvider.notifier).settle();
        await t.pump(const Duration(milliseconds: 300));
        expect(container.read(widgetLaunchProvider), isFalse);
        container.read(sessionProvider.notifier).set(true);
        await t.pump(const Duration(milliseconds: 400));
        await t.pump(const Duration(milliseconds: 400));
        expect(find.byType(AddTransactionSheet), findsNothing);
      },
    );

    testWidgets(
      'a disconnected phone drops the pending Add instead of opening it later',
      (t) async {
        usePhone(t);
        final w = FakeWidgetNative()..launchAction = 'add';
        final container = ProviderContainer(
          overrides: [
            ...defaultOverrides(FakeNative()),
            widgetNativeProvider.overrideWithValue(w),
            sessionProvider.overrideWith(() => Session(false)),
          ],
          retry: (_, _) => null,
        );
        addTearDown(container.dispose);
        await t.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const TraceApp(),
          ),
        );
        await t.pump(const Duration(milliseconds: 300));
        expect(find.byType(AddTransactionSheet), findsNothing);
        expect(
          container.read(widgetLaunchProvider),
          isFalse,
          reason: 'dropped, not kept for later',
        );

        // Connecting afterwards does not open a sheet nobody asked for then.
        container.read(sessionProvider.notifier).set(true);
        await t.pump(const Duration(milliseconds: 400));
        await t.pump(const Duration(milliseconds: 400));
        expect(find.byType(AddTransactionSheet), findsNothing);
        expect(container.read(widgetLaunchProvider), isFalse);
      },
    );
  });
}

/// Starts the app signed in and unlocked with [action] waiting in native, and lets it open.
Future<ProviderContainer> _openedBy(WidgetTester t, String action) async {
  final w = FakeWidgetNative()..launchAction = action;
  final container = ProviderContainer(
    overrides: [
      ...defaultOverrides(FakeNative(), home: _home()),
      widgetNativeProvider.overrideWithValue(w),
      budgetsProvider.overrideWith((ref, month) async => const []),
      sessionProvider.overrideWith(() => Session(true)),
    ],
    retry: (_, _) => null,
  );
  addTearDown(container.dispose);
  await t.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const TraceApp(),
    ),
  );
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 400));
  }
  return container;
}

class _ThrowingWidget extends FakeWidgetNative {
  @override
  Future<void> updateToday(WidgetTodayData data) async {
    calls.add('updateToday');
    throw StateError('native is gone');
  }

  @override
  Future<void> updateRecent(WidgetRecentData data) async {
    calls.add('updateRecent');
    throw StateError('native is gone');
  }

  @override
  Future<void> setFlags({required bool hidden}) async {
    calls.add('setFlags');
    throw StateError('native is gone');
  }

  @override
  Future<String?> takeLaunchAction() async =>
      throw StateError('native is gone');
}
