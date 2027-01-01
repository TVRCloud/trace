// Home's "Needs you" rules and the Finish setup steps, as pure functions (the screens are covered in
// home_redesign_test, screens_test and recurring_test).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'helpers/fake_native.dart';
import 'helpers/harness.dart';
import 'package:trace_money/core/api/recurring_api.dart';
import 'package:trace_money/core/native/capture_native.dart';
import 'package:trace_money/core/platform_capabilities.dart';
import 'package:trace_money/features/home/finish_setup_sheet.dart';
import 'package:trace_money/features/home/needs_you.dart';

RecurringSeries bill(String payee, String nextDue, {int amount = 120000}) => RecurringSeries.fromJson({
  'id': payee,
  'type': 'expense',
  'amount': amount,
  'accountId': 'acc1',
  'toAccountId': null,
  'categoryId': 'cat-food',
  'payee': payee,
  'note': null,
  'every': 1,
  'unit': 'month',
  'startDate': '2026-01-01',
  'endDate': null,
  'nextDue': nextDue,
  'autoPost': false,
  'paused': false,
});

CaptureStatus status({
  bool sms = true,
  bool smsOk = true,
  bool notif = false,
  bool notifOk = true,
  bool battery = true,
}) => CaptureStatus(
  sms: ChannelStatus(enabled: sms, permissionGranted: smsOk),
  notification: ChannelStatus(enabled: notif, permissionGranted: notifOk),
  pendingCount: 0,
  reconnectNeeded: false,
  batteryOptimizationIgnored: battery,
  manufacturer: 'google',
  skippedNotPayment: 0,
  skippedOtp: 0,
  skippedSender: 0,
);

