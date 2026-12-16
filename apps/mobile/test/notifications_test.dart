// Notifications, release 1 (ADR 0038): the API parsing, the inbox screen in every state, mark read and mark all,
// delete, Hide balance, the bell's dot following the inbox, and the settings switches with their conflict text.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/notifications_api.dart';
import 'package:trace_money/core/api/overview_api.dart';
import 'package:trace_money/core/dates.dart' show clockProvider;
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/notifications.dart';
import 'package:trace_money/core/offline/connectivity.dart';
import 'package:trace_money/core/offline/save_runner.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/notifications/notification_settings_screen.dart';
import 'package:trace_money/features/notifications/notifications_screen.dart';
import 'package:trace_money/features/settings/settings_conflict.dart';
import 'package:trace_money/shared/menu.dart';
import 'package:trace_money/shared/skeleton.dart';
import 'package:trace_money/shared/top_bar.dart';
import 'package:trace_money/theme/app_theme.dart';

import 'helpers/fake_native.dart';
import 'helpers/fake_notifications.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

/// Now for the screens: the rows' fixed `createdAt` is 3 hours before it.
final _now = DateTime.fromMillisecondsSinceEpoch(1795000000000 + 3 * 3600 * 1000);

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

/// The inbox over a small router with the routes a tap can open, so where a tap lands can be read.
Widget _app(
  FakeNotificationsApi api, {
  String start = '/notifications',
  double scale = 1,
  Brightness brightness = Brightness.light,
  List<Override> extra = const [],
  List<String>? visited,
}) {
  Widget place(String name) => Scaffold(body: Center(child: Text('at $name')));
  final router = GoRouter(
    initialLocation: start,
    routes: [
      GoRoute(path: '/home', builder: (_, _) => place('/home')),
      GoRoute(path: '/plan', builder: (_, _) => place('/plan')),
      GoRoute(path: '/plan/recurring', builder: (_, _) => place('/plan/recurring')),
      GoRoute(path: '/review', builder: (_, _) => place('/review')),
      GoRoute(path: '/weekly-review', builder: (_, s) => place('/weekly-review${s.uri.query.isEmpty ? '' : '?${s.uri.query}'}')),
      GoRoute(path: '/notifications', builder: (_, _) => const NotificationsScreen()),
      GoRoute(path: '/settings/notifications', builder: (_, _) => const NotificationSettingsScreen()),
    ],
  );
  if (visited != null) {
    router.routerDelegate.addListener(() => visited.add(router.routerDelegate.currentConfiguration.uri.toString()));
  }
  return ProviderScope(
    overrides: [
      ...defaultOverrides(FakeNative(), defaultNotifications: false),
      notificationsApiProvider.overrideWithValue(api),
      clockProvider.overrideWithValue(() => _now),
      saveRunnerProvider.overrideWithValue(SaveRunner(delays: const [], sleep: (_) async {})),
      ...extra,
    ],
    retry: (_, _) => null,
    child: MaterialApp.router(
      theme: buildTheme(brightness),
      routerConfig: router,
      builder: (context, child) =>
          MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
    ),
  );
}

ProviderContainer _container(WidgetTester t) => ProviderScope.containerOf(t.element(find.byType(MaterialApp)));

Future<void> _open(WidgetTester t, Widget app) async {
  usePhone(t);
  await t.pumpWidget(app);
  await t.pumpAndSettle();
}

