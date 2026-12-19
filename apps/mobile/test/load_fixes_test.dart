import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/accounts.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/recurring_api.dart' show RecurringSeries;
import 'package:trace_money/core/credit_cards.dart';
import 'package:trace_money/core/currencies.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/native/capture_native.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/recurring.dart';
import 'package:trace_money/features/accounts/accounts_screen.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/features/home/needs_you.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/shared/reserved_slot.dart';
import 'package:trace_money/shared/sized_skeleton.dart';
import 'package:trace_money/theme/tokens.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

/// Fixes from the review of "no layout shift on load".

const _offline = ApiException(code: 'NETWORK', message: '');

class _CachedHome extends HomeNotifier {
  @override
  FutureOr<HomeData> build() => HomeData.fromJson(homeJson());
}

var _failSettings = true;

class _FlakySettings extends SettingsController {
  @override
  Future<Settings?> build() async {
    if (_failSettings) throw _offline;
    return const Settings();
  }
}

Account _card(String id, String name, int balance, {bool archived = false}) => Account(
  id: id,
  name: name,
  type: 'credit_card',
  balance: balance,
  archivedAt: archived ? 1700000000000 : null,
  card: const CardDetails(creditLimit: 3000000, creditLineId: 'L', billDay: 5, dueDay: 25),
);

