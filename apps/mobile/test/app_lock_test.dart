import 'package:trace_money/shared/widgets/rows.dart';
import 'package:trace_money/app.dart';
import 'package:trace_money/core/app_lock.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/lock/lock_screen.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_native.dart';
import 'helpers/finders.dart';
import 'helpers/harness.dart';

class FakeAuth implements AppAuth {
  FakeAuth({this.supported = true, List<AuthOutcome>? outcomes}) : outcomes = outcomes ?? [AuthOutcome.success];
  final bool supported;
  final List<AuthOutcome> outcomes;
  int asked = 0;

  @override
  Future<bool> available() async => supported;

  @override
  Future<AuthOutcome> authenticate(String reason) async {
    asked++;
    return outcomes.length > 1 ? outcomes.removeAt(0) : outcomes.first;
  }
}

Future<SharedPreferences> prefsWith(Map<String, Object> v) async {
  SharedPreferences.setMockInitialValues(v);
  return SharedPreferences.getInstance();
}

Widget app(SharedPreferences prefs, FakeAuth auth) => ProviderScope(
  overrides: [
    ...defaultOverrides(FakeNative()),
    sessionProvider.overrideWith(() => Session(true)),
    prefsProvider.overrideWithValue(prefs),
    appAuthProvider.overrideWithValue(auth),
  ],
  retry: (_, _) => null,
  child: const TraceApp(),
);

