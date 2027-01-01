import 'package:trace_money/core/api/review_models.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/native/capture_native.dart';
import 'package:trace_money/features/activity/activity_screen.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/activity/filter_sheet.dart';
import 'package:trace_money/features/activity/ledger_detail_sheet.dart';
import 'package:trace_money/features/home/month_sheet.dart';
import 'package:trace_money/features/home/capture_log.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/features/home/home_hero.dart';
import 'package:trace_money/features/review/capture_resolve_sheet.dart';
import 'package:trace_money/features/review/review_screen.dart';
import 'package:trace_money/features/review/txn_review_sheet.dart';
import 'package:trace_money/features/settings/bank_apps_screen.dart';
import 'package:trace_money/features/settings/bank_messages_screen.dart';
import 'package:trace_money/features/settings/battery_screen.dart';
import 'package:trace_money/features/settings/rationale_screen.dart';
import 'package:trace_money/features/settings/sender_allowlist_screen.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/theme/app_theme.dart';
import 'package:trace_money/features/settings/check_capture_screen.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fonts.dart';
import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

Widget sheet(Widget child) => Scaffold(body: SafeArea(child: child));

final inbox = Inbox.fromJson(inboxJson());

final screens = <String, Widget Function()>{
  'Home': () => const HomeScreen(),
  'Activity': () => const ActivityScreen(),
  'Ledger detail (captured)': () => sheet(
    LedgerDetailSheet(txn: LedgerTransaction.fromJson(ledgerJson()[2])),
  ),
  'Ledger detail (transfer)': () => sheet(
    LedgerDetailSheet(txn: LedgerTransaction.fromJson(ledgerJson()[3])),
  ),
  'Review': () => const ReviewScreen(),
  'Settings': () => const SettingsScreen(),
  'Rationale SMS': () => const RationaleScreen(channel: RationaleChannel.sms),
  'Rationale notification': () =>
      const RationaleScreen(channel: RationaleChannel.notification),
  'Bank messages': () => const BankMessagesScreen(),
  'Bank apps': () => const BankAppsScreen(),
  'Sender allowlist': () => const SenderAllowlistScreen(),
  'Battery': () => const BatteryScreen(),
  'Check capture': () => const CheckCaptureScreen(),
  'Filter sheet': () => sheet(
    const ActivityFilterSheet(current: ActivityFilter(categoryId: 'cat-food')),
  ),
  'Month sheet': () => sheet(
    MonthSheet(
      summary: Summary(
        accounts: accountsFixture,
        stats: const MonthlyStats(income: 8000000, expense: 2345050),
      ),
      byCategory: const [
        (category: 'food', total: 820000),
        (category: 'transport', total: 430000),
      ],
      hidden: false,
    ),
  ),
  'Review sheet (notification source)': () =>
      sheet(TxnReviewSheet(item: inbox.needsReview[0])),
  'Review sheet (SMS source)': () =>
      sheet(TxnReviewSheet(item: inbox.needsReview[1])),
  'Needs an account (no account)': () =>
      sheet(CaptureResolveSheet(capture: inbox.couldntMatch[0])),
  'Needs an account (low confidence, income)': () =>
      sheet(CaptureResolveSheet(capture: inbox.couldntMatch[1])),
  'Needs an account (card payment)': () =>
      sheet(CaptureResolveSheet(capture: inbox.couldntMatch[2])),
};

FakeNative busyNative() => FakeNative(
  smsEnabled: true,
  smsGranted: false,
  notificationEnabled: true,
  notificationGranted: true,
  reconnectNeeded: true,
  pending: 3,
  log: [
    entry(id: '1'),
    entry(
      id: '2',
      local: 'held',
      server: null,
      channel: CaptureChannel.notification,
      sender: 'HDFC Bank',
    ),
    entry(
      id: '3',
      local: 'merged_into_sms',
      server: null,
      channel: CaptureChannel.notification,
      sender: 'PhonePe',
    ),
    entry(
      id: '4',
      server: 'queued',
      reason: 'no_matching_account',
      direction: 'credit',
      amount: 123456789,
    ),
    entry(id: '5', local: 'ready', server: null),
    entry(id: '6', server: 'updated'),
  ],
);

