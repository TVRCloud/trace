import 'dart:async';

import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/notifications_api.dart';
import 'package:trace_money/core/notifications.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/refunds.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/shared/account_reset.dart';
import 'package:trace_money/app.dart';
import 'package:trace_money/features/accounts/accounts_screen.dart';
import 'package:trace_money/features/activity/activity_screen.dart';
import 'package:trace_money/features/analytics/analytics_screen.dart';
import 'package:trace_money/features/backup/backup_screen.dart';
import 'package:trace_money/features/bills/bills_screen.dart';
import 'package:trace_money/features/budgets/budgets_screen.dart';
import 'package:trace_money/features/connect/connect_screen.dart';
import 'package:trace_money/features/bank_sync/bank_sync_screen.dart';
import 'package:trace_money/features/data/data_screen.dart';
import 'package:trace_money/features/data/export_screen.dart';
import 'package:trace_money/features/data/import_screen.dart';
import 'package:trace_money/features/anomalies/anomalies_screen.dart';
import 'package:trace_money/features/household/household_screen.dart';
import 'package:trace_money/features/rules/rules_screen.dart';
import 'package:trace_money/features/goals/goals_screen.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/features/loans/loans_screen.dart';
import 'package:trace_money/features/net_worth/net_worth_screen.dart';
import 'package:trace_money/features/notifications/notifications_screen.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/features/recurring/recurring_screen.dart';
import 'package:trace_money/features/review/review_screen.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/features/sinking_funds/sinking_funds_screen.dart';
import 'package:trace_money/shared/alerts_bell.dart';
import 'package:trace_money/shared/premium.dart';
import 'package:trace_money/shared/profile_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trace_money/theme/app_theme.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

/// Answers the inbox like the server, counting the calls; [unread] of [total] are unread.
class _Inbox {
  _Inbox({this.unread = 2, this.failWith});
  int unread;
  Object? failWith;
  int calls = 0;

  NotificationsApi get api =>
      NotificationsApi((method, path, {body, idempotencyKey}) async {
        calls++;
        final f = failWith;
        if (f != null) throw f;
        return {
          'items': [
            for (var i = 0; i < unread; i++)
              {
                '_id': 'n$i',
                'type': 'budget_alert',
                'title': 'Food budget at 84%',
                'body': 'You have used 84% of your food budget.',
                'isRead': false,
                'createdAt': DateTime.now().toUtc().toIso8601String(),
              },
          ],
          'total': unread,
          'unreadCount': unread,
          'skip': 0,
          'limit': 30,
        };
      });
}

Finder get _bell => find.byWidgetPredicate(
  (w) => w is IconButton && (w.tooltip ?? '').startsWith('Alerts'),
  description: 'the Alerts bell',
);

Widget _app(
  Widget screen,
  _Inbox inbox, {
  Brightness brightness = Brightness.light,
  double scale = 1,
}) => harness(
  screen: screen,
  brightness: brightness,
  textScale: scale,
  native: FakeNative(),
  extra: [
    notificationsApiProvider.overrideWithValue(inbox.api),
    sessionProvider.overrideWith(() => Session(true)),
    refundSuggestionsProvider.overrideWith((ref) async => []),
  ],
);

