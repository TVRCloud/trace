import 'package:trace_money/core/mask.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/features/connect/connect_screen.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/features/settings/check_capture_screen.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/core/native/capture_native.dart';
import 'package:trace_money/shared/widgets.dart';
import 'package:trace_money/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

CaptureStatus statusOf({bool sms = true, bool granted = true, bool battery = true, int pending = 0, bool notif = false}) => CaptureStatus(
  sms: ChannelStatus(enabled: sms, permissionGranted: granted),
  notification: ChannelStatus(enabled: notif, permissionGranted: notif),
  pendingCount: pending,
  reconnectNeeded: false,
  batteryOptimizationIgnored: battery,
  manufacturer: 'google',
  skippedNotPayment: 0,
  skippedOtp: 0,
  skippedSender: 0,
);

CredentialStatus credsOf({bool reconnect = false}) =>
    CredentialStatus(connected: true, reconnectNeeded: reconnect, keyLast4: 'a91f', host: 'money.example.com', serverUrl: 'https://money.example.com');

void main() {
  group('maskSensitiveDigits', () {
    test('keeps the last four of long numbers', () {
      expect(maskSensitiveDigits('A/c 123456789012 debited'), 'A/c ••••9012 debited');
      expect(maskSensitiveDigits('Card 4111111111111111 used'), 'Card ••••1111 used');
    });
    test('leaves amounts, short codes and masked numbers alone', () {
      const s = 'Rs 12,500.00 debited from A/c XX1234 on 12-10-26. Avl bal 1234567.89';
      expect(maskSensitiveDigits(s), s);
    });
  });

  group('capture check', () {
    test('all good', () {
      final checks = computeCaptureChecks(status: statusOf(), creds: credsOf(), serverReachable: true, bankApps: 0);
      expect(checks.every((c) => c.ok), isTrue);
    });
    test('permission missing and key rejected are required failures', () {
      final checks = computeCaptureChecks(status: statusOf(granted: false), creds: credsOf(reconnect: true), serverReachable: true, bankApps: 0);
      final bad = checks.where((c) => !c.ok && c.required).map((c) => c.title);
      expect(bad, containsAll(['Connected with a working key', 'Capture is on and allowed']));
    });
    test('battery and a stuck queue are optional', () {
      final checks = computeCaptureChecks(status: statusOf(battery: false, pending: 3), creds: credsOf(), serverReachable: true, bankApps: 0);
      expect(checks.where((c) => !c.ok).every((c) => !c.required), isTrue);
      expect(checks.where((c) => !c.ok), hasLength(2));
    });
    test('notifications on with no bank apps fails', () {
      final checks = computeCaptureChecks(status: statusOf(sms: false, notif: true), creds: credsOf(), serverReachable: true, bankApps: 0);
      expect(checks.firstWhere((c) => c.title == 'Bank apps picked').ok, isFalse);
    });
    test('an unreachable server is reported with a way to check again', () {
      final c = computeCaptureChecks(status: statusOf(), creds: credsOf(), serverReachable: false, bankApps: 0).firstWhere((c) => c.title == 'Server reachable');
      expect(c.ok, isFalse);
      expect(c.fixLabel, 'Check again');
    });
  });

  group('screens', () {
    testWidgets('Check capture passes once and ticks the checklist flag', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      usePhone(tester, logical: const Size(400, 1400));
      final native = FakeNative(smsEnabled: true, smsGranted: true)..batteryIgnored = true;
      await tester.pumpWidget(
        harness(
          screen: const CheckCaptureScreen(),
          brightness: Brightness.light,
          native: native,
          extra: [prefsProvider.overrideWithValue(prefs), serverReachableProvider.overrideWith((ref) async => true)],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Capture is working'), findsOneWidget);
      final c = ProviderScope.containerOf(tester.element(find.byType(CheckCaptureScreen)));
      expect(c.read(captureCheckedProvider), isTrue);
    });

    testWidgets('Check capture offers Send now for a stuck queue and sends', (tester) async {
      usePhone(tester, logical: const Size(400, 1400));
      final native = FakeNative(smsEnabled: true, smsGranted: true, pending: 2)
        ..batteryIgnored = true
        ..syncClearsPending = true;
      await tester.pumpWidget(
        harness(
          screen: const CheckCaptureScreen(),
          brightness: Brightness.light,
          native: native,
          extra: [serverReachableProvider.overrideWith((ref) async => true)],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('2 waiting to send.'), findsOneWidget);
      await tester.tap(find.textContaining('Send now'));
      await tester.pumpAndSettle();
      expect(native.calls, contains('syncNow'));
      expect(find.text('Everything captured has been sent.'), findsOneWidget);
    });

    testWidgets('Disconnect with unsent captures offers Send now and Discard', (tester) async {
      usePhone(tester, logical: const Size(400, 2400));
      final native = FakeNative(pending: 3)..syncClearsPending = true;
      await tester.pumpWidget(harness(screen: const SettingsScreen(), brightness: Brightness.light, native: native));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.widgetWithText(ListRow, 'Disconnect'), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.widgetWithText(ListRow, 'Disconnect'));
      await tester.pumpAndSettle();
      expect(find.text('3 captures not sent yet'), findsOneWidget);
      await tester.tap(find.text('Send now'));
      await tester.pumpAndSettle();
      expect(native.calls, contains('syncNow'));
      // All sent: the plain confirm follows, then the disconnect.
      expect(find.text('Disconnect this phone?'), findsOneWidget);
      await tester.tap(find.descendant(of: findDialog, matching: find.text('Disconnect')));
      await tester.pumpAndSettle();
      expect(native.calls, contains('clearCredentials'));
    });

    testWidgets('Disconnect: Discard goes ahead without sending', (tester) async {
      usePhone(tester, logical: const Size(400, 2400));
      final native = FakeNative(pending: 1);
      await tester.pumpWidget(harness(screen: const SettingsScreen(), brightness: Brightness.light, native: native));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.widgetWithText(ListRow, 'Disconnect'), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.widgetWithText(ListRow, 'Disconnect'));
      await tester.pumpAndSettle();
      expect(find.text('1 capture not sent yet'), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(native.calls, isNot(contains('syncNow')));
      expect(native.calls, contains('clearCredentials'));
    });

    testWidgets('Disconnect: Cancel keeps everything', (tester) async {
      usePhone(tester, logical: const Size(400, 2400));
      final native = FakeNative(pending: 2);
      await tester.pumpWidget(harness(screen: const SettingsScreen(), brightness: Brightness.light, native: native));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.widgetWithText(ListRow, 'Disconnect'), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.widgetWithText(ListRow, 'Disconnect'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(native.calls, isNot(contains('clearCredentials')));
    });

    testWidgets('Send now that cannot finish says so and offers the choice again', (tester) async {
      usePhone(tester, logical: const Size(400, 2400));
      final native = FakeNative(pending: 2); // sync does not clear
      await tester.pumpWidget(harness(screen: const SettingsScreen(), brightness: Brightness.light, native: native));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.widgetWithText(ListRow, 'Disconnect'), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.widgetWithText(ListRow, 'Disconnect'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send now'));
      await tester.pumpAndSettle();
      expect(find.textContaining("still couldn't be sent"), findsOneWidget);
      expect(find.text('2 captures not sent yet'), findsOneWidget);
    });

    testWidgets('Replace key for a different server asks about unsent captures; same server does not', (tester) async {
      usePhone(tester, logical: const Size(400, 1400));
      final native = FakeNative(pending: 2);
      await tester.pumpWidget(
        harness(
          screen: const ConnectScreen(replacing: true),
          brightness: Brightness.light,
          native: native,
          extra: [keyVerifierProvider.overrideWithValue((url, key) async => 'Amegh')],
        ),
      );
      await tester.pumpAndSettle();
      final key = 'etk_${'ab' * 32}';
      await tester.enterText(find.widgetWithText(TextFormField, 'API key'), key);
      // Same server (prefilled): no prompt.
      await tester.tap(find.widgetWithText(FilledButton, 'Connect'));
      await tester.pumpAndSettle();
      expect(find.text('2 captures not sent yet'), findsNothing);
      expect(native.calls, contains('setCredentials'));
    });

    testWidgets('Replace key to another server: Cancel keeps the old key', (tester) async {
      usePhone(tester, logical: const Size(400, 1400));
      final native = FakeNative(pending: 2);
      await tester.pumpWidget(
        harness(
          screen: const ConnectScreen(replacing: true),
          brightness: Brightness.light,
          native: native,
          extra: [keyVerifierProvider.overrideWithValue((url, key) async => 'Amegh')],
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Server address'), 'https://other.example.com');
      await tester.enterText(find.widgetWithText(TextFormField, 'API key'), 'etk_${'ab' * 32}');
      await tester.tap(find.widgetWithText(FilledButton, 'Connect'));
      // The verifying spinner never settles while the dialog is up.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('2 captures not sent yet'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(native.calls, isNot(contains('setCredentials')));
    });

    testWidgets('Home warns about battery with a Fix button once the checklist is hidden', (tester) async {
      SharedPreferences.setMockInitialValues({'pref.checklistDone.v1': true});
      final prefs = await SharedPreferences.getInstance();
      usePhone(tester, logical: const Size(400, 1600));
      await tester.pumpWidget(
        harness(
          screen: const HomeScreen(),
          brightness: Brightness.light,
          native: FakeNative(smsEnabled: true, smsGranted: true),
          extra: [prefsProvider.overrideWithValue(prefs)],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('may pause capture to save battery'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Fix'), findsOneWidget);
    });

    testWidgets('Home shows no battery warning when Android already allows it', (tester) async {
      SharedPreferences.setMockInitialValues({'pref.checklistDone.v1': true});
      final prefs = await SharedPreferences.getInstance();
      usePhone(tester, logical: const Size(400, 1600));
      await tester.pumpWidget(
        harness(
          screen: const HomeScreen(),
          brightness: Brightness.light,
          native: FakeNative(smsEnabled: true, smsGranted: true)..batteryIgnored = true,
          extra: [prefsProvider.overrideWithValue(prefs)],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('may pause capture to save battery'), findsNothing);
    });

    testWidgets('Original message is masked until Show full message', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: const Scaffold(
            body: RawTextBlock(mask: true, text: 'A/c 123456789012 debited Rs 500.00', label: 'Original message'),
          ),
        ),
      );
      expect(find.textContaining('••••9012'), findsOneWidget);
      expect(find.textContaining('123456789012'), findsNothing);
      await tester.tap(find.text('Show full message'));
      await tester.pump();
      expect(find.textContaining('123456789012'), findsOneWidget);
      expect(find.text('Hide numbers'), findsOneWidget);
    });
  });
}
