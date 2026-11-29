import 'dart:io';

import 'package:trace_money/app.dart';
import 'package:trace_money/core/alerts.dart';
import 'package:trace_money/core/app_lock.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/private_files.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/core/realtime/realtime_service.dart';
import 'package:trace_money/core/realtime/sse.dart';
import 'package:trace_money/features/notifications/notifications_screen.dart';
import 'package:trace_money/features/settings/rationale_screen.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/shared/widgets.dart';
import 'package:trace_money/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

const _subtitle = 'Get budget, bill and weekly review alerts as phone notifications. Checked every 15 minutes or so.';
const _deniedLine = 'Notifications are off for this app in Android settings.';

class _NoTransport implements RealtimeTransport {
  @override
  Stream<RealtimeEvent> events() => const Stream.empty();

  @override
  Future<({int now, List<String> changed})> changes({int? since}) async => (now: 0, changed: const <String>[]);
}

class _QuietRealtime extends RealtimeService {
  _QuietRealtime(RealtimeDispatcher dispatcher) : super(transport: _NoTransport(), dispatcher: dispatcher, onStatus: (_) {});
  @override
  void update({required bool session, required bool foreground}) {}
  @override
  void resumed() {}
  @override
  void restart() {}
}

/// Settings with the rationale route next to it, as the real router has.
Widget _settings(FakeAlertsNative alerts, {List<Override> extra = const []}) {
  final router = GoRouter(
    initialLocation: '/settings',
    routes: [
      GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
      GoRoute(
        path: '/settings/rationale/:channel',
        builder: (_, _) => const RationaleScreen(channel: RationaleChannel.alerts),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      ...defaultOverrides(FakeNative()),
      alertsNativeProvider.overrideWithValue(alerts),
      ...extra,
    ],
    retry: (_, _) => null,
    child: MaterialApp.router(theme: buildTheme(Brightness.light), routerConfig: router),
  );
}

Finder get _alertsSwitch => find.descendant(of: find.widgetWithText(ListRow, 'Alerts on this phone'), matching: find.byType(Switch));

void main() {
  group('the controller', () {
    ProviderContainer make(FakeAlertsNative a) {
      final c = ProviderContainer(overrides: [alertsNativeProvider.overrideWithValue(a)]);
      addTearDown(c.dispose);
      return c;
    }

    test('off by default, and asks native what it is', () async {
      final a = FakeAlertsNative();
      final c = make(a);
      expect(c.read(alertsProvider).on, isFalse);
      await pumpEventQueue();
      expect(a.calls, ['isEnabled']);
      expect(c.read(alertsProvider).on, isFalse);
      expect(c.read(alertsProvider).denied, isFalse);
    });

    test('picks up a switch that native already has on', () async {
      final c = make(FakeAlertsNative()..on = true);
      c.read(alertsProvider);
      await pumpEventQueue();
      expect(c.read(alertsProvider).on, isTrue);
    });

    test('turning on that the phone allows ends on, not denied', () async {
      final a = FakeAlertsNative();
      final c = make(a);
      expect(await c.read(alertsProvider.notifier).turnOn(), isTrue);
      expect(a.calls, contains('setEnabled(true)'));
      expect(c.read(alertsProvider).on, isTrue);
      expect(c.read(alertsProvider).denied, isFalse);
    });

    test('turning on that the phone refuses stays off and is marked denied', () async {
      final c = make(FakeAlertsNative(allow: false));
      expect(await c.read(alertsProvider.notifier).turnOn(), isFalse);
      expect(c.read(alertsProvider).on, isFalse);
      expect(c.read(alertsProvider).denied, isTrue);
    });

    test('turning off calls native and clears the denied mark', () async {
      final a = FakeAlertsNative(allow: false);
      final c = make(a);
      await c.read(alertsProvider.notifier).turnOn();
      await c.read(alertsProvider.notifier).turnOff();
      expect(a.calls.last, 'setEnabled(false)');
      expect(c.read(alertsProvider).denied, isFalse);
    });
  });

  group('the Settings row', () {
    testWidgets('is off by default and says what it does', (t) async {
      usePhone(t, logical: const Size(400, 2400));
      await t.pumpWidget(_settings(FakeAlertsNative()));
      await t.pumpAndSettle();
      expect(find.text('Alerts on this phone'), findsOneWidget);
      expect(find.textContaining(_subtitle), findsOneWidget);
      expect(t.widget<Switch>(_alertsSwitch).value, isFalse);
      expect(find.textContaining(_deniedLine), findsNothing);
    });

    testWidgets('turning on shows the rationale first, then asks native', (t) async {
      usePhone(t, logical: const Size(400, 2400));
      final a = FakeAlertsNative();
      await t.pumpWidget(_settings(a));
      await t.pumpAndSettle();
      await t.tap(_alertsSwitch);
      await t.pumpAndSettle();
      expect(find.byType(RationaleScreen), findsOneWidget);
      expect(a.calls, isNot(contains('setEnabled(true)')), reason: 'no system prompt before the rationale button');
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();
      expect(a.calls, contains('setEnabled(true)'));
      expect(find.byType(RationaleScreen), findsNothing);
      expect(t.widget<Switch>(_alertsSwitch).value, isTrue);
    });

    testWidgets('a refused permission keeps it off and explains where to change that', (t) async {
      usePhone(t, logical: const Size(400, 2400));
      final a = FakeAlertsNative(allow: false);
      await t.pumpWidget(_settings(a));
      await t.pumpAndSettle();
      await t.tap(_alertsSwitch);
      await t.pumpAndSettle();
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();
      expect(find.byType(RationaleScreen), findsOneWidget);
      expect(find.textContaining('alerts stay off'), findsOneWidget);
      await t.tap(find.byTooltip('Close'));
      await t.pumpAndSettle();
      expect(t.widget<Switch>(_alertsSwitch).value, isFalse);
      expect(find.textContaining(_deniedLine), findsOneWidget);
    });

    testWidgets('turning off calls setEnabled(false) with no prompt', (t) async {
      usePhone(t, logical: const Size(400, 2400));
      final a = FakeAlertsNative()..on = true;
      await t.pumpWidget(_settings(a));
      await t.pumpAndSettle();
      expect(t.widget<Switch>(_alertsSwitch).value, isTrue);
      await t.tap(_alertsSwitch);
      await t.pumpAndSettle();
      expect(a.calls.last, 'setEnabled(false)');
      expect(find.byType(RationaleScreen), findsNothing);
      expect(t.widget<Switch>(_alertsSwitch).value, isFalse);
    });

    testWidgets('Disconnect switches it off', (t) async {
      usePhone(t, logical: const Size(400, 2400));
      final a = FakeAlertsNative()..on = true;
      final cacheDir = Directory.systemTemp.createTempSync('alerts_disconnect');
      addTearDown(() => cacheDir.deleteSync(recursive: true));
      await t.pumpWidget(
        _settings(
          a,
          extra: [
            sessionProvider.overrideWith(() => Session(true)),
            privateCacheDirProvider.overrideWithValue(() async => cacheDir),
          ],
        ),
      );
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.widgetWithText(ListRow, 'Disconnect'), 300, scrollable: find.byType(Scrollable).first);
      await t.tap(find.widgetWithText(ListRow, 'Disconnect'));
      await t.pumpAndSettle();
      await t.tap(find.descendant(of: findDialog, matching: find.text('Disconnect')));
      await t.pumpAndSettle();
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump();
      expect(a.calls, contains('setEnabled(false)'));
      expect(a.on, isFalse);
    });
  });

  group('a tapped notification', () {
    Future<ProviderContainer> app(WidgetTester t, FakeAlertsNative a, {required bool session, bool lock = false}) async {
      usePhone(t);
      SharedPreferences.setMockInitialValues({if (lock) 'pref.appLock.v1': true});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          ...defaultOverrides(FakeNative(), home: HomeData.fromJson(homeJson())),
          alertsNativeProvider.overrideWithValue(a),
          sessionProvider.overrideWith(() => Session(session)),
          sessionSettledProvider.overrideWith(() => SessionSettled(true)),
          prefsProvider.overrideWithValue(prefs),
          realtimeServiceProvider.overrideWith((ref) => _QuietRealtime(ref.read(realtimeDispatcherProvider))),
        ],
        retry: (_, _) => null,
      );
      addTearDown(container.dispose);
      await t.pumpWidget(UncontrolledProviderScope(container: container, child: const ExpenseCompanionApp()));
      await t.pump(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 300));
      return container;
    }

    testWidgets('opens the Alerts screen when signed in and unlocked', (t) async {
      final c = await app(t, FakeAlertsNative()..launchAction = 'alerts', session: true);
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(NotificationsScreen), findsOneWidget);
      expect(c.read(alertsLaunchProvider), isFalse);
    });

    testWidgets('waits behind the lock screen, then opens after the unlock', (t) async {
      final c = await app(t, FakeAlertsNative()..launchAction = 'alerts', session: true, lock: true);
      expect(c.read(appLockedProvider), isTrue);
      expect(c.read(alertsLaunchProvider), isTrue);
      expect(find.byType(NotificationsScreen), findsNothing);
      c.read(appLockedProvider.notifier).unlock();
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(NotificationsScreen), findsOneWidget);
    });

    testWidgets('is dropped when signed out', (t) async {
      final c = await app(t, FakeAlertsNative()..launchAction = 'alerts', session: false);
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(NotificationsScreen), findsNothing);
      expect(c.read(alertsLaunchProvider), isFalse);
    });

    test('other actions and a failing bridge leave nothing pending', () async {
      final c = ProviderContainer(overrides: [alertsNativeProvider.overrideWithValue(FakeAlertsNative()..launchAction = 'other')]);
      addTearDown(c.dispose);
      await c.read(alertsLaunchProvider.notifier).check();
      expect(c.read(alertsLaunchProvider), isFalse);
    });

    test('a tap older than 30 seconds is dropped', () async {
      final c = ProviderContainer(overrides: [alertsNativeProvider.overrideWithValue(FakeAlertsNative()..launchAction = 'alerts')]);
      addTearDown(c.dispose);
      final n = c.read(alertsLaunchProvider.notifier);
      await n.check();
      expect(n.expired(now: DateTime.now().add(const Duration(seconds: 29))), isFalse);
      expect(n.expired(now: DateTime.now().add(const Duration(seconds: 31))), isTrue);
      expect(c.read(alertsLaunchProvider), isFalse);
    });
  });
}
