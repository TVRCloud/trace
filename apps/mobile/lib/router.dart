import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/platform_capabilities.dart';
import 'core/providers.dart';
import 'features/activity/activity_screen.dart';
import 'features/accounts/accounts_screen.dart';
import 'features/backup/backup_screen.dart';
import 'features/connect/connect_screen.dart';
import 'features/design_system/design_system_screen.dart';
import 'features/connect/scan_screen.dart';
import 'features/credit_cards/card_detail_screen.dart';
import 'features/credit_cards/credit_cards_screen.dart';
import 'features/goals/goals_screen.dart';
import 'features/anomalies/anomalies_screen.dart';
import 'features/notifications/notifications_screen.dart';
import 'features/home/spend_limit_screen.dart';
import 'features/bills/bills_screen.dart';
import 'features/weekly_review/weekly_review_screen.dart';
import 'features/cash/cash_screen.dart';
import 'features/forecast/forecast_screen.dart';
import 'features/investments/investments_screen.dart';
import 'features/net_worth/net_worth_screen.dart';
import 'features/household/household_screen.dart';
import 'features/household/shared_household_screen.dart';
import 'features/tax/tax_screen.dart';
import 'features/loans/loans_screen.dart';
import 'features/home/home_screen.dart';
import 'features/budgets/budgets_screen.dart';
import 'features/envelopes/envelopes_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/analytics/analytics_screen.dart';
import 'features/plan/plan_screen.dart';
import 'features/sinking_funds/sinking_funds_screen.dart';
import 'features/subscriptions/subscriptions_screen.dart';
import 'features/recurring/recurring_detail_screen.dart';
import 'features/recurring/recurring_screen.dart';
import 'features/refunds/refunds_screen.dart';
import 'features/review/review_screen.dart';
import 'features/bank_sync/bank_sync_screen.dart';
import 'features/bank_sync/consent_detail_screen.dart';
import 'features/rules/rules_screen.dart';
import 'features/data/data_screen.dart';
import 'features/data/export_screen.dart';
import 'features/data/import_screen.dart';
import 'features/settings/bank_apps_screen.dart';
import 'features/settings/battery_screen.dart';
import 'features/settings/check_capture_screen.dart';
import 'features/settings/rationale_screen.dart';
import 'features/settings/sender_allowlist_screen.dart';
import 'features/settings/settings_screen.dart';
import 'shared/app_shell.dart';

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
  if (loc.startsWith('/settings/rationale/alerts')) return caps.phoneAlerts;
  if (loc.startsWith('/settings/rationale/')) return caps.autoCapture;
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
    redirect: (context, state) {
      final connected = ref.read(sessionProvider);
      final seenTour = ref.read(onboardingDoneProvider);
      final loc = state.matchedLocation;
      final atConnect = loc.startsWith('/connect');
      final atWelcome = loc == '/welcome';
      // The style guide is a developer tool: reachable in debug builds only.
      if (kDebugMode && loc == '/design-system') return null;
      // Lands on Overview: Profile is pushed over the tabs, so a redirect straight to it would leave no tabs under it.
      if (connected && !_phoneCanOpen(loc, ref.read(platformCapabilitiesProvider))) return '/home';
      // Accounts became a tab; an old link to the Plan page lands there.
      if (connected && loc == '/plan/accounts') return '/accounts';
      if (connected) {
        if (atWelcome) return '/home';
        // Session resolved late at startup (see main): leave first-run Connect.
        if (loc == '/connect' && state.uri.queryParameters['replace'] != '1') return '/home';
        return null;
      }
      // First run: the welcome tour, once, then Connect.
      if (!seenTour) return atWelcome ? null : '/welcome';
      if (atWelcome) return '/connect';
      return atConnect ? null : '/connect';
    },
    routes: [
      if (kDebugMode)
        GoRoute(path: '/design-system', parentNavigatorKey: _rootKey, builder: (_, _) => const DesignSystemScreen()),
      GoRoute(path: '/welcome', parentNavigatorKey: _rootKey, builder: (_, _) => const OnboardingScreen()),
      GoRoute(
        path: '/connect',
        parentNavigatorKey: _rootKey,
        builder: (_, state) => ConnectScreen(replacing: state.uri.queryParameters['replace'] == '1'),
        routes: [GoRoute(path: 'scan', parentNavigatorKey: _rootKey, builder: (_, _) => const ScanScreen())],
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: '/home', builder: (_, _) => const HomeScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/activity', builder: (_, _) => const ActivityScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/accounts', builder: (_, _) => const AccountsScreen(asTab: true))],
          ),
        ],
      ),
      // Pushed over the tabs: Review (from Overview and Transactions), Plan (from Overview) and Profile (the avatar).
      GoRoute(
        path: '/review',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const ReviewScreen(),
        routes: [GoRoute(path: 'refunds', parentNavigatorKey: _rootKey, builder: (_, _) => const RefundsScreen())],
      ),
      GoRoute(
        path: '/plan',
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const PlanScreen(),
        routes: [
          GoRoute(path: 'budgets', parentNavigatorKey: _rootKey, builder: (_, _) => const BudgetsScreen()),
          GoRoute(path: 'envelopes', parentNavigatorKey: _rootKey, builder: (_, _) => const EnvelopesScreen()),
          GoRoute(path: 'goals', parentNavigatorKey: _rootKey, builder: (_, _) => const GoalsScreen()),
          GoRoute(path: 'notifications', parentNavigatorKey: _rootKey, builder: (_, _) => const NotificationsScreen()),
          GoRoute(
            path: 'credit-cards',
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
          GoRoute(path: 'funds', parentNavigatorKey: _rootKey, builder: (_, _) => const SinkingFundsScreen()),
          GoRoute(path: 'loans', parentNavigatorKey: _rootKey, builder: (_, _) => const LoansScreen()),
          GoRoute(path: 'spend-limit', parentNavigatorKey: _rootKey, builder: (_, _) => const SpendLimitScreen()),
          GoRoute(
            path: 'recurring',
            parentNavigatorKey: _rootKey,
            builder: (_, _) => const RecurringScreen(),
            routes: [
              GoRoute(
                path: ':id',
                parentNavigatorKey: _rootKey,
                builder: (_, state) => RecurringDetailScreen(id: state.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(path: 'subscriptions', parentNavigatorKey: _rootKey, builder: (_, _) => const SubscriptionsScreen()),
          GoRoute(path: 'bills', parentNavigatorKey: _rootKey, builder: (_, _) => const BillsScreen()),
          GoRoute(path: 'cash', parentNavigatorKey: _rootKey, builder: (_, _) => const CashScreen()),
          GoRoute(path: 'net-worth', parentNavigatorKey: _rootKey, builder: (_, _) => const NetWorthScreen()),
          GoRoute(path: 'investments', parentNavigatorKey: _rootKey, builder: (_, _) => const InvestmentsScreen()),
          GoRoute(path: 'analytics', parentNavigatorKey: _rootKey, builder: (_, _) => const AnalyticsScreen()),
          GoRoute(path: 'forecast', parentNavigatorKey: _rootKey, builder: (_, _) => const ForecastScreen()),
          GoRoute(path: 'weekly-review', parentNavigatorKey: _rootKey, builder: (_, _) => const WeeklyReviewScreen()),
          GoRoute(path: 'tax', parentNavigatorKey: _rootKey, builder: (_, _) => const TaxScreen()),
          GoRoute(
            path: 'household',
            parentNavigatorKey: _rootKey,
            builder: (_, _) => const HouseholdScreen(),
            routes: [
              GoRoute(
                path: ':ownerId',
                parentNavigatorKey: _rootKey,
                builder: (_, state) => SharedHouseholdScreen(ownerId: state.pathParameters['ownerId']!),
              ),
            ],
          ),
          GoRoute(path: 'anomalies', parentNavigatorKey: _rootKey, builder: (_, _) => const AnomaliesScreen()),
        ],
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
                'alerts' => RationaleChannel.alerts,
                _ => RationaleChannel.notification,
              },
            ),
          ),
          GoRoute(path: 'bank-apps', parentNavigatorKey: _rootKey, builder: (_, _) => const BankAppsScreen()),
          GoRoute(path: 'senders', parentNavigatorKey: _rootKey, builder: (_, _) => const SenderAllowlistScreen()),
          GoRoute(path: 'rules', parentNavigatorKey: _rootKey, builder: (_, _) => const RulesScreen()),
          GoRoute(
            path: 'bank-sync',
            parentNavigatorKey: _rootKey,
            builder: (_, _) => const BankSyncScreen(),
            routes: [
              GoRoute(
                path: ':id',
                parentNavigatorKey: _rootKey,
                builder: (_, state) => ConsentDetailScreen(id: state.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
            path: 'data',
            parentNavigatorKey: _rootKey,
            builder: (_, _) => const DataScreen(),
            routes: [
              GoRoute(path: 'export', parentNavigatorKey: _rootKey, builder: (_, _) => const ExportScreen()),
              GoRoute(path: 'import', parentNavigatorKey: _rootKey, builder: (_, _) => const ImportScreen()),
            ],
          ),
          GoRoute(path: 'battery', parentNavigatorKey: _rootKey, builder: (_, _) => const BatteryScreen()),
          GoRoute(path: 'check', parentNavigatorKey: _rootKey, builder: (_, _) => const CheckCaptureScreen()),
          GoRoute(path: 'backup', parentNavigatorKey: _rootKey, builder: (_, _) => const BackupScreen()),
        ],
      ),
    ],
  );
});
