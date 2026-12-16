import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/api/notifications_api.dart' show validWeek;
import 'core/platform_capabilities.dart';
import 'core/providers.dart';
import 'features/activity/activity_screen.dart';
import 'features/accounts/accounts_screen.dart';
import 'features/auth/auth_screen.dart';
import 'features/design_system/design_system_screen.dart';
import 'features/credit_cards/card_detail_screen.dart';
import 'features/credit_cards/credit_cards_screen.dart';
import 'features/home/home_screen.dart';
import 'features/budgets/budgets_screen.dart';
import 'features/notifications/notification_settings_screen.dart';
import 'features/notifications/notifications_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/plan/plan_screen.dart';
import 'features/trends/trends_screen.dart';
import 'features/recurring/recurring_screen.dart';
import 'features/review/review_screen.dart';
import 'features/weekly_review/weekly_review_screen.dart';
import 'features/settings/bank_apps_screen.dart';
import 'features/settings/bank_messages_screen.dart';
import 'features/settings/battery_screen.dart';
import 'features/settings/categories_screen.dart';
import 'features/settings/check_capture_screen.dart';
import 'features/settings/unmatched_messages_screen.dart';
import 'features/settings/rationale_screen.dart';
import 'features/settings/sender_allowlist_screen.dart';
import 'features/settings/settings_screen.dart';
import 'shared/app_shell.dart';
import 'shared/tab_flow.dart';
import 'shared/screen_error.dart';

final _rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// The root navigator's context (below the MaterialApp), for opening a sheet from outside any screen: the widget's
/// quick-add button. Null before the first frame.
BuildContext? get rootNavigatorContext => _rootKey.currentContext;

/// Bridges the Riverpod session into go_router's refreshListenable.
class _SessionListenable extends ChangeNotifier {
  void ping() => notifyListeners();
}