void main() {
  test('a failed quiet refresh during a filter change still lands the new filter result (never stuck dimmed)', () async {
    final second = Completer<TransactionPage>();
    var calls = 0;
    final c = ProviderContainer(
      overrides: [
        transactionFetcherProvider.overrideWithValue(({
          cursor,
          required limit,
          type,
          accountId,
          search,
          categoryId,
          dateFrom,
          dateTo,
        }) {
          final n = calls++;
          if (n == 0) return Future.value(TransactionPage.fromJson({'items': ledgerJson().take(3).toList(), 'nextCursor': null}));
          if (n == 1) return second.future;
          return Future<TransactionPage>.error(_offline);
        }),
      ],
    );
    addTearDown(c.dispose);
    c.read(activityFeedProvider);
    await Future<void>.delayed(Duration.zero);
    expect(c.read(activityFeedProvider).items, hasLength(3));
    final feed = c.read(activityFeedProvider.notifier);
    final pending = feed.setFilter(const ActivityFilter(accountId: 'acc1'));
    expect(c.read(activityFeedProvider).switching, isTrue);
    await feed.refresh(quiet: true); // supersedes the filter's own refresh, then fails
    final s = c.read(activityFeedProvider);
    expect(s.switching, isFalse);
    expect(s.error, isNotNull, reason: 'the new filter error shows, not the old rows');
    expect(s.items, isEmpty);
    second.complete(TransactionPage.fromJson({'items': <Object>[], 'nextCursor': null}));
    await pending;
    expect(c.read(activityFeedProvider).switching, isFalse);
  });

  test('a quiet failure with no filter change in flight still leaves the list as it is', () async {
    var fail = false;
    final c = ProviderContainer(
      overrides: [
        transactionFetcherProvider.overrideWithValue(({
          cursor,
          required limit,
          type,
          accountId,
          search,
          categoryId,
          dateFrom,
          dateTo,
        }) => fail
            ? Future<TransactionPage>.error(_offline)
            : Future.value(TransactionPage.fromJson({'items': ledgerJson().take(3).toList(), 'nextCursor': null}))),
      ],
    );
    addTearDown(c.dispose);
    c.read(activityFeedProvider);
    await Future<void>.delayed(Duration.zero);
    fail = true;
    await c.read(activityFeedProvider.notifier).refresh(quiet: true);
    expect(c.read(activityFeedProvider).items, hasLength(3));
    expect(c.read(activityFeedProvider).error, isNull);
  });

  test('wallet detail and Credit cards screen share one function: an archived sibling on a shared limit changes neither', () async {
    final accounts = [_card('mc', 'Mastercard', -500000), _card('old', 'Old', -250000, archived: true)];
    final c = ProviderContainer(overrides: [managedAccountsProvider.overrideWith((ref) async => accounts)]);
    addTearDown(c.dispose);
    final provider = (await c.read(creditSummaryProvider.future)).cards.single;
    final wallet = creditCardSummaries(accounts, DateTime(2026, 11, 20)).single;
    expect(wallet.lineOwed, provider.lineOwed);
    expect(wallet.lineOwed, 500000);
    expect(wallet.owed, provider.owed);
    expect(wallet.utilization, provider.utilization);
    expect(wallet.available, provider.available);
    expect(wallet.sharedWith, provider.sharedWith);
  });

  testWidgets('the wallet detail shows the Credit cards figures with an archived card on the same limit', (t) async {
    usePhone(t, logical: const Size(360, 1800));
    final accounts = [_card('mc', 'Mastercard', -500000), _card('old', 'Old', -250000, archived: true)];
    await t.pumpWidget(
      harness(
        screen: const AccountsScreen(),
        brightness: Brightness.light,
        extra: [managedAccountsProvider.overrideWith((ref) async => accounts)],
      ),
    );
    await t.pumpAndSettle();
    // 5,000 of 30,000 on the live card alone: 17% used, 25,000 available (not 7,500 with the archived card).
    expect(find.textContaining('₹25,000 available'), findsOneWidget);
    expect(find.textContaining('₹22,500 available'), findsNothing);
  });

  group('Needs you', () {
    Widget screen({FakeNative? native, List<Override> extra = const []}) => harness(
      screen: const Scaffold(body: SingleChildScrollView(child: NeedsYou())),
      brightness: Brightness.light,
      native: native ?? FakeNative(reconnectNeeded: true),
      extra: extra,
    );

    testWidgets('Sign in again shows when capture status errors but the credentials need reconnect', (t) async {
      usePhone(t, logical: const Size(400, 1600));
      await t.pumpWidget(
        screen(extra: [captureStatusProvider.overrideWith((ref) => Future<CaptureStatus>.error(_offline))]),
      );
      await t.pumpAndSettle();
      expect(find.text('Sign in again'), findsOneWidget);
    });

    testWidgets('an input that never answers cannot hold the list for ever: known rows show after the cap', (t) async {
      usePhone(t, logical: const Size(400, 1600));
      final never = Completer<List<RecurringSeries>>();
      await t.pumpWidget(screen(extra: [recurringProvider.overrideWith((ref) => never.future)]));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Sign in again'), findsNothing, reason: 'still inside the wait');
      await t.pump(NeedsYou.maxWait);
      await t.pumpAndSettle();
      expect(find.text('Sign in again'), findsOneWidget);
    });
  });

  group('Settings Plan settings row', () {
    testWidgets('stays when settings fail and a tap loads them again', (t) async {
      usePhone(t, logical: const Size(360, 3000));
      _failSettings = true;
      await t.pumpWidget(
        harness(
          screen: const SettingsScreen(),
          brightness: Brightness.light,
          extra: [settingsProvider.overrideWith(_FlakySettings.new)],
        ),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const Key('planSettings')), findsOneWidget);
      // One error per failure: the preferences banner says it, the Plan settings row stays plain.
      expect(find.textContaining("Couldn't load your"), findsOneWidget);
      expect(find.text("Couldn't load your settings. Tap to try again"), findsNothing);
      _failSettings = false;
      await t.tap(find.byKey(const Key('planSettings')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('planSettings')), findsOneWidget);
      expect(find.textContaining("Couldn't load your"), findsNothing);
    });
  });

  group('Home status line', () {
    test('the server stale wording is the clear one', () {
      expect(
        homeStaleText(offline: false, updated: null),
        "Couldn't refresh: something went wrong on our side. Showing what was saved.",
      );
      expect(homeStaleText(offline: true, updated: null), "You're offline. Showing what was saved.");
    });

    testWidgets('the stale text is never cut at 200% text', (t) async {
      usePhone(t, logical: const Size(360, 1600));
      await t.pumpWidget(
        harness(
          screen: const HomeScreen(),
          brightness: Brightness.light,
          textScale: 2,
          extra: [homeProvider.overrideWith(_CachedHome.new)],
        ),
      );
      await t.pumpAndSettle();
      ProviderScope.containerOf(t.element(find.byType(HomeScreen))).read(homeStaleProvider.notifier).set(true);
      await t.pumpAndSettle();
      final text = find.textContaining("Couldn't refresh: something went wrong on our side.");
      expect(text, findsOneWidget);
      final w = t.widget<Text>(text);
      expect(w.maxLines, isNull);
      expect(w.overflow, isNot(TextOverflow.ellipsis));
      final para = t.renderObject<RenderParagraph>(text);
      expect(para.didExceedMaxLines, isFalse);
      // The status line is under the latest list; the hero sits directly under the title.
      final line = t.getTopLeft(find.byKey(const Key('homeStatusLine'))).dy;
      expect(line, greaterThan(t.getBottomLeft(find.byKey(const Key('homeLatest'))).dy));
      expect(t.getSize(find.byKey(const Key('homeStatusLine'))).height, greaterThanOrEqualTo(t.getSize(text).height));
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('at the end of the page the stale Retry is fully visible above the dock at ${scale}x text', (t) async {
        usePhone(t, logical: const Size(360, 800));
        await t.pumpWidget(
          harness(
            screen: const HomeScreen(),
            brightness: Brightness.light,
            textScale: scale,
            extra: [homeProvider.overrideWith(_CachedHome.new)],
          ),
        );
        await t.pumpAndSettle();
        ProviderScope.containerOf(t.element(find.byType(HomeScreen))).read(homeStaleProvider.notifier).set(true);
        await t.pumpAndSettle();
        await t.drag(find.byType(Scrollable).first, const Offset(0, -6000));
        await t.pumpAndSettle();
        final retry = find.widgetWithText(TextButton, 'Retry');
        expect(retry, findsOneWidget);
        final rect = t.getRect(retry);
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(800 - AppSpace.tabBarClearance));
      });

      testWidgets('stale to fresh at the end of the page moves the hero only by the extra lines (${scale}x text)', (t) async {
        usePhone(t, logical: const Size(360, 800));
        await t.pumpWidget(
          harness(
            screen: const HomeScreen(),
            brightness: Brightness.light,
            textScale: scale,
            extra: [homeProvider.overrideWith(_CachedHome.new)],
          ),
        );
        await t.pumpAndSettle();
        final c = ProviderScope.containerOf(t.element(find.byType(HomeScreen)));
        c.read(homeStaleProvider.notifier).set(true);
        await t.pumpAndSettle();
        await t.drag(find.byType(Scrollable).first, const Offset(0, -6000));
        await t.pumpAndSettle();
        final before = t.getTopLeft(find.byKey(const Key('homeHero'))).dy;
        final staleH = t.getSize(find.byKey(const Key('homeStatusLine'))).height;
        c.read(homeStaleProvider.notifier).set(false);
        c.read(homeUpdatedProvider.notifier).set(DateTime.now());
        await t.pumpAndSettle();
        final freshH = t.getSize(find.byKey(const Key('homeStatusLine'))).height;
        // The foot keeps the room of its tallest normal state (24 + Retry's 48 at 1x), so only stale wording that
        // needs more lines than that (the test font is wide; 200% text) may shrink it, and then by exactly that much.
        expect(freshH, greaterThanOrEqualTo(AppSpace.l + 48));
        final shift = t.getTopLeft(find.byKey(const Key('homeHero'))).dy - before;
        expect(shift, closeTo(staleH > freshH ? staleH - freshH : 0, 0.5));
      });
    }

    testWidgets('a failed refresh is announced once, not on every rebuild', (t) async {
      usePhone(t, logical: const Size(360, 800));
      final sent = <String>[];
      t.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, (m) async {
        if (m is Map && m['type'] == 'announce') sent.add((m['data'] as Map)['message'] as String);
        return null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, null));
      await t.pumpWidget(
        harness(
          screen: const HomeScreen(),
          brightness: Brightness.light,
          extra: [homeProvider.overrideWith(_CachedHome.new)],
        ),
      );
      await t.pumpAndSettle();
      expect(sent, isEmpty);
      final c = ProviderScope.containerOf(t.element(find.byType(HomeScreen)));
      c.read(homeStaleProvider.notifier).set(true);
      await t.pumpAndSettle();
      c.read(homeUpdatedProvider.notifier).set(DateTime.now());
      await t.pumpAndSettle();
      final failures = sent.where((m) => m.contains("Couldn't refresh") || m.contains("You're offline")).toList();
      expect(failures, hasLength(1));
    });

    testWidgets('fresh Home: "Updated" is below Latest and nothing sits between the title and the hero', (t) async {
      usePhone(t, logical: const Size(360, 2800));
      await t.pumpWidget(
        harness(
          screen: const HomeScreen(),
          brightness: Brightness.light,
          extra: [homeProvider.overrideWith(_CachedHome.new)],
        ),
      );
      await t.pumpAndSettle();
      ProviderScope.containerOf(t.element(find.byType(HomeScreen))).read(homeUpdatedProvider.notifier).set(DateTime.now());
      await t.pumpAndSettle();
      final updated = find.textContaining('Updated ');
      expect(updated, findsOneWidget);
      expect(find.byKey(const Key('homeStatusLine')), findsOneWidget);
      expect(
        t.getTopLeft(updated).dy,
        greaterThan(t.getBottomLeft(find.byKey(const Key('homeLatest'))).dy),
        reason: 'the line is at the foot',
      );
      final title = t.getBottomLeft(find.text('Home').first).dy;
      final hero = t.getTopLeft(find.byKey(const Key('homeHero'))).dy;
      expect(hero - title, lessThan(AppSpace.l + 8), reason: 'the hero follows the title, no status slot between');
    });
  });

  group('invisible samples cannot take focus', () {
    Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

    for (final entry in <String, Widget Function(Widget hidden, Widget bars)>{
      'SizedSkeleton': (hidden, bars) => SizedSkeleton(sample: hidden, skeleton: bars),
      'ReservedSlot': (hidden, bars) => ReservedSlot(placeholder: hidden, child: bars),
    }.entries) {
      testWidgets('${entry.key}: the hidden sample has no focusable node, taps or semantics', (t) async {
        final hiddenNode = FocusNode(debugLabel: 'hidden');
        final shownNode = FocusNode(debugLabel: 'shown');
        addTearDown(hiddenNode.dispose);
        addTearDown(shownNode.dispose);
        var taps = 0;
        await t.pumpWidget(
          host(
            entry.value(
              InkWell(focusNode: hiddenNode, onTap: () => taps++, child: const SizedBox(width: 100, height: 40)),
              InkWell(focusNode: shownNode, onTap: () {}, child: const SizedBox(width: 100, height: 40)),
            ),
          ),
        );
        hiddenNode.requestFocus();
        await t.pump();
        expect(hiddenNode.hasFocus, isFalse);
        expect(hiddenNode.canRequestFocus, isFalse);
        shownNode.requestFocus();
        await t.pump();
        expect(shownNode.hasFocus, isTrue, reason: 'the visible one still works');
        await t.tapAt(t.getCenter(find.byType(InkWell).last));
        expect(taps, 0);
      });
    }
  });
}
