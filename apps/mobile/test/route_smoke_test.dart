// Gate for any navigation change: every route in lib/router.dart is opened (as the app opens it) at 1x and 2x text,
// light and dark, and must draw its title with no exception and no RenderFlex overflow. The route table test lists
// every path that must keep resolving, so a later rename has to keep a redirect for the old path.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trace_money/app.dart';
import 'package:trace_money/core/accounts.dart';
import 'package:trace_money/core/platform_capabilities.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/auth/auth_screen.dart';
import 'package:trace_money/router.dart';
import 'package:trace_money/shared/screen_error.dart';

import 'helpers/fake_native.dart';
import 'helpers/finders.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

/// The tour loops an animation forever, so it never settles: let it play for a moment instead.
Future<void> _settle(WidgetTester tester, _Route r) =>
    r.seenTour ? tester.pumpAndSettle() : tester.pump(const Duration(seconds: 1));

/// One route: how the app reaches it, and what it must show.
class _Route {
  const _Route(this.path, this.title, {this.pushed = false, this.signedIn = true, this.seenTour = true});

  /// The path handed to the router.
  final String path;

  /// A finder for the screen's title (or, where it has none, its widget).
  final Finder Function() title;

  /// Opened over the tabs with `push` (Review, the Weekly recap, Settings and everything under them), not `go`.
  final bool pushed;
  final bool signedIn;
  final bool seenTour;
}

Finder _text(String s) => find.text(s);
Finder _contains(String s) => find.textContaining(s);

final _routes = <_Route>[
  // Signed out.
  _Route('/welcome', () => _contains('Every bank alert'), signedIn: false, seenTour: false),
  _Route('/sign-in', () => find.byType(AuthScreen), signedIn: false),
  _Route('/sign-up', () => find.byType(AuthScreen), signedIn: false),
  // Tabs (a StatefulShellRoute branch each).
  _Route('/home', () => pageTitle('Home')),
  _Route('/activity', () => _text('Transactions')),
  _Route('/plan', () => _text('Plan')),
  _Route('/accounts', () => _text('Accounts')),
  // Pushed over the tabs.
  _Route('/review', () => _text('Review'), pushed: true),
  _Route('/weekly-review', () => _text('Weekly recap'), pushed: true),
  _Route('/plan/budgets', () => _text('Budgets'), pushed: true),
  _Route('/plan/recurring', () => _text('Bills'), pushed: true),
  _Route('/plan/trends', () => _text('Trends'), pushed: true),
  _Route('/accounts/cards', () => _text('Credit cards'), pushed: true),
  _Route('/accounts/cards/acc2', () => find.byType(Scaffold), pushed: true),
  _Route('/notifications', () => _text('Notifications'), pushed: true),
  _Route('/settings', () => _text('Settings'), pushed: true),
  _Route('/settings/rationale/sms', () => _text('Bank SMS capture'), pushed: true),
  _Route('/settings/rationale/notification', () => _text('Notification capture'), pushed: true),
  _Route('/settings/notifications', () => _text('Notifications'), pushed: true),
  _Route('/settings/bank-messages', () => _text('Bank messages'), pushed: true),
  _Route('/settings/bank-apps', () => _text('Bank apps'), pushed: true),
  _Route('/settings/senders', () => _text('Other senders to read'), pushed: true),
  _Route('/settings/categories', () => _text('Categories'), pushed: true),
  _Route('/settings/battery', () => _text('Keep capture running'), pushed: true),
  _Route('/settings/check', () => _text('Check capture'), pushed: true),
  _Route('/settings/unmatched', () => _text("Messages Trace couldn't read"), pushed: true),
  _Route('/design-system', () => find.byType(Scaffold), pushed: true),
];

Widget _app({required bool signedIn, bool seenTour = true}) => ProviderScope(
  overrides: [
    ...defaultOverrides(FakeNative(connected: signedIn)),
    sessionProvider.overrideWith(() => Session(signedIn)),
    onboardingDoneProvider.overrideWith(() => OnboardingDone(seenTour)),
    managedAccountsProvider.overrideWith((ref) async => accountsFixture),
    // Every capture page is reachable.
    platformCapabilitiesProvider.overrideWithValue(const PlatformCapabilities()),
  ],
  retry: (_, _) => null,
  child: const TraceApp(),
);

GoRouter _router(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider);

void _expectClean(WidgetTester tester, String path) {
  final e = tester.takeException();
  expect(e, isNull, reason: '$path threw or overflowed: $e');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (brightness, scale) in variants) {
    group('${brightness.name} ${scale.toInt()}x', () {
      for (final r in _routes) {
        testWidgets('${r.path} opens with its title, no overflow', (tester) async {
          usePhone(tester, logical: const Size(360, 800));
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearAllTestValues);
          await tester.pumpWidget(_app(signedIn: r.signedIn, seenTour: r.seenTour));
          await _settle(tester, r);
          if (r.signedIn) {
            if (r.pushed) {
              // As the app does it: tabs first, then the page over them.
              _router(tester).push(r.path);
            } else {
              _router(tester).go(r.path);
            }
          } else {
            _router(tester).go(r.path);
          }
          await _settle(tester, r);
          _expectClean(tester, r.path);
          expect(r.title(), findsWidgets, reason: '${r.path} did not show its title');
          expect(find.byType(NotFoundScreen), findsNothing);
        });
      }
    });
  }
}
