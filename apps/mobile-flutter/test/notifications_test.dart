import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/budgets_api.dart' show isOldServer;
import 'package:trace_money/core/api/notifications_api.dart';
import 'package:trace_money/core/notifications.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/features/notifications/notifications_screen.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trace_money/theme/app_theme.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

Map<String, Object?> doc(
  String id, {
  String type = 'budget_alert',
  String title = 'Food budget at 84%',
  String body = 'You have used 84% of your food budget.',
  bool read = false,
  DateTime? at,
  Map<String, Object?>? meta,
}) => {
  '_id': id,
  'type': type,
  'title': title,
  'body': body,
  'isRead': read,
  'createdAt': (at ?? DateTime.now()).toUtc().toIso8601String(),
  'meta': ?meta,
};

typedef Call = ({String method, String path, Object? body, String? key});

/// Answers like the server: a list with counts, PATCH and read-all update it.
class FakeServer {
  FakeServer(List<Map<String, Object?>> items)
    : items = [
        for (final i in items) {...i},
      ];
  final List<Map<String, Object?>> items;
  final calls = <Call>[];
  Object? failWith;
  int? total;

  Future<Object?> call(
    String method,
    String path, {
    Object? body,
    String? idempotencyKey,
  }) async {
    calls.add((method: method, path: path, body: body, key: idempotencyKey));
    if (method != 'GET') {
      expect(
        idempotencyKey,
        isNotNull,
        reason: 'every write carries an idempotency key',
      );
    }
    final f = failWith;
    if (f != null) throw f;
    switch (method) {
      case 'GET':
        final uri = Uri.parse(path);
        final skip = int.parse(uri.queryParameters['skip'] ?? '0');
        final limit = int.parse(uri.queryParameters['limit'] ?? '20');
        final page = items.skip(skip).take(limit).toList();
        return {
          'items': page,
          'total': total ?? items.length,
          'unreadCount': items.where((i) => i['isRead'] != true).length,
          'skip': skip,
          'limit': limit,
        };
      case 'PATCH':
        final id = path.split('/').last;
        items.firstWhere((i) => i['_id'] == id)['isRead'] =
            (body! as Map)['isRead'];
        return {'_id': id};
      default:
        for (final i in items) {
          i['isRead'] = true;
        }
        return {'allRead': true};
    }
  }
}

Widget app(
  FakeServer s, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool noAnimations = false,
}) => harness(
  screen: const NotificationsScreen(),
  brightness: brightness,
  textScale: scale,
  disableAnimations: noAnimations,
  native: FakeNative(),
  extra: [notificationsApiProvider.overrideWithValue(NotificationsApi(s.call))],
);