void main() {
  group('AlertsBell', () {
    testWidgets('says how many are unread, with a badge dot', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(_app(const BudgetsScreen(), _Inbox(unread: 3)));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byTooltip('Alerts, 3 unread'), findsOneWidget);
      final badge = tester.widget<Badge>(
        find.ancestor(of: _bell, matching: find.byType(Badge)).first,
      );
      expect(badge.isLabelVisible, isTrue);
    });

    testWidgets('with nothing unread it is plain "Alerts" and has no badge', (
      tester,
    ) async {
      usePhone(tester);
      await tester.pumpWidget(_app(const BudgetsScreen(), _Inbox(unread: 0)));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byTooltip('Alerts'), findsOneWidget);
      final badge = tester.widget<Badge>(
        find.ancestor(of: _bell, matching: find.byType(Badge)).first,
      );
      expect(badge.isLabelVisible, isFalse);
    });

    testWidgets(
      'an older server (404) or an offline phone: the bell stays, no badge, no error',
      (tester) async {
        usePhone(tester);
        for (final error in [
          const ApiException(
            code: 'HTTP_404',
            message: 'Not found',
            status: 404,
          ),
          const ApiException(code: 'NETWORK', message: 'offline', status: 0),
        ]) {
          await tester.pumpWidget(
            _app(const BudgetsScreen(), _Inbox(failWith: error)),
          );
          await tester.pump(const Duration(seconds: 1));
          expect(find.byTooltip('Alerts'), findsOneWidget);
          final badge = tester.widget<Badge>(
            find.ancestor(of: _bell, matching: find.byType(Badge)).first,
          );
          expect(badge.isLabelVisible, isFalse);
          expect(tester.takeException(), isNull);
          expect(find.byType(SnackBar), findsNothing);
        }
      },
    );

    testWidgets(
      'the target is at least 44dp and the bell is the right-most button',
      (tester) async {
        usePhone(tester);
        await tester.pumpWidget(_app(const NetWorthScreen(), _Inbox()));
        await tester.pump(const Duration(seconds: 1));
        final size = tester.getSize(_bell);
        expect(size.width, greaterThanOrEqualTo(44));
        expect(size.height, greaterThanOrEqualTo(44));
        final others = find.byWidgetPredicate(
          (w) => w is IconButton && w.tooltip == 'Add an asset',
        );
        if (others.evaluate().isNotEmpty) {
          expect(
            tester.getCenter(_bell).dx,
            greaterThan(tester.getCenter(others).dx),
          );
        }
      },
    );

    testWidgets(
      'a tap opens Alerts on top and going back returns to the same screen',
      (tester) async {
        usePhone(tester);
        final router = GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const BudgetsScreen()),
            GoRoute(
              path: alertsRoute,
              builder: (_, _) => const NotificationsScreen(),
            ),
          ],
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ...defaultOverrides(FakeNative()),
              notificationsApiProvider.overrideWithValue(_Inbox().api),
            ],
            retry: (_, _) => null,
            child: MaterialApp.router(
              theme: buildTheme(Brightness.light),
              routerConfig: router,
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 1));
        final before = tester.state(find.byType(BudgetsScreen));
        await tester.tap(_bell);
        await tester.pumpAndSettle();
        expect(find.byType(NotificationsScreen), findsOneWidget);
        expect(_bell, findsNothing, reason: 'Alerts has no bell of its own');
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.byType(NotificationsScreen), findsNothing);
        expect(
          tester.state(find.byType(BudgetsScreen)),
          same(before),
          reason: 'same screen, state intact',
        );
      },
    );
  });

  group('which screens have the bell', () {
    // The bell is on by default; Profile (the old Settings) and its pages, and Alerts itself opt out.
    final withBell = <String, Widget>{
      'Overview': const HomeScreen(),
      'Activity': const ActivityScreen(),
      'Review': const ReviewScreen(),
      'Plan': const PlanScreen(),
      'Budgets': const BudgetsScreen(),
      'Goals': const GoalsScreen(),
      'Loans': const LoansScreen(),
      'Accounts': const AccountsScreen(),
      'Analytics': const AnalyticsScreen(),
      'Recurring': const RecurringScreen(),
      'Bills': const BillsScreen(),
      'Net worth': const NetWorthScreen(),
      'Sinking funds': const SinkingFundsScreen(),
    };
    final without = <String, Widget>{
      'Profile': const SettingsScreen(),
      'Alerts': const NotificationsScreen(),
      'Settings > Data': const DataScreen(),
      'Settings > Backup': const BackupScreen(),
      'Settings > Export': const ExportScreen(),
      'Settings > Import': const ImportScreen(),
      'Settings > Rules': const RulesScreen(),
      'Settings > Bank sync': const BankSyncScreen(),
      'Settings > Household': const HouseholdScreen(),
      'Settings > Unusual spending': const AnomaliesScreen(),
      'Connect': const ConnectScreen(),
    };

    for (final e in withBell.entries) {
      testWidgets('${e.key} has it', (tester) async {
        usePhone(tester);
        await tester.pumpWidget(_app(e.value, _Inbox()));
        await tester.pump(const Duration(seconds: 1));
        expect(_bell, findsOneWidget);
      });
    }
    for (final e in without.entries) {
      testWidgets('${e.key} does not', (tester) async {
        usePhone(tester);
        await tester.pumpWidget(_app(e.value, _Inbox()));
        await tester.pump(const Duration(seconds: 1));
        expect(_bell, findsNothing);
      });
    }

    testWidgets('Overview has the bell and the avatar, the avatar last', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(_app(const HomeScreen(), _Inbox()));
      await tester.pump(const Duration(seconds: 1));
      final avatar = find.byType(ProfileButton);
      expect(_bell, findsOneWidget);
      expect(avatar, findsOneWidget);
      expect(find.byTooltip('Profile'), findsOneWidget);
      expect(tester.getCenter(avatar).dx, greaterThan(tester.getCenter(_bell).dx));
      expect(find.text('Add transaction'), findsNothing, reason: 'adding is the New entry button beside the tabs');
    });

    testWidgets('a scaffold can opt out with one flag', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        _app(
          const DetailScaffold(
            title: 'Quiet',
            showAlertsBell: false,
            children: [],
          ),
          _Inbox(),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(_bell, findsNothing);
      await tester.pumpWidget(
        _app(const DetailScaffold(title: 'Loud', children: []), _Inbox()),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(_bell, findsOneWidget);
    });
  });

  group('large text', () {
    final crowded = <String, Widget>{
      'Net worth (add and bell)': const NetWorthScreen(),
      'Activity (add and bell)': const ActivityScreen(),
      'Sinking funds (long title)': const SinkingFundsScreen(),
      'Budgets': const BudgetsScreen(),
    };
    for (final e in crowded.entries) {
      for (final (brightness, scale) in variants) {
        testWidgets('${e.key} fits at ${scale}x in $brightness', (
          tester,
        ) async {
          usePhone(tester, logical: const Size(320, 700));
          await tester.pumpWidget(
            _app(e.value, _Inbox(), brightness: brightness, scale: scale),
          );
          await tester.pump(const Duration(seconds: 1));
          expect(tester.takeException(), isNull);
          expect(_bell, findsOneWidget);
          final box = tester.getRect(_bell);
          expect(box.right, lessThanOrEqualTo(320));
          expect(box.left, greaterThanOrEqualTo(0));
        });
      }
    }
  });

  group('the count is kept app-wide', () {
    ProviderContainer make(_Inbox inbox) {
      final c = ProviderContainer(
        overrides: [
          notificationsApiProvider.overrideWithValue(inbox.api),
          sessionProvider.overrideWith(() => Session(true)),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test(
      'a realtime notifications event reloads it once it is alive',
      () async {
        final inbox = _Inbox(unread: 1);
        final c = make(inbox);
        c.listen(unreadNotificationsProvider, (_, _) {});
        await c.read(notificationsProvider.future);
        expect(c.read(unreadNotificationsProvider), 1);
        inbox.unread = 4;
        final d = RealtimeDispatcher(
          c.read(_refProbe),
          debounce: const Duration(milliseconds: 5),
        );
        d.request([Resource.notifications]);
        await Future<void>.delayed(const Duration(milliseconds: 60));
        await c.read(notificationsProvider.future);
        expect(c.read(unreadNotificationsProvider), 4);
        expect(inbox.calls, 2);
      },
    );

    test('coming back to the app (a full refresh) reloads it', () async {
      final inbox = _Inbox(unread: 1);
      final c = make(inbox);
      c.listen(unreadNotificationsProvider, (_, _) {});
      await c.read(notificationsProvider.future);
      inbox.unread = 5;
      RealtimeDispatcher(
        c.read(_refProbe),
        debounce: const Duration(milliseconds: 5),
      ).requestFull();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await c.read(notificationsProvider.future);
      expect(c.read(unreadNotificationsProvider), 5);
    });

    test('an old server leaves the count at zero, nothing thrown', () async {
      final c = make(
        _Inbox(
          failWith: const ApiException(
            code: 'HTTP_404',
            message: '',
            status: 404,
          ),
        ),
      );
      c.listen(unreadNotificationsProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(c.read(unreadNotificationsProvider), 0);
    });

    for (final replaceKey in [false, true]) {
      testWidgets(
        '${replaceKey ? 'a new key' : 'Disconnect then another account'}: the old account badge is gone, even if the new load fails',
        (tester) async {
          usePhone(tester);
          final inbox = _Inbox(unread: 2);
          late ProviderContainer container;
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                ...defaultOverrides(FakeNative()),
                notificationsApiProvider.overrideWithValue(inbox.api),
                sessionProvider.overrideWith(() => Session(true)),
              ],
              retry: (_, _) => null,
              child: Consumer(
                builder: (context, ref, _) {
                  container = ProviderScope.containerOf(context);
                  return const ExpenseCompanionApp();
                },
              ),
            ),
          );
          await tester.pump(const Duration(seconds: 1));
          expect(
            container.read(unreadNotificationsProvider),
            2,
            reason: 'account A has two unread',
          );

          // Account B cannot be read (offline or an older server).
          inbox.failWith = const ApiException(
            code: 'HTTP_404',
            message: '',
            status: 404,
          );
          if (replaceKey) {
            resetAccountData(container);
          } else {
            container.read(sessionProvider.notifier).set(false);
            await tester.pump(const Duration(seconds: 1));
            expect(
              container.read(unreadNotificationsProvider),
              0,
              reason: 'signed out: no count',
            );
            container.read(sessionProvider.notifier).set(true);
          }
          await tester.pump(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
          expect(
            container.read(unreadNotificationsProvider),
            0,
            reason: 'no badge from the previous account',
          );
          await tester.pumpWidget(const SizedBox());
        },
      );
    }

    test('while the new account loads, the old count is not shown', () async {
      final inbox = _Inbox(unread: 2);
      final gate = Completer<void>();
      var held = false;
      final api = NotificationsApi((method, path, {body, idempotencyKey}) async {
        if (held) await gate.future;
        return {'items': [], 'total': 2, 'unreadCount': inbox.unread, 'skip': 0, 'limit': 30};
      });
      final c = ProviderContainer(
        overrides: [notificationsApiProvider.overrideWithValue(api), sessionProvider.overrideWith(() => Session(true))],
      );
      addTearDown(c.dispose);
      c.listen(unreadNotificationsProvider, (_, _) {});
      await c.read(notificationsProvider.future);
      expect(c.read(unreadNotificationsProvider), 2);
      held = true;
      resetAccountData(c);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(c.read(unreadNotificationsProvider), 0, reason: 'the new load is still pending');
      gate.complete();
    });

    testWidgets(
      'signed in, the app loads it at start; signed out, it does not',
      (tester) async {
        usePhone(tester);
        final inbox = _Inbox(unread: 2);
        for (final signedIn in [true, false]) {
          inbox.calls = 0;
          late ProviderContainer container;
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                ...defaultOverrides(FakeNative()),
                notificationsApiProvider.overrideWithValue(inbox.api),
                sessionProvider.overrideWith(() => Session(signedIn)),
              ],
              retry: (_, _) => null,
              child: Consumer(
                builder: (context, ref, _) {
                  container = ProviderScope.containerOf(context);
                  return const ExpenseCompanionApp();
                },
              ),
            ),
          );
          await tester.pump(const Duration(seconds: 1));
          if (signedIn) {
            expect(container.read(unreadNotificationsProvider), 2);
            expect(inbox.calls, greaterThan(0));
          } else {
            expect(inbox.calls, 0);
          }
          await tester.pumpWidget(const SizedBox());
        }
      },
    );
  });
}

final _refProbe = Provider<Ref>((ref) => ref);
