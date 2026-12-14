// Every path that is in use today must keep resolving after a navigation change: a renamed page keeps a redirect from
// its old path. Widget deep links (`/plan/budgets`, `/activity`) and in-app pushes are in this list too.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trace_money/app.dart';
import 'package:trace_money/core/accounts.dart';
import 'package:trace_money/core/platform_capabilities.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/router.dart';
import 'package:trace_money/shared/screen_error.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

/// Signed in: opening [from] ends on [lands] (the same path unless a redirect moves it).
const _signedIn = <(String from, String lands)>[
  ('/home', '/home'),
  ('/activity', '/activity'),
  ('/accounts', '/accounts'),
  ('/review', '/review'),
  ('/weekly-review', '/weekly-review'),
  ('/weekly-review?week=2026-12-07', '/weekly-review?week=2026-12-07'),
  ('/weekly-review?week=junk', '/weekly-review?week=junk'), // a bad week opens the running week
  ('/plan', '/plan'),
  ('/plan/budgets', '/plan/budgets'),
  ('/plan/recurring', '/plan/recurring'),
  ('/plan/trends', '/plan/trends'),
  ('/accounts/cards', '/accounts/cards'),
  ('/accounts/cards/acc2', '/accounts/cards/acc2'),
  ('/notifications', '/notifications'),
  ('/settings', '/settings'),
  ('/settings/rationale/sms', '/settings/rationale/sms'),
  ('/settings/rationale/notification', '/settings/rationale/notification'),
  ('/settings/rationale/alerts', '/home'), // the phone alerts page is gone: an old link lands on Home
  ('/settings/notifications', '/settings/notifications'),
  ('/settings/bank-messages', '/settings/bank-messages'),
  ('/settings/bank-apps', '/settings/bank-apps'),
  ('/settings/senders', '/settings/senders'),
  ('/settings/categories', '/settings/categories'),
  ('/settings/battery', '/settings/battery'),
  ('/settings/check', '/settings/check'),
  ('/settings/unmatched', '/settings/unmatched'),
  ('/design-system', '/design-system'),
  // Old links that now redirect.
  ('/plan/accounts', '/accounts'),
  ('/plan/credit-cards', '/accounts/cards'),
  ('/plan/credit-cards/acc2', '/accounts/cards/acc2'),
  ('/welcome', '/home'),
  ('/sign-in', '/home'),
  ('/sign-up', '/home'),
  // "Sign in again" from a rejected session stays on the form.
  ('/sign-in?again=1', '/sign-in?again=1'),
  ('/sign-up?again=1', '/sign-up?again=1'),
];

/// Every route pattern the router declares, joined from its parents (`/plan` + `budgets`).
Set<String> _patterns(List<RouteBase> routes, [String parent = '']) {
  final out = <String>{};
  for (final r in routes) {
    if (r is GoRoute) {
      final full = r.path.startsWith('/') ? r.path : '${parent == '/' ? '' : parent}/${r.path}';
      out.add(full);
      out.addAll(_patterns(r.routes, full));
    } else if (r is StatefulShellRoute) {
      for (final b in r.branches) {
        out.addAll(_patterns(b.routes, parent));
      }
    } else {
      out.addAll(_patterns(r.routes, parent));
    }
  }
  return out;
}

Widget _app({bool signedIn = true, bool seenTour = true}) => ProviderScope(
  overrides: [
    ...defaultOverrides(FakeNative(connected: signedIn)),
    sessionProvider.overrideWith(() => Session(signedIn)),
    onboardingDoneProvider.overrideWith(() => OnboardingDone(seenTour)),
    managedAccountsProvider.overrideWith((ref) async => accountsFixture),
    platformCapabilitiesProvider.overrideWithValue(const PlatformCapabilities()),
  ],
  retry: (_, _) => null,
  child: const TraceApp(),
);

GoRouter _router(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider);