void main() {
  group('NotificationsApi', () {
    test('lists a page with its counts', () async {
      final s = FakeServer([doc('1'), doc('2', read: true)]);
      final page = await NotificationsApi(s.call).list(skip: 0, limit: 30);
      expect(
        s.calls.single.path,
        '/api/integrations/notifications?skip=0&limit=30',
      );
      expect(page.items.map((n) => n.id), ['1', '2']);
      expect(page.unreadCount, 1);
      expect(page.total, 2);
      expect(page.hasMore, isFalse);
    });

    test('maps the server types to kinds, and an unknown one still shows', () {
      expect(kindOf('budget_alert'), NotificationKind.budget);
      expect(kindOf('goal_reached'), NotificationKind.goal);
      expect(kindOf('loan_due'), NotificationKind.loan);
      expect(kindOf('credit_due'), NotificationKind.creditDue);
      expect(kindOf('credit_overdue'), NotificationKind.creditOverdue);
      expect(kindOf('emi_due'), NotificationKind.emi);
      expect(kindOf('something_new'), NotificationKind.other);
      final n = AppNotification.fromJson(doc('9', type: 'something_new'));
      expect(n.kind, NotificationKind.other);
    });

    test('a row with no id or title is a bad response', () {
      expect(
        () => AppNotification.fromJson({'title': 't'}),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => AppNotification.fromJson({'_id': 'x'}),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => NotificationsPage.fromJson({'items': 'no'}),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => NotificationsPage.fromJson(null),
        throwsA(isA<ApiException>()),
      );
    });

    test('counts come from the rows when the server leaves them out', () {
      final page = NotificationsPage.fromJson({
        'items': [doc('1'), doc('2', read: true)],
      });
      expect(page.total, 2);
      expect(page.unreadCount, 1);
    });

    test('mark read and read-all are writes with an Idempotency-Key', () async {
      final s = FakeServer([doc('1')]);
      final api = NotificationsApi(s.call);
      await api.setRead('1', true, idempotencyKey: 'k1');
      await api.readAll(idempotencyKey: 'k2');
      expect(s.calls[0].method, 'PATCH');
      expect(s.calls[0].path, '/api/integrations/notifications/1');
      expect(s.calls[0].body, {'isRead': true});
      expect(s.calls[0].key, 'k1');
      expect(s.calls[1].method, 'POST');
      expect(s.calls[1].path, '/api/integrations/notifications/read-all');
      expect(s.calls[1].key, 'k2');
    });

    test('an old server (404 without NOT_FOUND) is recognised', () {
      expect(
        isOldServer(
          const ApiException(code: 'HTTP_404', message: '', status: 404),
        ),
        isTrue,
      );
    });
  });

  group('NotificationsNotifier', () {
    ProviderContainer make(FakeServer s) {
      final c = ProviderContainer(
        overrides: [
          notificationsApiProvider.overrideWithValue(NotificationsApi(s.call)),
          sessionProvider.overrideWith(() => Session(true)),
        ],
      );
      addTearDown(c.dispose);
      // The app listens to the count while signed in, which keeps the inbox alive.
      c.listen(unreadNotificationsProvider, (_, _) {});
      return c;
    }

    test(
      'marking one read shows at once, lowers the count and calls the server',
      () async {
        final s = FakeServer([doc('1'), doc('2')]);
        final c = make(s);
        await c.read(notificationsProvider.future);
        final n = c.read(notificationsProvider).value!.items.first;
        final done = c.read(notificationsProvider.notifier).setRead(n, true);
        expect(
          c.read(notificationsProvider).value!.unreadCount,
          1,
          reason: 'before the server answers',
        );
        await done;
        expect(s.items.first['isRead'], isTrue);
        expect(c.read(unreadNotificationsProvider), 1);
      },
    );

    test('a failed write puts the row back and throws', () async {
      final s = FakeServer([doc('1')]);
      final c = make(s);
      await c.read(notificationsProvider.future);
      s.failWith = const ApiException(code: 'NETWORK', message: 'offline');
      final n = c.read(notificationsProvider).value!.items.first;
      await expectLater(
        c.read(notificationsProvider.notifier).setRead(n, true),
        throwsA(isA<ApiException>()),
      );
      expect(c.read(notificationsProvider).value!.unreadCount, 1);
      expect(c.read(notificationsProvider).value!.items.first.isRead, isFalse);
    });

    test(
      'mark all read clears the count, and puts it back if the server refuses',
      () async {
        final s = FakeServer([doc('1'), doc('2')]);
        final c = make(s);
        await c.read(notificationsProvider.future);
        await c.read(notificationsProvider.notifier).markAllRead();
        expect(c.read(unreadNotificationsProvider), 0);
        expect(s.calls.last.path, endsWith('/read-all'));

        final s2 = FakeServer([doc('1'), doc('2')]);
        final c2 = make(s2);
        await c2.read(notificationsProvider.future);
        s2.failWith = const ApiException(code: 'NETWORK', message: 'offline');
        await expectLater(
          c2.read(notificationsProvider.notifier).markAllRead(),
          throwsA(isA<ApiException>()),
        );
        expect(c2.read(unreadNotificationsProvider), 2);
      },
    );

    test('load more adds the next page and never doubles a row', () async {
      final s = FakeServer([for (var i = 0; i < 35; i++) doc('n$i')]);
      final c = make(s);
      final first = await c.read(notificationsProvider.future);
      expect(first.items.length, 30);
      expect(first.hasMore, isTrue);
      await c.read(notificationsProvider.notifier).loadMore();
      final page = c.read(notificationsProvider).value!;
      expect(page.items.length, 35);
      expect(page.items.map((n) => n.id).toSet().length, 35);
      expect(page.hasMore, isFalse);
    });

    test('the unread count never goes below zero', () async {
      final s = FakeServer([doc('1')]);
      final c = make(s);
      await c.read(notificationsProvider.future);
      final n = c.read(notificationsProvider).value!.items.first;
      await c.read(notificationsProvider.notifier).setRead(n, true);
      await c
          .read(notificationsProvider.notifier)
          .setRead(n.withRead(true), false);
      expect(c.read(unreadNotificationsProvider), 1);
    });
  });

  test('a notifications event reloads the inbox once it has been opened', () async {
    final s = FakeServer([doc('1')]);
    final c = ProviderContainer(
      overrides: [notificationsApiProvider.overrideWithValue(NotificationsApi(s.call)), sessionProvider.overrideWith(() => Session(true))],
    );
    addTearDown(c.dispose);
    final d = c.read(realtimeDispatcherProvider);
    // Not opened yet: nothing to refresh, no request.
    d.request({Resource.notifications}, delay: Duration.zero);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(s.calls, isEmpty);
    final sub = c.listen(notificationsProvider, (_, _) {});
    addTearDown(sub.close);
    await c.read(notificationsProvider.future);
    s.items.add(doc('2'));
    d.request({Resource.notifications}, delay: Duration.zero);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final page = await c.read(notificationsProvider.future);
    expect(page.items.length, 2);
    expect(c.read(unreadNotificationsProvider), 2);
  });

  group('screen', () {
    testWidgets(
      'groups by day, shows unread first look and the unread figure',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1000));
        final now = DateTime.now();
        final s = FakeServer([
          doc('1', title: 'Food budget at 84%', at: now),
          doc(
            '2',
            title: 'Goal reached: Laptop',
            type: 'goal_reached',
            at: now,
            read: true,
          ),
          doc(
            '3',
            title: 'EMI due in 3 days',
            type: 'emi_due',
            at: now.subtract(const Duration(days: 1)),
          ),
        ]);
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        expect(find.text('Today'), findsOneWidget);
        expect(find.text('Yesterday'), findsOneWidget);
        expect(find.text('Food budget at 84%'), findsOneWidget);
        expect(find.text('Goal reached: Laptop'), findsOneWidget);
        expect(find.text('2'), findsOneWidget, reason: 'two are unread');
        expect(find.text('unread'), findsOneWidget);
      },
    );

    testWidgets('a weekly review alert has a button that opens the review', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final s = FakeServer([
        doc('w', type: 'system', title: 'Your week in review', body: 'You spent less than the week before.', meta: {'kind': 'weekly_review', 'weekStart': '2026-10-12'}),
        doc('o', type: 'system', title: 'Maintenance tonight'),
      ]);
      final router = GoRouter(
        initialLocation: '/screen',
        routes: [
          GoRoute(path: '/screen', builder: (_, _) => const NotificationsScreen()),
          GoRoute(path: '/plan/weekly-review', builder: (_, _) => const Scaffold(body: Text('the weekly review'))),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [...defaultOverrides(FakeNative()), notificationsApiProvider.overrideWithValue(NotificationsApi(s.call))],
          child: MaterialApp.router(theme: buildTheme(Brightness.light), routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Open the weekly review'), findsOneWidget, reason: 'only the weekly alert has it');
      await tester.tap(find.text('Open the weekly review'));
      await tester.pumpAndSettle();
      expect(find.text('the weekly review'), findsOneWidget);
    });

    testWidgets('tapping a new one marks it read and the figure drops', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1000));
      final s = FakeServer([doc('1'), doc('2', title: 'Second')]);
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Food budget at 84%'));
      await tester.pumpAndSettle();
      expect(s.calls.where((c) => c.method == 'PATCH').single.body, {
        'isRead': true,
      });
      expect(find.text('1'), findsOneWidget);
    });

    testWidgets('press and hold turns a read one back to unread', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1000));
      final s = FakeServer([doc('1', read: true)]);
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.text("You're all caught up"), findsOneWidget);
      await tester.longPress(find.text('Food budget at 84%'));
      await tester.pumpAndSettle();
      expect(s.calls.last.body, {'isRead': false});
      expect(find.text('1'), findsOneWidget);
    });

    testWidgets(
      'mark all as read is off with nothing unread and works otherwise',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1000));
        final s = FakeServer([doc('1'), doc('2', title: 'Second')]);
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Mark all as read'));
        await tester.pumpAndSettle();
        expect(s.calls.last.path, endsWith('/read-all'));
        expect(find.text("You're all caught up"), findsOneWidget);
        final before = s.calls.length;
        await tester.tap(
          find.byTooltip('Mark all as read'),
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
        expect(
          s.calls.length,
          before,
          reason: 'the button is off with nothing unread',
        );
      },
    );

    testWidgets('an empty inbox says so', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      await tester.pumpWidget(app(FakeServer([])));
      await tester.pumpAndSettle();
      expect(find.text("You're all caught up"), findsOneWidget);
      expect(find.textContaining('Budget limits'), findsOneWidget);
    });

    testWidgets('an old server gets a clear message, not a crash', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 800));
      final s = FakeServer([])
        ..failWith = const ApiException(
          code: 'HTTP_404',
          message: '',
          status: 404,
        );
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.textContaining('Update the server'), findsOneWidget);
    });

    testWidgets('another failure offers Try again', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      final s = FakeServer([])
        ..failWith = const ApiException(code: 'NETWORK', message: 'x');
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
      s.failWith = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text("You're all caught up"), findsOneWidget);
    });

    testWidgets('Show earlier loads the next page', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final s = FakeServer([
        for (var i = 0; i < 32; i++) doc('n$i', title: 'Alert $i', read: true),
      ]);
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        find.text('Show earlier'),
        find.byType(CustomScrollView),
        const Offset(0, -300),
      );
      await tester.tap(find.text('Show earlier'));
      await tester.pumpAndSettle();
      expect(s.calls.last.path, contains('skip=30'));
      expect(find.text('Show earlier'), findsNothing);
    });

    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('renders in ${b.name} at ${scale}x text without overflow', (
          tester,
        ) async {
          usePhone(tester, logical: const Size(360, 800));
          final now = DateTime.now();
          final s = FakeServer([
            doc(
              '1',
              title: 'Food budget at 84% of your monthly limit',
              body: 'You have used 84% of your October food budget. 1,900 left to spend this month.',
              at: now,
            ),
            doc(
              '2',
              type: 'credit_overdue',
              title: 'Axis Magnus is overdue',
              read: true,
              at: now,
            ),
            doc(
              '3',
              type: 'mystery',
              title: 'Something new',
              at: now.subtract(const Duration(days: 2)),
            ),
          ]);
          await tester.pumpWidget(app(s, brightness: b, scale: scale));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('with animations removed a read change is instant', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1000));
      final s = FakeServer([doc('1')]);
      await tester.pumpWidget(app(s, noAnimations: true));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Food budget at 84%'));
      await tester.pumpAndSettle();
      expect(find.text("You're all caught up"), findsOneWidget);
    });
  });

  group('bell on Plan', () {
    testWidgets('shows the unread count in its label', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 800));
      final s = FakeServer([doc('1'), doc('2', title: 'Second')]);
      await tester.pumpWidget(
        harness(
          screen: const PlanScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            notificationsApiProvider.overrideWithValue(
              NotificationsApi(s.call),
            ),
            sessionProvider.overrideWith(() => Session(true)),
          ],
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.byTooltip('Alerts, 2 unread'), findsOneWidget);
    });
  });
}
