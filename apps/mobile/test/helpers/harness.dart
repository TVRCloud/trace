import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/overview_api.dart';
import 'package:trace_money/core/api/review_models.dart';
import 'package:trace_money/core/auth/auth_api.dart';
import 'package:trace_money/core/auth/session.dart';
import 'package:trace_money/core/categories.dart';
import 'package:trace_money/core/currencies.dart';
import 'package:trace_money/core/dates.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/api/recurring_api.dart' show RecurringSeries;
import 'package:trace_money/core/notifications.dart';
import 'package:trace_money/core/plan.dart';
import 'package:trace_money/core/recurring.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/spend_trend.dart';
import 'package:trace_money/core/update.dart';
import 'package:trace_money/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'fake_native.dart';
import 'fake_notifications.dart';
import 'fixtures.dart';

/// 360x800 dp: a small, common Android phone. Stricter than a Pixel for
/// overflow at 200% text.
void usePhone(WidgetTester tester, {Size logical = const Size(360, 800)}) {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = logical * 3;
  addTearDown(tester.view.reset);
}

/// The person signed in during most tests (Home greets them by first name).
class _TestUser extends SignedInUserState {
  @override
  SignedInUser? build() => const SignedInUser(
    id: 'u1',
    name: 'Amegh',
    email: 'a@example.com',
    role: 'user',
  );
}

List<Override> defaultOverrides(
  FakeNative native, {
  TransactionFetcher? fetcher,
  bool defaultInbox = true,
  bool defaultUpdate = true,
  bool defaultTrend = true,
  bool defaultCategories = true,
  bool defaultAccounts = true,
  bool defaultPlan = true,
  bool defaultRecurring = true,
  bool defaultClock = true,
  bool defaultNotifications = true,
  HomeData? home,
}) => [
  captureNativeProvider.overrideWithValue(native),
  // The fixtures' "today" is the device's day, so the app's "today" (the settings zone) is the device clock here.
  // A test about the zone overrides `zonedNowProvider` itself in `extra` (the default then steps aside).
  if (defaultClock) zonedNowProvider.overrideWith((ref) => DateTime.now()),
  signedInUserProvider.overrideWith(_TestUser.new),
  homeFetcherProvider.overrideWithValue(
    () async => home ?? HomeData.fromJson(homeJson()),
  ),
  if (defaultInbox)
    reviewInboxProvider.overrideWith(
      (ref) async => Inbox.fromJson(inboxJson()),
    ),
  if (defaultAccounts)
    accountsProvider.overrideWith((ref) async => accountsFixture),
  if (defaultCategories)
    categoriesProvider.overrideWith((ref) async => categoriesFixture),
  transactionFetcherProvider.overrideWithValue(fetcher ?? fakeFetch),
  // The money plan (ADR 0036): an older server (no `GET /api/plan`) unless a test supplies one.
  if (defaultPlan) planProvider.overrideWith((ref, month) async => null),
  // Overview's spending bars: no network unless a test supplies a stats API (bars from an empty month).
  if (defaultTrend)
    spendTrendProvider.overrideWith(
      (ref) async => SpendTrend.fromOverview(Overview.fromJson(overviewJson())),
    ),
  // Home's Needs you reads the bills: none unless a test supplies some (a test's `extra` comes after and wins).
  if (defaultRecurring) recurringProvider.overrideWith((ref) async => <RecurringSeries>[]),
  // The inbox is empty and nothing is unread unless a test supplies a scripted one (its `extra` comes after and wins).
  if (defaultNotifications) notificationsApiProvider.overrideWithValue(FakeNotificationsApi()),
  // No network or platform bridge for updates unless a test supplies one.
  if (defaultUpdate) ...[
    releaseSourceProvider.overrideWithValue(() async => null),
    updateNativeProvider.overrideWithValue(FakeUpdateNative()),
  ],
];

class _LoadedSettings extends SettingsController {
  _LoadedSettings(this.settings);
  final Settings settings;

  @override
  Future<Settings?> build() async => settings;
}

/// The person's settings as a signed-in phone has them (the harness has no session, so they are unknown without this;
/// Finish setup needs them to tell whether the monthly pay is set). The week starts tomorrow, so no recap row.
Override loadedSettings({int? monthlyIncome = 5000000}) => settingsProvider.overrideWith(
  () => _LoadedSettings(
    Settings(monthlyIncome: monthlyIncome, weekStartsOn: DateTime.now().add(const Duration(days: 1)).weekday % 7),
  ),
);

/// Pumps [screen] as a pushed route (so pop() works) with the real theme.
Widget harness({
  required Widget screen,
  required Brightness brightness,
  double textScale = 1,
  bool disableAnimations = false,
  FakeNative? native,
  TransactionFetcher? fetcher,
  List<Override> extra = const [],

  /// False when [extra] supplies its own reviewInboxProvider override.
  bool defaultInbox = true,

  /// False when [extra] supplies its own update overrides.
  bool defaultUpdate = true,

  /// What Home loads; the standard fixture when null.
  HomeData? home,
}) {
  final n = native ?? FakeNative();
  final router = GoRouter(
    initialLocation: '/screen',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('root')),
        routes: [GoRoute(path: 'screen', builder: (_, _) => screen)],
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      ...defaultOverrides(
        n,
        fetcher: fetcher,
        defaultInbox: defaultInbox,
        defaultUpdate: defaultUpdate,
        defaultTrend: !extra.any((e) => e.origin == spendTrendProvider),
        defaultCategories: !extra.any((e) => e.origin == categoriesProvider),
        defaultAccounts: !extra.any((e) => e.origin == accountsProvider),
        defaultPlan: !extra.any((e) => e.origin == planProvider),
        defaultRecurring: !extra.any((e) => e.origin == recurringProvider),
        defaultClock: !extra.any((e) => e.origin == zonedNowProvider),
        defaultNotifications: !extra.any((e) => e.origin == notificationsApiProvider),
        home: home,
      ),
      ...extra,
    ],
    retry: (_, _) => null,
    child: MaterialApp.router(
      theme: buildTheme(brightness),
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
        ),
        child: child!,
      ),
    ),
  );
}

/// Every screen is checked in light + dark at 100% and 200% text.
const variants = [
  (Brightness.light, 1.0),
  (Brightness.light, 2.0),
  (Brightness.dark, 1.0),
  (Brightness.dark, 2.0),
];

/// Confirm dialogs are `AlertDialog.adaptive`, a subclass, so match by `is`.
final findDialog = find.byWidgetPredicate(
  (w) => w is AlertDialog,
  description: 'AlertDialog',
);
