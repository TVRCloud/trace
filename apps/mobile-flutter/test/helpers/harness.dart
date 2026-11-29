import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/currencies.dart';
import 'package:trace_money/core/api/notifications_api.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/notifications.dart';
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
import 'fixtures.dart';

/// 360x800 dp: a small, common Android phone. Stricter than a Pixel for
/// overflow at 200% text.
void usePhone(WidgetTester tester, {Size logical = const Size(360, 800)}) {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = logical * 3;
  addTearDown(tester.view.reset);
}

List<Override> defaultOverrides(
  FakeNative native, {
  TransactionFetcher? fetcher,
  bool defaultInbox = true,
  bool defaultUpdate = true,
  bool defaultCurrencies = true,
  bool defaultTrend = true,
  HomeData? home,
}) => [
  captureNativeProvider.overrideWithValue(native),
  homeFetcherProvider.overrideWithValue(() async => home ?? HomeData.fromJson(homeJson())),
  if (defaultInbox) reviewInboxProvider.overrideWith((ref) async => ReviewInbox.fromJson(inboxJson())),
  accountsProvider.overrideWith((ref) async => accountsFixture),
  // One currency (an older server) unless a test supplies a table.
  if (defaultCurrencies) currenciesProvider.overrideWith((ref) async => null),
  transactionFetcherProvider.overrideWithValue(fetcher ?? fakeFetch),
  // Overview's spending bars: no network unless a test supplies a stats API (bars from an empty month).
  if (defaultTrend)
    spendTrendProvider.overrideWith(
      (ref) async => buildSpendTrend(now: DateTime.now(), thisMonth: const [], lastMonth: const []),
    ),
  // No network or platform bridge for updates unless a test supplies one.
  if (defaultUpdate) ...[
    releaseSourceProvider.overrideWithValue(() async => null),
    updateNativeProvider.overrideWithValue(FakeUpdateNative()),
  ],
];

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

  /// False when [extra] supplies its own currenciesProvider override.
  bool defaultCurrencies = true,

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
        defaultCurrencies: defaultCurrencies,
        defaultTrend: !extra.any((e) => e.origin == spendTrendProvider),
        home: home,
      ),
      // The Alerts bell is on most screens and reads the inbox: an empty one, no network, unless a test supplies its own.
      if (!extra.any((e) => e.origin == notificationsApiProvider))
        notificationsApiProvider.overrideWithValue(
          NotificationsApi((method, path, {body, idempotencyKey}) async => {'items': [], 'total': 0, 'unreadCount': 0}),
        ),
      ...extra,
    ],
    retry: (_, _) => null,
    child: MaterialApp.router(
      theme: buildTheme(brightness),
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: disableAnimations),
        child: child!,
      ),
    ),
  );
}

/// Every screen is checked in light + dark at 100% and 200% text.
const variants = [(Brightness.light, 1.0), (Brightness.light, 2.0), (Brightness.dark, 1.0), (Brightness.dark, 2.0)];

/// Confirm dialogs are `AlertDialog.adaptive`, a subclass, so match by `is`.
final findDialog = find.byWidgetPredicate((w) => w is AlertDialog, description: 'AlertDialog');