void main() {
  const caps = PlatformCapabilities();

  group('captureIssue', () {
    test('a taken-away permission, both channels off, then battery; otherwise nothing', () {
      expect(captureIssue(status(smsOk: false), caps), CaptureIssue.permission);
      expect(captureIssue(status(sms: false), caps), CaptureIssue.off);
      expect(captureIssue(status(battery: false), caps), CaptureIssue.battery);
      expect(captureIssue(status(), caps), isNull);
      expect(captureIssue(status(sms: false), const PlatformCapabilities.basic()), isNull);
    });
  });

  group('recap day', () {
    test('the first day of the person week (Sunday 0, Monday 1, Saturday 6)', () {
      expect(isRecapDay('2026-12-14', 1), isTrue); // a Monday
      expect(isRecapDay('2026-12-14', 0), isFalse);
      expect(isRecapDay('2026-12-13', 0), isTrue); // a Sunday
      expect(isRecapDay('2026-12-12', 6), isTrue); // a Saturday
    });
  });

  group('bills', () {
    test('one bill says when, several count', () {
      expect(billsLine([bill('Rent', '2026-12-14')], '2026-12-13', hidden: false).title, 'Rent is due tomorrow');
      expect(billsLine([bill('Rent', '2026-12-13')], '2026-12-13', hidden: false).title, 'Rent is due today');
      expect(billsLine([bill('Rent', '2026-12-12')], '2026-12-13', hidden: false).title, 'Rent is overdue');
      expect(billsLine([bill('Rent', '2026-12-16')], '2026-12-13', hidden: false).title, 'Rent is due in 3 days');
      expect(billsLine([bill('Rent', '2026-12-14')], '2026-12-13', hidden: true).subtitle, isNull);
      final many = billsLine(
        [bill('Rent', '2026-12-14'), bill('Netflix', '2026-12-15'), bill('Gym', '2026-12-16')],
        '2026-12-13',
        hidden: false,
      );
      expect(many.title, '3 bills due in the next 3 days');
      expect(many.subtitle, 'Rent, Netflix and 1 more');
    });
  });

  group('needsYouItems', () {
    List<NeedKind> kinds({
      bool reconnect = false,
      CaptureIssue? capture,
      int toReview = 0,
      List<RecurringSeries> bills = const [],
      int? setupDone,
      bool recap = false,
      String? update,
    }) => [
      for (final i in needsYouItems(
        reconnect: reconnect,
        capture: capture,
        toReview: toReview,
        billsSoon: bills,
        today: '2026-12-13',
        hidden: false,
        setupDone: setupDone,
        recap: recap,
        updateText: update,
      ))
        i.kind,
    ];

    test('nothing to do means no rows', () => expect(kinds(), isEmpty));

    test('every row, in the order it is shown', () {
      expect(
        kinds(
          reconnect: true,
          capture: CaptureIssue.off,
          toReview: 2,
          bills: [bill('Rent', '2026-12-14')],
          setupDone: 2,
          recap: true,
          update: 'Version 1.2.0',
        ),
        [
          NeedKind.session,
          NeedKind.capture,
          NeedKind.review,
          NeedKind.bills,
          NeedKind.setup,
          NeedKind.recap,
          NeedKind.update,
        ],
      );
    });

    test('the setup row counts steps and the capture row opens Bank messages (battery opens its own page)', () {
      final items = needsYouItems(
        reconnect: false,
        capture: CaptureIssue.permission,
        toReview: 1,
        billsSoon: const [],
        today: '2026-12-13',
        hidden: false,
        setupDone: 3,
        recap: false,
      );
      expect(items.firstWhere((i) => i.kind == NeedKind.setup).title, 'Finish setup, 3 of 7');
      expect(items.firstWhere((i) => i.kind == NeedKind.capture).route, '/settings/bank-messages');
      expect(items.firstWhere((i) => i.kind == NeedKind.review).title, '1 payment to review');
      final battery = needsYouItems(
        reconnect: false,
        capture: CaptureIssue.battery,
        toReview: 0,
        billsSoon: const [],
        today: '2026-12-13',
        hidden: false,
        recap: false,
      );
      expect(battery.single.route, '/settings/battery');
    });
  });

  group('setupSteps', () {
    test('seven steps; capture on and permitted ticks Turn on capture', () {
      final steps = setupSteps(status: status(), bankApps: 0, checked: false, hasAccount: true, hasPay: true);
      expect(steps.length, 7);
      expect(steps.where((s) => s.done).length, 6, reason: 'account, pay, connect, capture, SMS-only apps, battery');
      expect(steps.last.done, isFalse);
      final all = setupSteps(status: status(), bankApps: 0, checked: true, hasAccount: true, hasPay: true);
      expect(all.every((s) => s.done), isTrue);
    });

    test('where the money is and the monthly pay come first, done from real data', () {
      final steps = setupSteps(status: status(), bankApps: 0, checked: true, hasAccount: false, hasPay: false);
      expect(steps.take(2).map((s) => s.title), ['Add where your money is', 'Tell Trace your monthly pay']);
      expect(steps.take(2).map((s) => s.form), [SetupForm.account, SetupForm.pay]);
      expect(steps.take(2).every((s) => !s.done), isTrue);
    });
  });

  group('Needs you under the hero', () {
    testWidgets('on one column it sits between the hero and the Accounts strip', (tester) async {
      usePhone(tester, logical: const Size(360, 2800));
      await tester.pumpWidget(harness(screen: const HomeScreen(), brightness: Brightness.light, native: FakeNative()));
      await tester.pumpAndSettle();
      final hero = tester.getBottomLeft(find.byKey(const Key('homeHero'))).dy;
      final needs = tester.getTopLeft(find.text('Needs you')).dy;
      final accounts = tester.getTopLeft(find.byKey(const Key('homeAccounts'))).dy;
      final latest = tester.getTopLeft(find.byKey(const Key('homeLatest'))).dy;
      expect(needs, greaterThan(hero - 1));
      expect(needs, lessThan(accounts));
      expect(accounts, lessThan(latest));
    });

    testWidgets('the kinds shown are remembered, so the next launch reserves that room', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      usePhone(tester, logical: const Size(360, 2800));
      await tester.pumpWidget(
        harness(
          screen: const HomeScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [prefsProvider.overrideWithValue(prefs), loadedSettings()],
        ),
      );
      await tester.pumpAndSettle();
      final c = ProviderScope.containerOf(tester.element(find.byType(HomeScreen)));
      expect(c.read(needsYouRowsProvider), [NeedKind.review, NeedKind.setup]);
      expect(prefs.getStringList('home.needsYouKinds.v1'), ['review', 'setup']);
    });
  });
}