void main() {
  group('when the lock comes back', () {
    Future<ProviderContainer> container(Map<String, Object> v) async {
      final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(await prefsWith(v))]);
      addTearDown(c.dispose);
      return c;
    }

    final t0 = DateTime(2026, 10, 16, 12);

    test('after the delay', () async {
      final c = await container({'pref.appLock.v1': true, 'pref.appLockDelay.v1': 1});
      final n = c.read(appLockedProvider.notifier);
      n.unlock();
      n.onLifecycle(AppLifecycleState.hidden, now: t0);
      n.onLifecycle(AppLifecycleState.paused, now: t0.add(const Duration(seconds: 1)));
      n.onLifecycle(AppLifecycleState.resumed, now: t0.add(const Duration(seconds: 30)));
      expect(c.read(appLockedProvider), isFalse, reason: 'back within a minute');
      n.onLifecycle(AppLifecycleState.paused, now: t0);
      n.onLifecycle(AppLifecycleState.resumed, now: t0.add(const Duration(seconds: 90)));
      expect(c.read(appLockedProvider), isTrue);
    });

    test('immediately when the delay is 0', () async {
      final c = await container({'pref.appLock.v1': true, 'pref.appLockDelay.v1': 0});
      final n = c.read(appLockedProvider.notifier)..unlock();
      n.onLifecycle(AppLifecycleState.paused, now: t0);
      n.onLifecycle(AppLifecycleState.resumed, now: t0);
      expect(c.read(appLockedProvider), isTrue);
    });

    test('an inactive blip (a system dialog) does not lock', () async {
      final c = await container({'pref.appLock.v1': true, 'pref.appLockDelay.v1': 0});
      final n = c.read(appLockedProvider.notifier)..unlock();
      n.onLifecycle(AppLifecycleState.inactive, now: t0);
      n.onLifecycle(AppLifecycleState.resumed, now: t0.add(const Duration(minutes: 10)));
      expect(c.read(appLockedProvider), isFalse);
    });

    test('screen-off choice: leaving the app never locks, the screen going dark does', () async {
      final c = await container({'pref.appLock.v1': true, 'pref.appLockDelay.v1': lockOnScreenOff});
      final n = c.read(appLockedProvider.notifier)..unlock();
      n.onLifecycle(AppLifecycleState.paused, now: t0);
      n.onLifecycle(AppLifecycleState.resumed, now: t0.add(const Duration(hours: 3)));
      expect(c.read(appLockedProvider), isFalse);
      n.onScreenOff();
      expect(c.read(appLockedProvider), isTrue);
    });

    test('a screen-off event does nothing for the timed choices', () async {
      final c = await container({'pref.appLock.v1': true, 'pref.appLockDelay.v1': 5});
      final n = c.read(appLockedProvider.notifier)..unlock();
      n.onScreenOff();
      expect(c.read(appLockedProvider), isFalse);
    });

    test('never when the lock is off', () async {
      final c = await container({});
      final n = c.read(appLockedProvider.notifier);
      n.onLifecycle(AppLifecycleState.paused, now: t0);
      n.onLifecycle(AppLifecycleState.resumed, now: t0.add(const Duration(hours: 5)));
      expect(c.read(appLockedProvider), isFalse);
    });
  });

  testWidgets('a locked app shows the lock first, and the fingerprint opens it', (tester) async {
    usePhone(tester);
    final auth = FakeAuth();
    await tester.pumpWidget(app(await prefsWith({'pref.appLock.v1': true}), auth));
    await tester.pumpAndSettle();
    expect(auth.asked, 1, reason: 'asks by itself');
    expect(find.byType(LockScreen), findsNothing, reason: 'success unlocked it');
    expect(pageTitle('Home'), findsOneWidget);
  });

  testWidgets('dismissing the prompt keeps it locked, and Unlock asks again', (tester) async {
    usePhone(tester);
    final auth = FakeAuth(outcomes: [AuthOutcome.cancelled, AuthOutcome.success]);
    await tester.pumpWidget(app(await prefsWith({'pref.appLock.v1': true}), auth));
    await tester.pumpAndSettle();
    expect(find.byType(LockScreen), findsOneWidget);
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(find.byType(LockScreen), findsNothing);
    expect(auth.asked, 2);
  });

  testWidgets('a removed phone screen lock does not lock the person out', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(app(await prefsWith({'pref.appLock.v1': true}), FakeAuth(outcomes: [AuthOutcome.notSet])));
    await tester.pumpAndSettle();
    expect(find.byType(LockScreen), findsNothing);
  });

  group('Settings', () {
    Future<ProviderContainer> open(WidgetTester tester, FakeAuth auth, [Map<String, Object> v = const {}]) async {
      usePhone(tester, logical: const Size(400, 2000));
      await tester.pumpWidget(
        harness(
          screen: const SettingsScreen(),
          brightness: Brightness.light,
          extra: [prefsProvider.overrideWithValue(await prefsWith(v)), appAuthProvider.overrideWithValue(auth)],
        ),
      );
      await tester.pumpAndSettle();
      return ProviderScope.containerOf(tester.element(find.byType(SettingsScreen)));
    }

    testWidgets('turning the lock on proves the person can pass it first', (tester) async {
      final c = await open(tester, FakeAuth());
      await tester.tap(find.descendant(of: find.widgetWithText(ListRow, 'Lock the app'), matching: find.byType(Switch)));
      await tester.pumpAndSettle();
      expect(c.read(appLockEnabledProvider), isTrue);
      expect(find.text('Ask again'), findsOneWidget);
    });

    testWidgets('no phone screen lock set: stays off and says why', (tester) async {
      final c = await open(tester, FakeAuth(supported: false));
      await tester.tap(find.descendant(of: find.widgetWithText(ListRow, 'Lock the app'), matching: find.byType(Switch)));
      await tester.pumpAndSettle();
      expect(c.read(appLockEnabledProvider), isFalse);
      expect(find.text("Set a screen lock in your phone's settings first."), findsOneWidget);
    });

    testWidgets('a cancelled prompt leaves the lock off', (tester) async {
      final c = await open(tester, FakeAuth(outcomes: [AuthOutcome.cancelled]));
      await tester.tap(find.descendant(of: find.widgetWithText(ListRow, 'Lock the app'), matching: find.byType(Switch)));
      await tester.pumpAndSettle();
      expect(c.read(appLockEnabledProvider), isFalse);
    });

    testWidgets('Lock now locks the app at once', (tester) async {
      final c = await open(tester, FakeAuth(), {'pref.appLock.v1': true});
      c.read(appLockedProvider.notifier).unlock();
      await tester.tap(find.text('Lock now'));
      await tester.pump();
      expect(c.read(appLockedProvider), isTrue);
    });

    testWidgets('Ask again cycles 1 minute, 5 minutes, screen off, immediately', (tester) async {
      final c = await open(tester, FakeAuth(), {'pref.appLock.v1': true});
      expect(find.text('After 1 minute'), findsOneWidget);
      await tester.tap(find.text('Ask again'));
      await tester.pump();
      expect(c.read(appLockDelayProvider), 5);
      await tester.tap(find.text('Ask again'));
      await tester.pump();
      expect(c.read(appLockDelayProvider), lockOnScreenOff);
      expect(find.text('When screen turns off'), findsOneWidget);
      await tester.tap(find.text('Ask again'));
      await tester.pump();
      expect(c.read(appLockDelayProvider), 0);
      expect(find.text('Immediately'), findsOneWidget);
    });
  });
}
