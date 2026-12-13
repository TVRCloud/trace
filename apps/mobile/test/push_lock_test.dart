// A tap on a push notification (or a widget button) arrives before the app's resume is handled: the app lock comes first.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trace_money/app.dart';
import 'package:trace_money/core/app_lock.dart';
import 'package:trace_money/core/native/push_native.dart';
import 'package:trace_money/core/notifications.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/push.dart';
import 'package:trace_money/features/review/review_screen.dart';

import 'app_lock_test.dart' show FakeAuth;
import 'helpers/fake_native.dart';
import 'helpers/fake_notifications.dart';
import 'helpers/fake_push.dart';
import 'helpers/harness.dart';

void main() {
  final t0 = DateTime(2026, 12, 14, 12);

  group('isLockDue', () {
    Future<ProviderContainer> container(Map<String, Object> v) async {
      SharedPreferences.setMockInitialValues(v);
      final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(await SharedPreferences.getInstance())]);
      addTearDown(c.dispose);
      return c;
    }

    test('due once the time away reaches the delay, before the resume is handled', () async {
      final c = await container({'pref.appLock.v1': true, 'pref.appLockDelay.v1': 1});
      final n = c.read(appLockedProvider.notifier)..unlock();
      expect(n.isLockDue(now: t0), isFalse, reason: 'in front');
      n.onLifecycle(AppLifecycleState.paused, now: t0);
      expect(n.isLockDue(now: t0.add(const Duration(seconds: 30))), isFalse);
      expect(n.isLockDue(now: t0.add(const Duration(seconds: 61))), isTrue);
      n.onLifecycle(AppLifecycleState.resumed, now: t0.add(const Duration(seconds: 61)));
      expect(n.isLockDue(now: t0.add(const Duration(seconds: 62))), isFalse, reason: 'the locked state takes over');
      expect(c.read(appLockedProvider), isTrue);
    });

    test('not due when the lock is off, or set to lock only when the screen turns off', () async {
      final off = await container({'pref.appLock.v1': false, 'pref.appLockDelay.v1': 0});
      final a = off.read(appLockedProvider.notifier);
      a.onLifecycle(AppLifecycleState.paused, now: t0);
      expect(a.isLockDue(now: t0.add(const Duration(hours: 1))), isFalse);

      final screen = await container({'pref.appLock.v1': true, 'pref.appLockDelay.v1': lockOnScreenOff});
      final b = screen.read(appLockedProvider.notifier)..unlock();
      b.onLifecycle(AppLifecycleState.paused, now: t0);
      expect(b.isLockDue(now: t0.add(const Duration(hours: 1))), isFalse);
    });
  });

  testWidgets('a push tap while the lock is due opens nothing and marks nothing read until the unlock', (t) async {
    usePhone(t);
    SharedPreferences.setMockInitialValues({'pref.appLock.v1': true, 'pref.appLockDelay.v1': 0});
    final prefs = await SharedPreferences.getInstance();
    final api = FakeNotificationsApi(
      pages: [
        [notificationJson(id: 'n1', kind: 'review_digest', link: '/review')],
      ],
    );
    final push = FakePushNative();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          ...defaultOverrides(FakeNative(), defaultNotifications: false),
          sessionProvider.overrideWith(() => Session(true)),
          prefsProvider.overrideWithValue(prefs),
          appAuthProvider.overrideWithValue(FakeAuth(outcomes: [AuthOutcome.cancelled])),
          notificationsApiProvider.overrideWithValue(api),
          pushNativeProvider.overrideWithValue(push),
        ],
        retry: (_, _) => null,
        child: const TraceApp(),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    final c = ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
    c.read(appLockedProvider.notifier).unlock();
    await t.pump();

    // Out of sight; then the tap reaches Dart before the resume is handled.
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    push.opened = PushOpened(id: 'n1', link: '/review');
    await c.read(pushLaunchProvider.notifier).check();
    await t.pump();
    expect(api.calls, isEmpty, reason: 'not marked read while the lock is due');
    expect(find.byType(ReviewScreen), findsNothing);
    expect(c.read(pushLaunchProvider), isTrue, reason: 'held, not dropped');

    // Back in front: the lock shows, still nothing opens.
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pump();
    await t.pump();
    expect(c.read(appLockedProvider), isTrue);
    expect(api.calls, isEmpty);
    expect(find.byType(ReviewScreen), findsNothing);

    // Unlocked: now it opens and is marked read.
    c.read(appLockedProvider.notifier).unlock();
    await t.pump();
    await t.pump();
    expect(api.calls, contains('read:n1'));
    expect(find.byType(ReviewScreen), findsOneWidget);
    expect(c.read(pushLaunchProvider), isFalse);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });
}
