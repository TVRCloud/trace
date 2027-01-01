import 'package:trace_money/core/platform_capabilities.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/update.dart';
import 'package:trace_money/features/activity/activity_screen.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/features/settings/bank_messages_screen.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fonts.dart';
import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

void main() {
  setUpAll(loadRealFonts);
  group('PlatformCapabilities', () {
    test('Android gets everything', () {
      final c = PlatformCapabilities.forPlatform(TargetPlatform.android);
      expect(
        c.smsCapture && c.notificationCapture && c.apkUpdate && c.batteryHelp,
        isTrue,
      );
      expect(
        c.secureWindow && c.widgets,
        isTrue,
      );
      expect(c.autoCapture, isTrue);
    });

    test('every other platform starts with none of the native extras', () {
      for (final p in [
        TargetPlatform.iOS,
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
      ]) {
        final c = PlatformCapabilities.forPlatform(p);
        expect(c.autoCapture, isFalse, reason: '$p');
        expect(
          c.apkUpdate ||
              c.batteryHelp ||
              c.widgets ||
              c.secureWindow,
          isFalse,
          reason: '$p',
        );
      }
    });

    test('the default provider is the Android set, so existing screens keep every row', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(platformCapabilitiesProvider).autoCapture, isTrue);
    });
  });

  const basic = PlatformCapabilities.basic();
  final basicOverride = platformCapabilitiesProvider.overrideWithValue(basic);

  testWidgets(
    'Settings without capture: no capture, bank app, battery or update rows',
    (tester) async {
      usePhone(tester, logical: const Size(400, 2400));
      await tester.pumpWidget(
        harness(
          screen: const SettingsScreen(),
          brightness: Brightness.light,
          extra: [basicOverride],
        ),
      );
      await tester.pumpAndSettle();
      for (final gone in [
        'Bank messages',
        'Bank SMS',
        'Bank-app notifications',
        'Bank apps',
        'Other senders to read',
        'Check capture',
        'Keep capture running',
        'Check for updates',
      ]) {
        expect(
          find.text(gone, skipOffstage: false),
          findsNothing,
          reason: gone,
        );
      }
      // What a server does for you is still here.
      expect(find.text('Categories', skipOffstage: false), findsOneWidget);
    },
  );

  testWidgets('Settings with capture has the Bank messages row and its screen keeps every Android row', (tester) async {
    usePhone(tester, logical: const Size(400, 2400));
    await tester.pumpWidget(
      harness(screen: const SettingsScreen(), brightness: Brightness.light),
    );
    await tester.pumpAndSettle();
    for (final here in ['Bank messages', 'Check for updates']) {
      expect(find.text(here, skipOffstage: false), findsOneWidget, reason: here);
    }
    await tester.pumpWidget(
      harness(screen: const BankMessagesScreen(), brightness: Brightness.light),
    );
    await tester.pumpAndSettle();
    for (final here in [
      'Bank SMS',
      'Bank-app notifications',
      'Bank apps',
      'Keep capture running',
      'Capture log',
    ]) {
      expect(find.text(here, skipOffstage: false), findsOneWidget, reason: here);
    }
  });

  testWidgets(
    'Home without capture: no setup checklist, no capture section, a plain empty state',
    (tester) async {
      usePhone(tester, logical: const Size(400, 1800));
      await tester.pumpWidget(
        harness(
          screen: const HomeScreen(),
          brightness: Brightness.light,
          extra: [basicOverride],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Finish setup'), findsNothing);
      expect(find.text('Turn on capture'), findsNothing);
      expect(find.text('Capture'), findsNothing);
      // The list does render, with the words for a phone that cannot capture.
      expect(find.text('Latest transactions'), findsOneWidget);
    },
  );

  testWidgets('Activity without capture has no Captures segment', (
    tester,
  ) async {
    usePhone(tester, logical: const Size(400, 1000));
    await tester.pumpWidget(
      harness(
        screen: const ActivityScreen(),
        brightness: Brightness.light,
        extra: [basicOverride],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Spent'), findsWidgets);
    expect(find.text('Captures'), findsNothing);
  });

  testWidgets('Activity with capture keeps the Captures segment', (
    tester,
  ) async {
    usePhone(tester, logical: const Size(400, 1000));
    await tester.pumpWidget(
      harness(screen: const ActivityScreen(), brightness: Brightness.light),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filtersButton')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('capturesRow')), findsOneWidget);
  });

  testWidgets('Activity without capture has no capture log row in Filters', (tester) async {
    usePhone(tester, logical: const Size(400, 1000));
    await tester.pumpWidget(
      harness(screen: const ActivityScreen(), brightness: Brightness.light, extra: [basicOverride]),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filtersButton')));
    await tester.pumpAndSettle();
    expect(find.text('Account'), findsOneWidget);
    expect(find.byKey(const Key('capturesRow')), findsNothing);
  });

  test('without the APK update capability nothing asks the server and nothing reaches the update bridge', () async {
    var asked = 0;
    final native = FakeUpdateNative();
    final c = ProviderContainer(
      overrides: [
        basicOverride,
        sessionProvider.overrideWith(() => Session(true)),
        releaseSourceProvider.overrideWithValue(() async {
          asked++;
          return null;
        }),
        updateNativeProvider.overrideWithValue(native),
      ],
    );
    addTearDown(c.dispose);
    final update = c.read(appUpdateProvider.notifier);
    await update.check(force: true);
    await update.install();
    update.openInstallSettings();
    expect(asked, 0);
    expect(native.calls, isEmpty);
    expect(c.read(appUpdateProvider).phase, UpdatePhase.idle);
    expect(c.read(updateBannerProvider), isFalse);
  });

  test('with the capability the same check does ask the server (so the test above proves the gate)', () async {
    var asked = 0;
    final c = ProviderContainer(
      overrides: [
        sessionProvider.overrideWith(() => Session(true)),
        releaseSourceProvider.overrideWithValue(() async {
          asked++;
          return null;
        }),
      ],
    );
    addTearDown(c.dispose);
    await c.read(appUpdateProvider.notifier).check(force: true);
    expect(asked, 1);
  });

  test('the screen-off lock is offered only where the phone can report the screen turning off', () {
    expect(const PlatformCapabilities.android().screenOffLock, isTrue);
    expect(const PlatformCapabilities.basic().screenOffLock, isFalse);
  });
}