void main() {
  group('parsing', () {
    test('a page: rows in order, the cursor, unknown fields ignored', () {
      final page = NotificationPage.fromJson({
        'items': [notificationJson(), notificationJson(id: 'n2', readAt: 5, data: null)],
        'nextCursor': 'abc|id',
        'extra': 1,
      });
      expect(page.items.map((i) => i.id), ['n1', 'n2']);
      expect(page.items[0].unread, isTrue);
      expect(page.items[1].unread, isFalse);
      expect(page.items[1].data, isNull);
      expect(page.nextCursor, 'abc|id');
      expect(NotificationPage.fromJson({'items': [], 'nextCursor': null}).nextCursor, isNull);
    });

    test('a page without items is a bad response', () {
      expect(() => NotificationPage.fromJson({'nextCursor': null}), throwsA(isA<ApiException>()));
      expect(() => NotificationPage.fromJson({'items': [{}]}), throwsA(isA<ApiException>()));
      expect(() => NotificationPage.fromJson('nope'), throwsA(isA<ApiException>()));
    });

    test('a kind this build does not know is kept, with no detail line', () {
      final n = AppNotification.fromJson(notificationJson(kind: 'large_spend'));
      expect(n.kind, 'large_spend');
      expect(notificationDetail(n.kind, n.data, (p) => 'P$p'), isNull);
    });

    test('settings: every kind present, on unless the server says off, the version kept', () {
      final s = NotificationSettings.fromJson({
        'enabled': {'bill_due': false, 'weekly_recap': true},
        'quietStart': 1320,
        'quietEnd': 480,
        'showAmounts': false,
        'updatedAt': 1700,
      });
      expect(s.on('bill_due'), isFalse);
      expect(s.on('budget_near'), isTrue);
      expect(s.enabled.keys, notificationKinds);
      expect(s.updatedAt, 1700);
      expect(NotificationSettings.fromJson({'enabled': {}}).updatedAt, 0);
    });

    test('links map to the app routes; an unknown one opens Home', () {
      expect(notificationRoute('/recurring'), '/plan/recurring');
      expect(notificationRoute('/plan'), '/plan');
      expect(notificationRoute('/review'), '/review');
      expect(notificationRoute('/weekly-review'), '/weekly-review');
      expect(notificationRoute('/something-new'), '/home');
      expect(notificationRoute(''), '/home');
    });

    test('a recap keeps its week; an old recap row falls back to data.from', () {
      expect(notificationRoute('/weekly-review?week=2026-12-07'), '/weekly-review?week=2026-12-07');
      expect(notificationRoute('/weekly-review?week=2026-02-30'), '/weekly-review');
      expect(notificationRoute('/plan?week=2026-12-07'), '/plan');
      final from = {'from': '2026-12-07', 'to': '2026-12-13'};
      expect(notificationRoute('/weekly-review', kind: 'weekly_recap', data: from), '/weekly-review?week=2026-12-07');
      expect(notificationRoute('/weekly-review', kind: 'announcement', data: from), '/weekly-review');
      expect(notificationRoute('/weekly-review', kind: 'weekly_recap', data: {'from': '2026-13-01'}), '/weekly-review');
      expect(notificationRoute('/weekly-review', kind: 'weekly_recap'), '/weekly-review');
      expect(notificationRoute('/weekly-review?week=2026-12-01', kind: 'weekly_recap', data: from), '/weekly-review?week=2026-12-01');
    });

    test('Overview reads hasUnread, false on an older server', () {
      expect(Overview.fromJson({...overviewJson(), 'hasUnread': true}).hasUnread, isTrue);
      expect(Overview.fromJson(overviewJson()).hasUnread, isFalse);
    });

    test("Home's overview feeds the bell's dot", () async {
      final c = ProviderContainer(
        overrides: [
          ...defaultOverrides(
            FakeNative(),
            home: HomeData.fromJson({
              ...homeJson(),
              'overview': {...overviewJson(), 'hasUnread': true},
            }),
          ),
        ],
      );
      addTearDown(c.dispose);
      expect(c.read(hasUnreadProvider), isFalse);
      await c.read(homeProvider.future);
      expect(c.read(hasUnreadProvider), isTrue);
    });
  });

  group('inbox', () {
    testWidgets('rows newest first with kind, body, detail line and relative time; unread has the ember dot', (t) async {
      final api = FakeNotificationsApi(
        pages: [
          [
            notificationJson(),
            notificationJson(
              id: 'n2',
              kind: 'budget_over',
              title: 'Food budget is used up',
              body: 'Tap to see where it went.',
              link: '/plan',
              data: {'spent': 620000, 'limit': 500000},
              readAt: 5,
            ),
          ],
        ],
      );
      await _open(t, _app(api));
      expect(find.text('Rent is due tomorrow'), findsOneWidget);
      expect(find.text('₹15,000 due'), findsOneWidget);
      expect(find.text('Over by ₹1,200 this month'), findsOneWidget);
      expect(find.text('3 h ago'), findsNWidgets(2));
      expect(find.byKey(const Key('rowUnreadDot')), findsOneWidget, reason: 'only the unread row has it');
      expect(t.getTopLeft(find.text('Rent is due tomorrow')).dy, lessThan(t.getTopLeft(find.text('Food budget is used up')).dy));
      expect(t.takeException(), isNull);
    });

    testWidgets('TalkBack reads the row as one line, unread first', (t) async {
      final h = t.ensureSemantics();
      await _open(t, _app(FakeNotificationsApi(pages: [[notificationJson()]])));
      expect(
        find.bySemanticsLabel('Unread. Rent is due tomorrow. Tap to add it or skip it.. ₹15,000.00 due. 3 h ago'),
        findsNothing,
        reason: 'amounts are spoken in words, not with symbols',
      );
      expect(find.bySemanticsLabel(RegExp(r'^Unread\. Rent is due tomorrow\..*due\. 3 h ago$')), findsOneWidget);
      h.dispose();
    });

    testWidgets('Hide balance masks the amounts in the text and for TalkBack', (t) async {
      final h = t.ensureSemantics();
      await _open(t, _app(FakeNotificationsApi(pages: [[notificationJson()]]), extra: [balanceHiddenProvider.overrideWith(_Hidden.new)]));
      expect(find.text('₹15,000 due'), findsNothing);
      expect(find.textContaining('••••'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'amount hidden due')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'15,000|fifteen', caseSensitive: false)), findsNothing);
      h.dispose();
    });

    testWidgets('loading: a skeleton, one Loading node, after a beat', (t) async {
      final gate = Completer<void>();
      final api = _Slow(gate.future);
      usePhone(t);
      await t.pumpWidget(_app(api));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(SkeletonRegion), findsOneWidget);
      gate.complete();
      await t.pumpAndSettle();
      expect(find.byType(SkeletonRegion), findsNothing);
      expect(find.byKey(const Key('inboxEmpty')), findsOneWidget);
    });

    testWidgets('empty: "Nothing new" and Mark all read is there but off', (t) async {
      await _open(t, _app(FakeNotificationsApi()));
      expect(find.text('Nothing new'), findsOneWidget);
      // It is in the bar from the first frame (so it never pops in), disabled while nothing is unread.
      expect(t.widget<TopBarAction>(find.byKey(const Key('markAllRead'))).onPressed, isNull);
    });

    testWidgets('error with nothing loaded: the error state, Retry loads it', (t) async {
      final api = FakeNotificationsApi(pages: [[notificationJson()]])
        ..failures['list'] = const ApiException(code: 'INTERNAL_ERROR', message: 'x', status: 500)
        ..failOnce.add('list');
      await _open(t, _app(api));
      expect(find.text('Rent is due tomorrow'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
      await t.tap(find.text('Retry'));
      await t.pumpAndSettle();
      expect(find.text('Rent is due tomorrow'), findsOneWidget);
    });

    testWidgets('offline refresh keeps the stale list on screen and says so', (t) async {
      final api = FakeNotificationsApi(pages: [[notificationJson()]]);
      await _open(t, _app(api));
      api.failures['list'] = const ApiException(code: 'NETWORK', message: '');
      await _container(t).read(notificationsProvider.notifier).refresh();
      await t.pumpAndSettle();
      expect(find.text('Rent is due tomorrow'), findsOneWidget, reason: 'the list stays');
      expect(find.textContaining('Showing what was loaded'), findsOneWidget);
    });

    testWidgets('load more follows the cursor, adds the next page, then the button goes', (t) async {
      final api = FakeNotificationsApi(
        pages: [
          [notificationJson(id: 'a', title: 'First')],
          [notificationJson(id: 'b', title: 'Second', readAt: 1)],
        ],
      );
      await _open(t, _app(api));
      expect(find.text('Second'), findsNothing);
      await t.ensureVisible(find.byKey(const Key('loadMore')));
      await t.tap(find.byKey(const Key('loadMore')));
      await t.pumpAndSettle();
      expect(api.calls, ['list:', 'list:p1']);
      expect(find.text('First'), findsOneWidget);
      expect(find.text('Second'), findsOneWidget);
      expect(find.byKey(const Key('loadMore')), findsNothing);
    });

    testWidgets('a failed next page keeps the list and offers Retry', (t) async {
      final api = FakeNotificationsApi(
        pages: [
          [notificationJson(id: 'a', title: 'First')],
          [notificationJson(id: 'b', title: 'Second')],
        ],
      );
      await _open(t, _app(api));
      api.failures['list'] = const ApiException(code: 'NETWORK', message: '');
      await t.ensureVisible(find.byKey(const Key('loadMore')));
      await t.tap(find.byKey(const Key('loadMore')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('loadMoreError')), findsOneWidget);
      expect(find.text('First'), findsOneWidget);
      api.failures.clear();
      await t.tap(find.descendant(of: find.byKey(const Key('loadMoreError')), matching: find.text('Retry')));
      await t.pumpAndSettle();
      expect(find.text('Second'), findsOneWidget);
    });

    testWidgets('layout survives 200% text in dark', (t) async {
      final api = FakeNotificationsApi(
        pages: [
          [
            notificationJson(),
            notificationJson(id: 'n2', kind: 'budget_near', title: 'Eating out budget at 80%', body: '9 days left in November.', link: '/plan', data: {'spent': 400000, 'limit': 500000}),
          ],
          [notificationJson(id: 'n3')],
        ],
      );
      await _open(t, _app(api, scale: 2, brightness: Brightness.dark));
      expect(t.takeException(), isNull);
    });
  });

  group('actions', () {
    testWidgets('a tap marks it read and opens the linked screen', (t) async {
      final api = FakeNotificationsApi(pages: [[notificationJson()]], unread: true);
      final visited = <String>[];
      await _open(t, _app(api, visited: visited));
      await t.tap(find.text('Rent is due tomorrow'));
      await t.pumpAndSettle();
      expect(api.calls, contains('read:n1'));
      expect(find.text('at /plan/recurring'), findsOneWidget);
      expect(_container(t).read(hasUnreadProvider), isFalse, reason: 'the dot follows the server');
    });

    for (final e in {
      'review_digest': ('/review', '/review'),
      'weekly_recap': ('/weekly-review', '/weekly-review'),
      'budget_near': ('/plan', '/plan'),
      'bill_due': ('/nowhere', '/home'),
    }.entries) {
      testWidgets('${e.key} with link ${e.value.$1} opens ${e.value.$2}', (t) async {
        final api = FakeNotificationsApi(pages: [[notificationJson(kind: e.key, title: 'T', link: e.value.$1)]]);
        await _open(t, _app(api));
        await t.tap(find.text('T'));
        await t.pumpAndSettle();
        expect(find.text('at ${e.value.$2}'), findsOneWidget);
      });
    }

    for (final e in {
      'new row, week in the link': ('/weekly-review?week=2026-12-07', {'from': '2026-12-07'}),
      'old row, week from data': ('/weekly-review', {'from': '2026-12-07'}),
    }.entries) {
      testWidgets('a recap (${e.key}) opens the week it is about', (t) async {
        final api = FakeNotificationsApi(pages: [[notificationJson(kind: 'weekly_recap', title: 'T', link: e.value.$1, data: e.value.$2)]]);
        await _open(t, _app(api));
        await t.tap(find.text('T'));
        await t.pumpAndSettle();
        expect(find.text('at /weekly-review?week=2026-12-07'), findsOneWidget);
      });
    }

    testWidgets('a tap that cannot mark read still opens the screen', (t) async {
      final api = FakeNotificationsApi(pages: [[notificationJson()]])..failures['markRead'] = const ApiException(code: 'NETWORK', message: '');
      await _open(t, _app(api));
      await t.tap(find.text('Rent is due tomorrow'));
      await t.pumpAndSettle();
      expect(find.text('at /plan/recurring'), findsOneWidget);
      expect(find.text("Couldn't mark it as read"), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('offline, a tap does not call markRead and still opens the screen', (t) async {
      final api = FakeNotificationsApi(pages: [[notificationJson()]]);
      await _open(t, _app(api));
      _container(t).read(connectivityProvider.notifier).state = true;
      api.calls.clear();
      await t.tap(find.text('Rent is due tomorrow'));
      await t.pumpAndSettle();
      expect(api.calls, isNot(contains('read:n1')));
      expect(find.text('at /plan/recurring'), findsOneWidget);
    });

    testWidgets('Mark all read clears every dot and the bell', (t) async {
      final api = FakeNotificationsApi(pages: [[notificationJson(), notificationJson(id: 'n2', title: 'Second')]], unread: true);
      await _open(t, _app(api, extra: [hasUnreadProvider.overrideWith(_Unread.new)]));
      expect(find.byKey(const Key('rowUnreadDot')), findsNWidgets(2));
      await t.tap(find.byKey(const Key('markAllRead')));
      await t.pumpAndSettle();
      expect(api.calls, contains('readAll'));
      expect(find.byKey(const Key('rowUnreadDot')), findsNothing);
      expect(t.widget<TopBarAction>(find.byKey(const Key('markAllRead'))).onPressed, isNull, reason: 'nothing left to mark');
      expect(_container(t).read(hasUnreadProvider), isFalse);
    });

    testWidgets('a failed Mark all read says so and keeps the dots', (t) async {
      final api = FakeNotificationsApi(pages: [[notificationJson()]])..failures['markAll'] = const ApiException(code: 'NETWORK', message: '');
      await _open(t, _app(api));
      await t.tap(find.byKey(const Key('markAllRead')));
      await t.pumpAndSettle();
      expect(find.textContaining("Couldn't mark them all as read"), findsOneWidget);
      expect(find.byKey(const Key('rowUnreadDot')), findsOneWidget);
    });

    testWidgets('the ••• menu deletes one row', (t) async {
      final api = FakeNotificationsApi(pages: [[notificationJson(), notificationJson(id: 'n2', title: 'Second')]]);
      await _open(t, _app(api));
      await t.tap(find.byType(AppMenuButton).first);
      await t.pumpAndSettle();
      expect(find.text('Delete'), findsOneWidget);
      await t.tap(find.text('Delete'));
      await t.pumpAndSettle();
      expect(api.calls, contains('delete:n1'));
      expect(find.text('Rent is due tomorrow'), findsNothing);
      expect(find.text('Second'), findsOneWidget);
    });

    testWidgets('a failed delete puts the row back and says so', (t) async {
      final api = FakeNotificationsApi(pages: [[notificationJson()]])..failures['delete'] = const ApiException(code: 'NETWORK', message: '');
      await _open(t, _app(api));
      await t.tap(find.byType(AppMenuButton).first);
      await t.pumpAndSettle();
      await t.tap(find.text('Delete'));
      await t.pumpAndSettle();
      expect(find.text('Rent is due tomorrow'), findsOneWidget);
      expect(find.textContaining("Couldn't delete it"), findsOneWidget);
    });

    testWidgets('deleting the last row shows the empty state', (t) async {
      final api = FakeNotificationsApi(pages: [[notificationJson(readAt: 1)]]);
      await _open(t, _app(api));
      await t.tap(find.byType(AppMenuButton).first);
      await t.pumpAndSettle();
      await t.tap(find.text('Delete'));
      await t.pumpAndSettle();
      expect(find.text('Nothing new'), findsOneWidget);
    });
  });

  group('settings', () {
    testWidgets('one switch per kind, with the server values', (t) async {
      final api = FakeNotificationsApi(enabled: {for (final k in notificationKinds) k: k != 'budget_over'});
      await _open(t, _app(api, start: '/settings/notifications'));
      for (final k in notificationKinds) {
        expect(find.byKey(Key('switch-$k')), findsOneWidget, reason: k);
      }
      expect(find.text('Bills due'), findsOneWidget);
      expect(find.text('Payments to review (8 pm)'), findsOneWidget);
      Switch sw(String k) => t.widget<Switch>(find.descendant(of: find.byKey(Key('switch-$k')), matching: find.byType(Switch)));
      expect(sw('bill_due').value, isTrue);
      expect(sw('budget_over').value, isFalse);
    });

    testWidgets('a switch saves only its kind with the version it was read at; the next save uses the new one', (t) async {
      final api = FakeNotificationsApi(updatedAt: 1000);
      await _open(t, _app(api, start: '/settings/notifications'));
      await t.tap(find.descendant(of: find.byKey(const Key('switch-bill_due')), matching: find.byType(Switch)));
      await t.pumpAndSettle();
      // Rows are a little taller now (two-line subtitles, 48 dp targets): the second switch can be below the fold.
      final recap = find.descendant(of: find.byKey(const Key('switch-weekly_recap')), matching: find.byType(Switch));
      await t.ensureVisible(recap);
      await t.pumpAndSettle();
      await t.tap(recap);
      await t.pumpAndSettle();
      expect(api.calls, ['update:bill_due=false@1000', 'update:weekly_recap=false@2000']);
      expect(t.widget<Switch>(find.descendant(of: find.byKey(const Key('switch-bill_due')), matching: find.byType(Switch))).value, isFalse);
    });

    testWidgets('a conflict says it changed elsewhere and shows the latest', (t) async {
      final api = FakeNotificationsApi(updatedAt: 1000);
      await _open(t, _app(api, start: '/settings/notifications'));
      api
        ..failures['update'] = settingsConflict()
        ..failOnce.add('update');
      // The other device switched Bills due off meanwhile.
      api.enabled['bill_due'] = false;
      await t.tap(find.descendant(of: find.byKey(const Key('switch-budget_near')), matching: find.byType(Switch)));
      await t.pumpAndSettle();
      expect(find.text(changedElsewhereText), findsOneWidget);
      Switch sw(String k) => t.widget<Switch>(find.descendant(of: find.byKey(Key('switch-$k')), matching: find.byType(Switch)));
      expect(sw('budget_near').value, isTrue, reason: 'not saved: back to what the server has');
      expect(sw('bill_due').value, isFalse, reason: 'the latest from the server');
    });

    testWidgets('offline says the change is not saved and offers to keep it', (t) async {
      final api = FakeNotificationsApi()..failures['update'] = const ApiException(code: 'NETWORK', message: '');
      await _open(t, _app(api, start: '/settings/notifications'));
      await t.tap(find.descendant(of: find.byKey(const Key('switch-bill_due')), matching: find.byType(Switch)));
      await t.pumpAndSettle();
      expect(find.text("You're offline. Your change isn't saved yet."), findsOneWidget);
      expect(find.text('Save when back'), findsOneWidget);
      expect(t.widget<Switch>(find.descendant(of: find.byKey(const Key('switch-bill_due')), matching: find.byType(Switch))).value, isTrue);
    });

    testWidgets('a refused save says why', (t) async {
      final api = FakeNotificationsApi()..failures['update'] = const ApiException(code: 'VALIDATION_ERROR', message: 'Send at least one switch.', status: 400);
      await _open(t, _app(api, start: '/settings/notifications'));
      await t.tap(find.descendant(of: find.byKey(const Key('switch-bill_due')), matching: find.byType(Switch)));
      await t.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('loading failed: error state with Retry', (t) async {
      final api = FakeNotificationsApi()
        ..failures['settings'] = const ApiException(code: 'INTERNAL_ERROR', message: 'x', status: 500)
        ..failOnce.add('settings');
      await _open(t, _app(api, start: '/settings/notifications'));
      expect(find.text('Retry'), findsOneWidget);
      await t.tap(find.text('Retry'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('switch-bill_due')), findsOneWidget);
    });

    testWidgets('fits 200% text in dark', (t) async {
      await _open(t, _app(FakeNotificationsApi(), start: '/settings/notifications', scale: 2, brightness: Brightness.dark));
      expect(t.takeException(), isNull);
    });
  });
}

class _Unread extends HasUnread {
  @override
  bool build() => true;
}

/// An API whose first page waits for [gate].
class _Slow extends FakeNotificationsApi {
  _Slow(this.gate);
  final Future<void> gate;
  @override
  Future<NotificationPage> list({String? cursor}) async {
    await gate;
    return super.list(cursor: cursor);
  }
}