void main() {
  setUpAll(loadRealFonts);
  for (final MapEntry(key: name, value: build) in screens.entries) {
    for (final (brightness, scale) in variants) {
      testWidgets(
        '$name renders without overflow · ${brightness.name} · text x$scale',
        (tester) async {
          usePhone(tester);
          await tester.pumpWidget(
            harness(
              screen: build(),
              brightness: brightness,
              textScale: scale,
              native: busyNative(),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          // Scroll to the end so lower content is laid out too.
          final scrollables = find.byType(Scrollable);
          if (scrollables.evaluate().isNotEmpty) {
            await tester.drag(scrollables.first, const Offset(0, -3000));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
        },
      );
    }
  }

  group('content', () {
    testWidgets(
      'Home with capture off shows Finish setup, whose sheet lists Turn on capture, no permission prompt',
      (tester) async {
        usePhone(tester);
        final native = FakeNative();
        await tester.pumpWidget(
          harness(
            screen: const HomeScreen(),
            brightness: Brightness.light,
            native: native,
            extra: [loadedSettings()],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Finish setup, '), findsOneWidget);
        // Needs you is right under the hero; scrolling to it is harmless where it is already visible.
        await tester.ensureVisible(find.byKey(const ValueKey('need-setup')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('need-setup')));
        await tester.pumpAndSettle();
        expect(find.text('Turn on capture'), findsOneWidget);
        expect(native.calls.where((c) => c.startsWith('request')), isEmpty);
      },
    );

    testWidgets('Home shows reconnect state after a 401', (tester) async {
      usePhone(tester, logical: const Size(400, 1600));
      await tester.pumpWidget(
        harness(
          screen: const HomeScreen(),
          brightness: Brightness.light,
          native: busyNative(),
          extra: [loadedSettings()],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sign in again'), findsOneWidget);
      expect(find.byKey(const ValueKey('need-setup')), findsOneWidget);
    });

    testWidgets('Review amounts have TalkBack labels', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      await tester.pumpWidget(
        harness(screen: const ReviewScreen(), brightness: Brightness.light),
      );
      await tester.pumpAndSettle();
      // The row merges its children into one TalkBack node; the amount phrase is in it.
      expect(
        find.bySemanticsLabel(RegExp('Spent, 250 rupees, Swiggy')),
        findsWidgets,
      );
      expect(find.text('From a notification'), findsWidgets);
      handle.dispose();
    });

    testWidgets('Review rows expose a Confirm accessibility action', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      await tester.pumpWidget(
        harness(screen: const ReviewScreen(), brightness: Brightness.light),
      );
      await tester.pumpAndSettle();
      final node = tester.getSemantics(find.byType(Dismissible).first);
      expect(node.getSemanticsData().customSemanticsActionIds, isNotEmpty);
      handle.dispose();
    });

    testWidgets('Source banner: SMS vs notification wording', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(
          screen: sheet(TxnReviewSheet(item: inbox.needsReview[1])),
          brightness: Brightness.light,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Read from a bank SMS'), findsOneWidget);
      expect(find.byIcon(LucideIcons.badgeCheck), findsOneWidget);

      await tester.pumpWidget(
        harness(
          screen: sheet(TxnReviewSheet(item: inbox.needsReview[0])),
          brightness: Brightness.light,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Read from a bank app notification. Please check the details.',
        ),
        findsOneWidget,
      );
      expect(find.byIcon(LucideIcons.triangleAlert), findsOneWidget);
    });

    testWidgets(
      'Editing the amount shows a live balance preview and enables Save',
      (tester) async {
        usePhone(tester, logical: const Size(400, 2000));
        await tester.pumpWidget(
          harness(
            screen: sheet(TxnReviewSheet(item: inbox.needsReview[1])),
            brightness: Brightness.light,
          ),
        );
        await tester.pumpAndSettle();
        FilledButton save() => tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Save and confirm'),
        );
        // One primary action: "Looks right" until something is edited.
        expect(find.text('Looks right'), findsOneWidget);
        expect(find.text('Save and confirm'), findsNothing);
        await tester.tap(find.byKey(const Key('amountDisplay')));
        await tester.pumpAndSettle();
        for (final k in ['<', '<', '<', '4', '5', '0']) {
          await tester.tap(find.byKey(ValueKey('keypad-$k')));
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(find.text('₹450'), findsOneWidget);
        expect(
          find.textContaining('HDFC Savings: goes down by ₹200.00'),
          findsOneWidget,
        );
        expect(
          save().onPressed,
          isNotNull,
          reason:
              'the edit needs no reason any more; a category is already set',
        );
      },
    );

    testWidgets('Destructive actions ask first, with Cancel', (tester) async {
      usePhone(tester, logical: const Size(400, 2000));
      await tester.pumpWidget(
        harness(
          screen: sheet(TxnReviewSheet(item: inbox.needsReview[1])),
          brightness: Brightness.light,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not mine'));
      await tester.pumpAndSettle();
      expect(findDialog, findsOneWidget);
      expect(find.text('Cancel'), findsWidgets);
      await tester.tap(
        find.descendant(of: findDialog, matching: find.text('Cancel')),
      );
      await tester.pumpAndSettle();
      expect(findDialog, findsNothing);
    });

    testWidgets(
      'Needs an account (no account) has Add form and remember switch',
      (tester) async {
        usePhone(tester, logical: const Size(400, 2000));
        await tester.pumpWidget(
          harness(
            screen: sheet(CaptureResolveSheet(capture: inbox.couldntMatch[0])),
            brightness: Brightness.light,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Match this account next time'), findsOneWidget);
        expect(find.textContaining('…9876'), findsOneWidget);
      },
    );

    testWidgets(
      'SMS rationale: one Continue button, then the OS prompt, then the channel turns on',
      (tester) async {
        usePhone(tester, logical: const Size(400, 1400));
        final native = FakeNative();
        await tester.pumpWidget(
          harness(
            screen: const RationaleScreen(channel: RationaleChannel.sms),
            brightness: Brightness.light,
            native: native,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(FilledButton), findsOneWidget);
        expect(find.text('Allow'), findsNothing);
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        expect(
          native.calls,
          containsAllInOrder(['requestSmsPermission', 'toggle:sms:true']),
        );
        expect(find.text('root'), findsOneWidget, reason: 'popped back');
      },
    );

    testWidgets('SMS rationale: denial stays in the UI, channel stays off', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 1400));
      final native = FakeNative()..grantSms = false;
      await tester.pumpWidget(
        harness(
          screen: const RationaleScreen(channel: RationaleChannel.sms),
          brightness: Brightness.light,
          native: native,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.textContaining('SMS access was not allowed'), findsOneWidget);
      expect(native.smsEnabled, isFalse);
      expect(findDialog, findsNothing);
    });

    testWidgets('Notification rationale opens the system access screen', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 1400));
      final native = FakeNative();
      await tester.pumpWidget(
        harness(
          screen: const RationaleScreen(channel: RationaleChannel.notification),
          brightness: Brightness.light,
          native: native,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(
        native.calls,
        containsAllInOrder([
          'toggle:notification:true',
          'openNotificationListenerSettings',
        ]),
      );
    });
  });

  group('redesign', () {
    testWidgets('Overview hero hides and shows the amounts', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester, logical: const Size(400, 1400));
      await tester.pumpWidget(
        harness(screen: const HomeScreen(), brightness: Brightness.light),
      );
      await tester.pumpAndSettle();
      final hero = find.byType(HomeHero);
      expect(find.descendant(of: hero, matching: find.textContaining('₹')), findsWidgets);
      await tester.tap(find.byTooltip('Hide amounts'));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(RegExp(r'^Spent this week, hidden\.')),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Show amounts'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Hide amounts'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('Activity filters by type and shows the capture log segment', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 1400));
      await tester.pumpWidget(
        harness(
          screen: const ActivityScreen(),
          brightness: Brightness.light,
          native: busyNative(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Eva Novak'), findsOneWidget);
      expect(find.text('Multiplex'), findsOneWidget);
      await tester.tap(find.text('Received'));
      await tester.pumpAndSettle();
      expect(find.text('Eva Novak'), findsOneWidget);
      expect(find.text('Multiplex'), findsNothing);
      await tester.tap(find.byKey(const Key('filtersButton')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('capturesRow')));
      await tester.tap(find.byKey(const Key('capturesRow')));
      await tester.pumpAndSettle();
      expect(find.text('Eva Novak'), findsNothing);
      expect(find.text('PhonePe'), findsOneWidget);
    });

    testWidgets('Activity account filter (in the Filters sheet) filters to one account', (tester) async {
      usePhone(tester, logical: const Size(400, 1400));
      await tester.pumpWidget(
        harness(screen: const ActivityScreen(), brightness: Brightness.light),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('filtersButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('accountFilter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ICICI Credit Card').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Nike Store'), findsOneWidget);
      expect(find.text('Eva Novak'), findsNothing);
    });

    testWidgets('Activity shows an error state with Try again', (tester) async {
      usePhone(tester);
      var fail = true;
      await tester.pumpWidget(
        harness(
          screen: const ActivityScreen(),
          brightness: Brightness.light,
          fetcher:
              ({
                cursor,
                required limit,
                type,
                accountId,
                search,
                categoryId,
                dateFrom,
                dateTo,
              }) async {
                if (fail) throw Exception('offline');
                return fakeFetch(
                  cursor: cursor,
                  limit: limit,
                  type: type,
                  accountId: accountId,
                );
              },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Eva Novak'), findsOneWidget);
    });

    testWidgets('Review switches to Needs an account', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(screen: const ReviewScreen(), brightness: Brightness.light),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Dismissible), findsWidgets);
      await tester.tap(find.text('Needs an account'));
      await tester.pumpAndSettle();
      expect(find.byType(Dismissible), findsNothing);
      expect(find.text('Not sure this was read right'), findsOneWidget);
    });
  });

  group('capture log signature animation', () {
    final theme = buildTheme(Brightness.light);
    Widget log(List<OutboxEntry> entries, {bool reduce = false}) => MaterialApp(
      theme: theme,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduce),
        child: Scaffold(body: CaptureLog(entries: entries)),
      ),
    );

    testWidgets('a row animates in when the server acks it', (tester) async {
      await tester.pumpWidget(
        log([entry(id: 'x', local: 'ready', server: null)]),
      );
      expect(
        tester.hasRunningAnimations,
        isFalse,
        reason: 'no animation on first paint',
      );
      await tester.pumpWidget(log([entry(id: 'x')]));
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpAndSettle();
      expect(find.textContaining('Added'), findsOneWidget);
    });

    testWidgets('no animation under reduce motion', (tester) async {
      await tester.pumpWidget(
        log([entry(id: 'x', local: 'ready', server: null)], reduce: true),
      );
      await tester.pumpWidget(log([entry(id: 'x')], reduce: true));
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.textContaining('Added'), findsOneWidget);
    });
  });
}
