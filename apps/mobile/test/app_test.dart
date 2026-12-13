import 'dart:async';

import 'package:trace_money/app.dart';
import 'package:trace_money/core/app_lock.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/accounts/accounts_screen.dart';
import 'package:trace_money/features/budgets/budgets_screen.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/shared/app_shell.dart' show backClock;
import 'package:trace_money/shared/widgets/rows.dart';
import 'package:trace_money/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

Widget app(FakeNative native, {required bool connected}) => ProviderScope(
  overrides: [
    ...defaultOverrides(native),
    sessionProvider.overrideWith(() => Session(connected)),
  ],
  retry: (_, _) => null,
  child: const TraceApp(),
);

/// Pushes [path] over the tabs, the way the app opens Review, Plan and Profile.
Future<void> push(WidgetTester tester, String path) async {
  GoRouter.of(tester.element(find.byType(Scaffold).first)).push(path);
  await tester.pumpAndSettle();
}

/// Opens Settings from the avatar in the tab root's top bar.
Future<void> openProfile(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('first run lands on sign-in, with no permission prompts', (
    tester,
  ) async {
    usePhone(tester);
    final native = FakeNative(connected: false);
    await tester.pumpWidget(app(native, connected: false));
    await tester.pumpAndSettle();
    expect(find.text('Welcome\nback.'), findsOneWidget);
    expect(find.byKey(const Key('tabBar')), findsNothing);
    expect(
      native.calls.where(
        (c) => c.startsWith('request') || c.startsWith('open'),
      ),
      isEmpty,
    );
  });

  testWidgets(
    'connected: four tabs and New entry, the Review count on Transactions, Review and Settings pushed',
    (tester) async {
      usePhone(tester);
      await tester.pumpWidget(app(FakeNative(), connected: true));
      await tester.pumpAndSettle();
      final bar = find.byKey(const Key('tabBar'));
      expect(bar, findsOneWidget);
      for (final tab in ['Home', 'Transactions', 'Plan', 'Accounts']) {
        expect(
          find.descendant(of: bar, matching: find.byTooltip(tab)),
          findsOneWidget,
        );
      }
      expect(find.byKey(const Key('newEntry')), findsOneWidget);
      expect(find.byTooltip('New entry'), findsOneWidget);
      expect(
        find.descendant(of: bar, matching: find.text('5')),
        findsOneWidget,
        reason: '2 needs review + 3 couldn\'t match',
      );
      expect(find.bySemanticsLabel('Transactions, 5 to review'), findsWidgets);

      await tester.tap(
        find.descendant(of: bar, matching: find.byTooltip('Transactions')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Eva Novak'), findsOneWidget);

      // Review is pushed from the card on Home.
      await tester.tap(
        find.descendant(of: bar, matching: find.byTooltip('Home')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('5 payments to review'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('5 payments to review'));
      await tester.pumpAndSettle();
      expect(find.text('Needs review'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await openProfile(tester);
      await tester.scrollUntilVisible(
        find.text('Sign out'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Sign out'), findsOneWidget);
    },
  );

  testWidgets(
    'press and drag along the tab bar, the tab changes only on release',
    (tester) async {
      usePhone(tester);
      await tester.pumpWidget(app(FakeNative(), connected: true));
      await tester.pumpAndSettle();
      final bar = find.byKey(const Key('tabBar'));
      final home = tester.getCenter(
        find.descendant(of: bar, matching: find.byTooltip('Home')),
      );
      final accounts = tester.getCenter(
        find.descendant(of: bar, matching: find.byTooltip('Accounts')),
      );
      final g = await tester.startGesture(home);
      await tester.pump(const Duration(milliseconds: 100));
      await g.moveTo(Offset((home.dx + accounts.dx) / 2, home.dy));
      await g.moveTo(accounts);
      await tester.pump(const Duration(milliseconds: 100));
      // Still on Home while the finger is down.
      expect(find.byType(AccountsScreen), findsNothing);
      await g.up();
      await tester.pumpAndSettle();
      expect(find.byType(AccountsScreen), findsOneWidget);
    },
  );

  testWidgets(
    'the tab bar slides away scrolling down and returns scrolling up',
    (tester) async {
      usePhone(tester, logical: const Size(360, 560));
      await tester.pumpWidget(app(FakeNative(), connected: true));
      await tester.pumpAndSettle();
      Offset slide() =>
          tester.widget<AnimatedSlide>(find.byType(AnimatedSlide)).offset;
      expect(slide(), Offset.zero);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(slide(), isNot(Offset.zero));
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 120));
      await tester.pumpAndSettle();
      expect(slide(), Offset.zero);
    },
  );

  testWidgets('a plain tap on a tab still switches', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(app(FakeNative(), connected: true));
    await tester.pumpAndSettle();
    final bar = find.byKey(const Key('tabBar'));
    await tester.tap(
      find.descendant(of: bar, matching: find.byTooltip('Transactions')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Eva Novak'), findsOneWidget);
  });

  testWidgets(
    'Overview "See all" opens Transactions with the ledger grouped by day',
    (tester) async {
      usePhone(tester, logical: const Size(400, 1400));
      await tester.pumpWidget(app(FakeNative(), connected: true));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Latest transactions'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Latest transactions'), findsOneWidget);
      await tester.tap(find.text('See all').last);
      await tester.pumpAndSettle();
      expect(find.text('Transactions'), findsWidgets);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
    },
  );

  testWidgets('four tabs fit at 200% text and Plan is a tab', (
    tester,
  ) async {
    usePhone(tester);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    await tester.pumpWidget(app(FakeNative(), connected: true));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('tabBar')),
        matching: find.byTooltip('Plan'),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(PlanScreen), findsOneWidget);
    // Back from the Plan tab returns to Home.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Hi, Amegh'), findsWidgets);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('four tabs and New entry fit the 320-wide bar at ${scale}x text, each tappable', (tester) async {
      usePhone(tester, logical: const Size(320, 640));
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpWidget(app(FakeNative(), connected: true));
      await tester.pumpAndSettle();
      final bar = find.byKey(const Key('tabBar'));
      for (final tab in ['Home', 'Transactions', 'Plan', 'Accounts']) {
        final b = find.descendant(of: bar, matching: find.byTooltip(tab));
        expect(b.hitTestable(), findsOneWidget, reason: tab);
        expect(tester.getSize(b).width, greaterThanOrEqualTo(44), reason: '$tab is a touch target');
      }
      expect(find.byKey(const Key('newEntry')).hitTestable(), findsOneWidget);
      expect(tester.getRect(find.byKey(const Key('newEntry'))).right, lessThanOrEqualTo(320));
      await tester.tap(find.descendant(of: bar, matching: find.byTooltip('Plan')));
      await tester.pumpAndSettle();
      expect(find.byType(PlanScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Plan opens Budgets, and back returns to Plan', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(app(FakeNative(), connected: true));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('tabBar')),
        matching: find.byTooltip('Plan'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Budgets'));
    await tester.pumpAndSettle();
    expect(find.byType(BudgetsScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      find.byType(PlanScreen),
      findsOneWidget,
      reason: 'back on Plan, not Home',
    );
  });

  testWidgets('follows the OS light/dark setting', (tester) async {
    usePhone(tester);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    for (final (mode, bg) in [
      (Brightness.light, AppColors.light.bg),
      (Brightness.dark, AppColors.dark.bg),
    ]) {
      tester.platformDispatcher.platformBrightnessTestValue = mode;
      await tester.pumpWidget(app(FakeNative(), connected: true));
      await tester.pumpAndSettle();
      final ctx = tester.element(find.byKey(const Key('tabBar')));
      expect(Theme.of(ctx).brightness, mode);
      expect(Theme.of(ctx).scaffoldBackgroundColor, bg);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets(
    'switching capture on goes through the rationale, never straight to the OS',
    (tester) async {
      usePhone(tester, logical: const Size(400, 1400));
      final native = FakeNative();
      await tester.pumpWidget(app(native, connected: true));
      await tester.pumpAndSettle();
      await openProfile(tester);
      await tester.tap(find.byKey(const Key('bankMessages')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ListRow, 'Bank SMS'),
          matching: find.byType(Switch),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bank SMS capture'), findsOneWidget);
      expect(native.calls, isNot(contains('requestSmsPermission')));
    },
  );

  group('back button', () {
    Future<List<String>> watchExit(WidgetTester tester) async {
      final exits = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (c) async {
          if (c.method == 'SystemNavigator.pop') exits.add('pop');
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      return exits;
    }

    testWidgets(
      'on Home the first back asks, the second within two seconds exits',
      (tester) async {
        usePhone(tester);
        final exits = await watchExit(tester);
        await tester.pumpWidget(app(FakeNative(), connected: true));
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.text('Press back again to exit'), findsOneWidget);
        expect(exits, isEmpty, reason: 'one press must not exit');
        await tester.pump(const Duration(milliseconds: 600));
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(exits, ['pop']);
      },
    );

    testWidgets(
      'a second press after the window asks again instead of exiting',
      (tester) async {
        usePhone(tester);
        final exits = await watchExit(tester);
        await tester.pumpWidget(app(FakeNative(), connected: true));
        await tester.pumpAndSettle();
        var clock = DateTime(2026, 10, 16, 12);
        backClock = () => clock;
        addTearDown(() => backClock = DateTime.now);
        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(seconds: 3));
        clock = clock.add(const Duration(seconds: 3));
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(exits, isEmpty);
        expect(find.text('Press back again to exit'), findsOneWidget);
        await tester.pumpAndSettle(const Duration(seconds: 3));
      },
    );

    testWidgets('on another tab back returns to Home without a prompt', (
      tester,
    ) async {
      usePhone(tester);
      final exits = await watchExit(tester);
      await tester.pumpWidget(app(FakeNative(), connected: true));
      await tester.pumpAndSettle();
      final bar = find.byKey(const Key('tabBar'));
      await tester.tap(
        find.descendant(of: bar, matching: find.byTooltip('Transactions')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Eva Novak'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Press back again to exit'), findsNothing);
      expect(exits, isEmpty);
      expect(find.text('Hi, Amegh'), findsWidgets);
    });

    testWidgets('while locked, back leaves at once instead of asking', (
      tester,
    ) async {
      usePhone(tester);
      SharedPreferences.setMockInitialValues({'pref.appLock.v1': true});
      final prefs = await SharedPreferences.getInstance();
      final exits = await watchExit(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...defaultOverrides(FakeNative()),
            sessionProvider.overrideWith(() => Session(true)),
            prefsProvider.overrideWithValue(prefs),
            appAuthProvider.overrideWithValue(_NeverAuth()),
          ],
          retry: (_, _) => null,
          child: const TraceApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(exits, ['pop']);
      expect(find.text('Press back again to exit'), findsNothing);
    });

    testWidgets(
      'a pushed screen handles back first, then Settings, then Home',
      (tester) async {
        usePhone(tester);
        final exits = await watchExit(tester);
        await tester.pumpWidget(app(FakeNative(), connected: true));
        await tester.pumpAndSettle();
        await openProfile(tester);
        await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -200));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('bankMessages')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bank apps'));
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          find.text('Bank apps'),
          findsOneWidget,
          reason: 'back at Settings, not exited',
        );
        expect(find.text('Press back again to exit'), findsNothing);
        expect(exits, isEmpty);
        // Bank messages, then Settings, are pushed over the tabs: back closes each, ending on Home.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Bank messages'), findsWidgets, reason: 'back at Settings');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Bank apps'), findsNothing);
        expect(find.text('Hi, Amegh'), findsWidgets);
        expect(find.text('Press back again to exit'), findsNothing);
        expect(exits, isEmpty);
      },
    );

    testWidgets('a page pushed from Plan handles back before the tabs do', (
      tester,
    ) async {
      usePhone(tester);
      final exits = await watchExit(tester);
      await tester.pumpWidget(app(FakeNative(), connected: true));
      await tester.pumpAndSettle();
      final bar = find.byKey(const Key('tabBar'));
      await tester.tap(
        find.descendant(of: bar, matching: find.byTooltip('Transactions')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: bar, matching: find.byTooltip('Plan')),
      );
      await tester.pumpAndSettle();
      await push(tester, '/plan/budgets');
      expect(find.byType(BudgetsScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(PlanScreen), findsOneWidget, reason: 'back on the Plan tab');
      // Back on a tab root other than Home goes to Home, no prompt.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Hi, Amegh'), findsWidgets);
      expect(find.text('Press back again to exit'), findsNothing);
      expect(exits, isEmpty);
    });
  });
}

/// The prompt never answers, so the app stays locked.
class _NeverAuth implements AppAuth {
  @override
  Future<bool> available() async => true;
  @override
  Future<AuthOutcome> authenticate(String reason) =>
      Completer<AuthOutcome>().future;
}