/// False for a page that needs something this phone cannot do (capture setup, the battery page):
/// a deep link or a future entry lands on Settings instead of running native calls that are not there.
bool _phoneCanOpen(String loc, PlatformCapabilities caps) {
  if (loc.startsWith('/settings/rationale/')) return caps.autoCapture;
  if (loc.startsWith('/settings/bank-messages')) return caps.autoCapture;
  if (loc.startsWith('/settings/bank-apps')) return caps.notificationCapture;
  if (loc.startsWith('/settings/senders')) return caps.smsCapture;
  if (loc.startsWith('/settings/battery')) return caps.batteryHelp;
  if (loc.startsWith('/settings/check')) return caps.autoCapture;
  return true;
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _SessionListenable();
  ref.listen<bool>(sessionProvider, (_, _) => refresh.ping());
  ref.listen<bool>(onboardingDoneProvider, (_, _) => refresh.ping());
  ref.onDispose(refresh.dispose);

  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: '/home',
    refreshListenable: refresh,
    // A link to a page the app does not have: "This page doesn't exist" with Go home, never go_router's own page.
    errorBuilder: (_, _) => const NotFoundScreen(),
    redirect: (context, state) {
      final signedIn = ref.read(sessionProvider);
      final seenTour = ref.read(onboardingDoneProvider);
      final loc = state.matchedLocation;
      final atAuth = loc == '/sign-in' || loc == '/sign-up';
      final atWelcome = loc == '/welcome';
      // The style guide is a developer tool: reachable in debug builds only.
      if (kDebugMode && loc == '/design-system') return null;
      // Lands on Home: Settings is pushed over the tabs, so a redirect straight to it would leave no tabs under it.
      if (signedIn && !_phoneCanOpen(loc, ref.read(platformCapabilitiesProvider))) return '/home';
      // The phone alerts page is gone; an old link lands on Home too.
      if (signedIn && loc.startsWith('/settings/rationale/alerts')) return '/home';
      // Accounts became a tab; an old link to the Plan page lands there.
      if (signedIn && loc == '/plan/accounts') return '/accounts';
      // Credit cards moved inside Accounts: old links (and old widget or bookmark paths) keep working.
      if (signedIn && loc == '/plan/credit-cards') return '/accounts/cards';
      if (signedIn && loc.startsWith('/plan/credit-cards/')) {
        return '/accounts/cards/${loc.substring('/plan/credit-cards/'.length)}';
      }
      if (signedIn) {
        if (atWelcome) return '/home';
        // Signed in: the auth screens are not for you, unless asked to sign in again (`?again=1`, from a rejected session).
        if (atAuth && state.uri.queryParameters['again'] != '1') return '/home';
        return null;
      }
      // First run: the welcome tour, once, then sign in or create an account.
      if (!seenTour) return atWelcome ? null : '/welcome';
      if (atWelcome) return '/sign-in';
      return atAuth ? null : '/sign-in';
    },
    routes: [
      if (kDebugMode)
        GoRoute(path: '/design-system', parentNavigatorKey: _rootKey, builder: (_, _) => const DesignSystemScreen()),
      GoRoute(path: '/welcome', parentNavigatorKey: _rootKey, builder: (_, _) => const OnboardingScreen()),
      GoRoute(
        path: '/sign-in',
        parentNavigatorKey: _rootKey,
        builder: (_, state) =>
            AuthScreen(initialMode: AuthMode.signIn, again: state.uri.queryParameters['again'] == '1'),
      ),
      GoRoute(
        path: '/sign-up',
        parentNavigatorKey: _rootKey,
        builder: (_, state) =>
            AuthScreen(initialMode: AuthMode.signUp, again: state.uri.queryParameters['again'] == '1'),
      ),
      StatefulShellRoute(
        builder: (context, state, shell) => AppShell(shell: shell),
        // Every tab stays alive (like an IndexedStack); the one that becomes current slides in from the side of its dock tab.
        navigatorContainerBuilder: (context, shell, children) => TabFlow(index: shell.currentIndex, children: children),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: '/home', builder: (_, _) => const HomeScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/activity', builder: (_, _) => const ActivityScreen())],
          ),
          // Plan is a tab; its tools are pushed over the tabs (root navigator) and back returns to it.
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/plan',
                builder: (_, _) => const PlanScreen(),
                routes: [
                  GoRoute(path: 'budgets', parentNavigatorKey: _rootKey, builder: (_, _) => const BudgetsScreen()),
                  GoRoute(path: 'recurring', parentNavigatorKey: _rootKey, builder: (_, _) => const RecurringScreen()),
                  GoRoute(path: 'trends', parentNavigatorKey: _rootKey, builder: (_, _) => const TrendsScreen()),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/accounts',
                builder: (_, _) => const AccountsScreen(asTab: true),
                routes: [
                  // Credit cards live inside Accounts (ADR 0037); pushed over the tabs, back returns to Accounts.
                  GoRoute(
                    path: 'cards',
                    parentNavigatorKey: _rootKey,
                    builder: (_, _) => const CreditCardsScreen(),
                    routes: [
                      GoRoute(
                        path: ':id',
                        parentNavigatorKey: _rootKey,
                        builder: (_, state) => CardDetailScreen(accountId: state.pathParameters['id']!),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      // Pushed over the tabs: Review (Home and Transactions), the Weekly recap (Plan), Notifications (the bell) and Settings
      // (the avatar).
      GoRoute(
        path: '/review',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const ReviewScreen(),
      ),
      GoRoute(
        path: '/weekly-review',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => WeeklyReviewScreen(initialWeek: validWeek(state.uri.queryParameters['week'])),
      ),
      // The inbox, opened by the bell on every tab root (ADR 0038).
      GoRoute(
        path: '/notifications',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/settings',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const SettingsScreen(),
        routes: [
          GoRoute(
            path: 'rationale/:channel',
            parentNavigatorKey: _rootKey,
            builder: (_, s) => RationaleScreen(
              channel: switch (s.pathParameters['channel']) {
                'sms' => RationaleChannel.sms,
                _ => RationaleChannel.notification,
              },
            ),
          ),
          GoRoute(path: 'bank-messages', parentNavigatorKey: _rootKey, builder: (_, _) => const BankMessagesScreen()),
          GoRoute(path: 'bank-apps', parentNavigatorKey: _rootKey, builder: (_, _) => const BankAppsScreen()),
          GoRoute(path: 'senders', parentNavigatorKey: _rootKey, builder: (_, _) => const SenderAllowlistScreen()),
          GoRoute(
            path: 'notifications',
            parentNavigatorKey: _rootKey,
            builder: (_, _) => const NotificationSettingsScreen(),
          ),
          GoRoute(path: 'categories', parentNavigatorKey: _rootKey, builder: (_, _) => const CategoriesScreen()),
          GoRoute(path: 'battery', parentNavigatorKey: _rootKey, builder: (_, _) => const BatteryScreen()),
          GoRoute(path: 'check', parentNavigatorKey: _rootKey, builder: (_, _) => const CheckCaptureScreen()),
          GoRoute(path: 'unmatched', parentNavigatorKey: _rootKey, builder: (_, _) => const UnmatchedMessagesScreen()),
        ],
      ),
    ],
  );
});