String _at(GoRouter r) => r.routerDelegate.currentConfiguration.uri.toString();

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (from, lands) in _signedIn) {
    testWidgets('signed in: $from resolves to $lands', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      final router = _router(tester);
      router.go(from);
      await tester.pumpAndSettle();
      expect(_at(router), lands);
      expect(find.byType(NotFoundScreen), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('/plan is a tab: its tools are pushed over it and back returns to it', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    final router = _router(tester);
    router.go('/plan');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tabBar')), findsOneWidget, reason: 'Plan has the tab bar');
    for (final path in ['/plan/budgets', '/plan/recurring', '/plan/trends']) {
      router.push(path);
      await tester.pumpAndSettle();
      expect(find.byType(PlanScreen), findsNothing, reason: '$path opened');
      expect(find.byKey(const Key('tabBar')), findsNothing, reason: '$path is over the tabs');
      router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(PlanScreen), findsOneWidget, reason: 'back from $path');
    }
  });

  testWidgets('Accounts is a tab: Credit cards and a card are pushed over it and back returns to it', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    final router = _router(tester);
    router.go('/accounts');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tabBar')), findsOneWidget);
    for (final path in ['/accounts/cards', '/accounts/cards/acc2']) {
      router.push(path);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tabBar')), findsNothing, reason: '$path is over the tabs');
      router.pop();
      await tester.pumpAndSettle();
    }
    expect(_at(router), '/accounts');
    expect(find.byKey(const Key('tabBar')), findsOneWidget);
  });

  testWidgets('a tool opened from Home (a deep link) closes back to where it came from', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    final router = _router(tester);
    router.push('/plan/recurring');
    await tester.pumpAndSettle();
    router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(NotFoundScreen), findsNothing);
  });

  testWidgets('Bank messages needs a phone that can capture: otherwise it lands on Home', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...defaultOverrides(FakeNative()),
          sessionProvider.overrideWith(() => Session(true)),
          onboardingDoneProvider.overrideWith(() => OnboardingDone(true)),
          managedAccountsProvider.overrideWith((ref) async => accountsFixture),
          platformCapabilitiesProvider.overrideWithValue(const PlatformCapabilities.basic()),
        ],
        retry: (_, _) => null,
        child: const TraceApp(),
      ),
    );
    await tester.pumpAndSettle();
    final router = _router(tester);
    router.go('/settings/bank-messages');
    await tester.pumpAndSettle();
    expect(_at(router), '/home');
  });

  testWidgets('a path the app does not have shows the not-found page, not go_router\'s own', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    _router(tester).go('/no-such-page');
    await tester.pumpAndSettle();
    expect(find.byType(NotFoundScreen), findsOneWidget);
  });

  testWidgets('signed out: every page but the auth ones lands on sign-in; first run lands on the tour', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(_app(signedIn: false));
    await tester.pumpAndSettle();
    final router = _router(tester);
    for (final path in ['/home', '/plan/budgets', '/settings', '/review', '/accounts']) {
      router.go(path);
      await tester.pumpAndSettle();
      expect(_at(router), '/sign-in', reason: path);
    }
    router.go('/sign-up');
    await tester.pumpAndSettle();
    expect(_at(router), '/sign-up');
    router.go('/welcome');
    await tester.pumpAndSettle();
    expect(_at(router), '/sign-in', reason: 'the tour is shown once');
  });

  testWidgets('first run (tour not seen): any page lands on the tour', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(_app(signedIn: false, seenTour: false));
    await tester.pump(const Duration(seconds: 1));
    final router = _router(tester);
    router.go('/home');
    await tester.pump(const Duration(seconds: 1));
    expect(_at(router), '/welcome');
  });

  testWidgets('every route the router declares is in the table above', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    final declared = _patterns(_router(tester).configuration.routes);
    // `:id` and `:channel` stand for a real value in the table.
    final known = {
      '/welcome',
      '/sign-in',
      '/sign-up',
      for (final (from, _) in _signedIn) from.split('?').first.replaceAll('/acc2', '/:id').replaceAllMapped(
        RegExp(r'/rationale/\w+'),
        (_) => '/rationale/:channel',
      ),
    };
    expect(declared.difference(known), isEmpty, reason: 'add the new route to the table (and its redirect when renamed)');
    expect(known.difference(declared).difference({'/plan/accounts', '/plan/credit-cards', '/plan/credit-cards/:id'}), isEmpty, reason: 'a path in the table is gone');
  });
}
