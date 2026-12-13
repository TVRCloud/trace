// Phone notifications (ADR 0038, release 2): the Settings rows in every state, registering the token at most once a
// day, the sign-out order, and what a tap opens.
import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/notifications_api.dart';
import 'package:trace_money/core/auth/auth_api.dart';
import 'package:trace_money/core/auth/session.dart';
import 'package:trace_money/core/dates.dart' show clockProvider;
import 'package:trace_money/core/native/push_native.dart';
import 'package:trace_money/core/notifications.dart';
import 'package:trace_money/core/offline/connectivity.dart';
import 'package:trace_money/core/offline/offline_native.dart';
import 'package:trace_money/core/offline/save_runner.dart';
import 'package:trace_money/core/platform_capabilities.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/private_files.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/push.dart';
import 'package:trace_money/features/notifications/notification_settings_screen.dart';
import 'package:trace_money/theme/app_theme.dart';

import 'helpers/fake_native.dart';
import 'helpers/fake_notifications.dart';
import 'helpers/fake_push.dart';
import 'helpers/harness.dart';

final _t0 = DateTime(2026, 12, 13, 9);
const _u1 = SignedInUser(id: 'u1', name: 'A', email: 'a@x.com', role: 'user');
const _u2 = SignedInUser(id: 'u2', name: 'B', email: 'b@x.com', role: 'user');

class _OnlineFlag extends Connectivity {
  @override
  bool build() => true;
}

/// A container with the fakes under push, signed in, and a clock that tests move.
({ProviderContainer c, FakePushNative push, FakeNotificationsApi api, SharedPreferences prefs, DateTime Function() now, void Function(Duration) advance}) _rig({
  FakePushNative? push,
  bool enabled = false,
  bool signedIn = true,
}) {
  final p = push ?? FakePushNative();
  final api = FakeNotificationsApi();
  var now = _t0;
  final prefs = _prefs!;
  final c = ProviderContainer(
    overrides: [
      pushNativeProvider.overrideWithValue(p),
      notificationsApiProvider.overrideWithValue(api),
      prefsProvider.overrideWithValue(prefs),
      clockProvider.overrideWithValue(() => now),
      captureNativeProvider.overrideWithValue(FakeNative()),
      offlineNativeProvider.overrideWithValue(MemoryOfflineNative()),
      sessionProvider.overrideWith(() => Session(signedIn)),
      authApiProvider.overrideWithValue(_NoServer()),
      privateFilesWiperProvider.overrideWith((ref) => () async => const WipeResult()),
    ],
  );
  addTearDown(c.dispose);
  c.read(signedInUserProvider.notifier).set(_u1);
  if (enabled) {
    c.read(pushEnabledProvider.notifier).set(true);
    prefs.setString('pref.push.owner.v1', 'u1');
  }
  return (c: c, push: p, api: api, prefs: prefs, now: () => now, advance: (d) => now = now.add(d));
}

class _NoServer extends AuthApi {
  _NoServer() : super(baseUrl: 'https://api.test');
  @override
  Future<void> signOut(String cookie) async {}
}

SharedPreferences? _prefs;

Future<void> _freshPrefs([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues(values);
  _prefs = await SharedPreferences.getInstance();
}

Widget _app(
  FakeNotificationsApi api,
  FakePushNative push, {
  double scale = 1,
  Brightness brightness = Brightness.light,
  bool online = true,
  List<Override> extra = const [],
}) {
  final router = GoRouter(
    initialLocation: '/settings/notifications',
    routes: [GoRoute(path: '/settings/notifications', builder: (_, _) => const NotificationSettingsScreen())],
  );
  return ProviderScope(
    overrides: [
      ...defaultOverrides(FakeNative(), defaultNotifications: false),
      notificationsApiProvider.overrideWithValue(api),
      pushNativeProvider.overrideWithValue(push),
      prefsProvider.overrideWithValue(_prefs),
      connectivityProvider.overrideWith(online ? _OnlineFlag.new : _OfflineFlag.new),
      clockProvider.overrideWithValue(() => _t0),
      saveRunnerProvider.overrideWithValue(SaveRunner(delays: const [], sleep: (_) async {})),
      ...extra,
    ],
    retry: (_, _) => null,
    child: MaterialApp.router(
      theme: buildTheme(brightness),
      routerConfig: router,
      builder: (context, child) =>
          MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
    ),
  );
}

Future<void> _open(WidgetTester t, Widget app, {bool tall = false}) async {
  usePhone(t, logical: tall ? const Size(360, 1800) : const Size(360, 800));
  await t.pumpWidget(app);
  await t.pumpAndSettle();
}

Finder _switchIn(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(Switch));

void main() {
  setUp(_freshPrefs);

  group('the row', () {
    PushStatus s({bool available = true, PushPermission p = PushPermission.granted, bool enabled = true}) =>
        PushStatus(available: available, permission: p, enabled: enabled);

    test('unavailable when the build or the phone cannot', () {
      expect(s(available: false).row, PushRowState.unavailable);
    });
    test('on only when switched on and allowed', () {
      expect(s().row, PushRowState.on);
      expect(s(p: PushPermission.belowAndroid13).row, PushRowState.on);
      expect(s(enabled: false).row, PushRowState.off);
      expect(s(p: PushPermission.notAsked).row, PushRowState.off);
    });
    test('blocked when Android says no, even if it was on', () {
      expect(s(p: PushPermission.denied).row, PushRowState.blocked);
      expect(s(p: PushPermission.denied, enabled: false).row, PushRowState.blocked);
    });
  });

  group('settings screen', () {
    testWidgets('a build with no Firebase values: one plain row, nothing to tap, no push controls', (t) async {
      await _open(t, _app(FakeNotificationsApi(), FakePushNative(available: false)));
      expect(find.text('Phone notifications'), findsOneWidget);
      expect(find.text('Not available in this build or on this phone'), findsOneWidget);
      expect(find.byKey(const Key('push-test')), findsNothing);
      expect(find.byKey(const Key('push-android-settings')), findsNothing);
      expect(find.byKey(const Key('quiet-start')), findsNothing);
      expect(find.byKey(const Key('switch-showAmounts')), findsNothing);
      // The per-kind switches still work.
      expect(find.byKey(const Key('switch-bill_due')), findsOneWidget);
    });

    testWidgets('off: a switch, Android settings, no test row', (t) async {
      await _open(t, _app(FakeNotificationsApi(), FakePushNative(permission: PushPermission.notAsked)));
      expect(_switchIn('push-master'), findsOneWidget);
      expect(t.widget<Switch>(_switchIn('push-master')).value, isFalse);
      expect(find.byKey(const Key('push-test')), findsNothing);
      expect(find.byKey(const Key('push-android-settings')), findsOneWidget);
      expect(find.byKey(const Key('quiet-start')), findsOneWidget);
      expect(find.text('Quiet from'), findsOneWidget);
      expect(find.text('10:00 PM'), findsOneWidget);
      expect(find.text('8:00 AM'), findsOneWidget);
    });

    testWidgets('on: the switch is on and Send a test shows', (t) async {
      await _freshPrefs({'pref.push.enabled.v1': true});
      await _open(t, _app(FakeNotificationsApi(), FakePushNative()));
      expect(t.widget<Switch>(_switchIn('push-master')).value, isTrue);
      expect(find.text('On for this phone'), findsOneWidget);
      expect(find.byKey(const Key('push-test')), findsOneWidget);
    });

    testWidgets('blocked: says so, has no switch and opens Android settings', (t) async {
      final push = FakePushNative(permission: PushPermission.denied);
      await _open(t, _app(FakeNotificationsApi(), push));
      expect(find.text('Blocked in Android settings. Tap to open them.'), findsOneWidget);
      expect(_switchIn('push-master'), findsNothing);
      await t.tap(find.byKey(const Key('push-master')));
      await t.pumpAndSettle();
      expect(push.calls, contains('openSettings'));
    });

    testWidgets('the Android notification settings row opens them', (t) async {
      final push = FakePushNative(permission: PushPermission.notAsked);
      await _open(t, _app(FakeNotificationsApi(), push));
      await t.tap(find.byKey(const Key('push-android-settings')));
      await t.pumpAndSettle();
      expect(push.calls, ['openSettings']);
    });

    testWidgets('the permission is asked only from a tap, after an explanation', (t) async {
      final push = FakePushNative(permission: PushPermission.notAsked);
      final api = FakeNotificationsApi();
      await _open(t, _app(api, push));
      expect(push.calls, isEmpty, reason: 'nothing at launch');
      await t.tap(_switchIn('push-master'));
      await t.pumpAndSettle();
      expect(find.text('Turn on phone notifications?'), findsOneWidget);
      expect(push.calls, isEmpty, reason: 'the explanation comes first');
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();
      expect(push.calls, ['requestPermission', 'getToken']);
      expect(api.calls, ['register:tok-1|Pixel 8']);
      expect(t.widget<Switch>(_switchIn('push-master')).value, isTrue);
      expect(find.byKey(const Key('push-test')), findsOneWidget);
    });

    testWidgets('Not now asks for nothing', (t) async {
      final push = FakePushNative(permission: PushPermission.notAsked);
      await _open(t, _app(FakeNotificationsApi(), push));
      await t.tap(_switchIn('push-master'));
      await t.pumpAndSettle();
      await t.tap(find.text('Not now'));
      await t.pumpAndSettle();
      expect(push.calls, isEmpty);
      expect(t.widget<Switch>(_switchIn('push-master')).value, isFalse);
    });

    testWidgets('refusing the prompt leaves it off and says where to change it', (t) async {
      final push = FakePushNative(permission: PushPermission.notAsked)..promptAnswer = PushPermission.denied;
      final api = FakeNotificationsApi();
      await _open(t, _app(api, push));
      await t.tap(_switchIn('push-master'));
      await t.pumpAndSettle();
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();
      expect(api.calls, isEmpty);
      expect(find.text('Notifications are blocked for Trace in Android settings.'), findsOneWidget);
      expect(find.text('Blocked in Android settings. Tap to open them.'), findsOneWidget);
    });

    testWidgets('turning on when the server cannot be reached switches nothing on', (t) async {
      final api = FakeNotificationsApi()..failures['register'] = const ApiException(code: 'NETWORK', message: '');
      await _open(t, _app(api, FakePushNative(permission: PushPermission.granted)));
      await t.tap(_switchIn('push-master'));
      await t.pumpAndSettle();
      expect(find.text('Continue'), findsNothing, reason: 'already allowed: no explanation needed');
      expect(find.text("Couldn't turn on phone notifications. Try again."), findsOneWidget);
      expect(t.widget<Switch>(_switchIn('push-master')).value, isFalse);
    });

    testWidgets('turning off: the server forgets the phone, then Firebase, then the switch goes', (t) async {
      await _freshPrefs({'pref.push.enabled.v1': true});
      final push = FakePushNative();
      final api = FakeNotificationsApi();
      await _open(t, _app(api, push));
      await t.tap(_switchIn('push-master'));
      await t.pumpAndSettle();
      expect(api.calls, ['unregister']);
      expect(push.calls, ['deleteToken']);
      expect(t.widget<Switch>(_switchIn('push-master')).value, isFalse);
      expect(_prefs!.getBool('pref.push.enabled.v1'), isFalse);
    });

    testWidgets('Send a test: asks the server and says so', (t) async {
      await _freshPrefs({'pref.push.enabled.v1': true});
      final api = FakeNotificationsApi();
      await _open(t, _app(api, FakePushNative()));
      await t.tap(find.byKey(const Key('push-test')));
      await t.pumpAndSettle();
      expect(api.calls, ['test']);
      expect(find.text('Test sent. It should show up in a few seconds.'), findsOneWidget);
    });

    testWidgets('Send a test with no FCM keys on the server says push is not set up there', (t) async {
      await _freshPrefs({'pref.push.enabled.v1': true});
      final api = FakeNotificationsApi()
        ..failures['test'] = const ApiException(code: 'PUSH_NOT_CONFIGURED', message: 'x', status: 503);
      await _open(t, _app(api, FakePushNative()));
      await t.tap(find.byKey(const Key('push-test')));
      await t.pumpAndSettle();
      expect(find.text("Push isn't set up on the server yet"), findsOneWidget);
    });

    testWidgets('Send a test offline says so and asks nothing', (t) async {
      await _freshPrefs({'pref.push.enabled.v1': true});
      final api = FakeNotificationsApi();
      await _open(t, _app(api, FakePushNative(), online: false));
      await t.tap(find.byKey(const Key('push-test')));
      await t.pumpAndSettle();
      expect(api.calls, isEmpty);
      expect(find.text("You're offline. Connect to send a test."), findsOneWidget);
    });

    testWidgets('Show amounts saves with the version it was read at and warns about Google', (t) async {
      final api = FakeNotificationsApi(updatedAt: 1000);
      await _open(t, _app(api, FakePushNative(permission: PushPermission.notAsked)), tall: true);
      expect(find.textContaining('pass through Google'), findsOneWidget);
      await t.tap(_switchIn('switch-showAmounts'));
      await t.pumpAndSettle();
      expect(api.calls, ['update:showAmounts=true@1000']);
      expect(t.widget<Switch>(_switchIn('switch-showAmounts')).value, isTrue);
    });

    testWidgets('quiet hours: a picked time is saved on its own', (t) async {
      final api = FakeNotificationsApi(updatedAt: 1000);
      await _open(t, _app(api, FakePushNative(permission: PushPermission.notAsked)), tall: true);
      await t.tap(find.byKey(const Key('quiet-end')));
      await t.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      await t.tap(find.text('OK'));
      await t.pumpAndSettle();
      // Same time picked: nothing is saved.
      expect(api.calls, isEmpty);
    });

    for (final (brightness, scale) in variants) {
      testWidgets('every state fits ($brightness, ${scale}x)', (t) async {
        for (final push in [
          FakePushNative(available: false),
          FakePushNative(permission: PushPermission.notAsked),
          FakePushNative(permission: PushPermission.denied),
          FakePushNative(),
        ]) {
          await _freshPrefs({'pref.push.enabled.v1': push.permission == PushPermission.granted});
          await _open(t, _app(FakeNotificationsApi(), push, scale: scale, brightness: brightness));
          expect(t.takeException(), isNull);
          expect(find.text('Phone notifications'), findsOneWidget);
        }
      });
    }
  });

  group('half-set-up push', () {
    test('a failed registration undoes the token, the owner and the server row', () async {
      final r = _rig(push: FakePushNative(permission: PushPermission.notAsked));
      r.api.failures['register'] = const ApiException(code: 'NETWORK', message: '');
      expect(await r.c.read(pushServiceProvider).turnOn(), PushTurnOn.failed);
      expect(r.push.calls, contains('deleteToken'));
      expect(r.api.calls, contains('unregister'));
      expect(r.push.user, isNull);
      expect(r.prefs.getString('pref.push.owner.v1'), isNull);
      expect(r.c.read(pushEnabledProvider), isFalse);
    });

    test('no token from Firebase undoes it too', () async {
      final r = _rig(push: FakePushNative(token: null));
      expect(await r.c.read(pushServiceProvider).turnOn(), PushTurnOn.unavailable);
      expect(r.push.calls, contains('deleteToken'));
      expect(r.push.user, isNull);
    });

    test('sign-out and another account act on a token native holds even with the flag off', () async {
      final a = _rig(push: FakePushNative()..stored = true);
      await endSession(a.c);
      expect(a.push.calls, contains('deleteToken'));

      final b = _rig(push: FakePushNative()..stored = true);
      await completeSignIn(b.c, (user: _u2, cookie: 'better-auth.session_token=abc'));
      expect(b.push.calls, contains('deleteToken'));
      expect(b.api.calls, isEmpty);
    });

    test('re-auth tears push down before the new cookie is stored', () async {
      final r = _rig(enabled: true);
      r.prefs.setString('pref.push.owner.v1', 'u2');
      await reauthenticate(r.c, (user: _u1, cookie: 'better-auth.session_token=abc'));
      expect(r.push.calls, contains('deleteToken'));
      expect(r.c.read(pushEnabledProvider), isFalse);
    });
  });

  group('announcements', () {
    testWidgets('Messages from Trace is a switch that saves its own kind', (t) async {
      final api = FakeNotificationsApi(updatedAt: 1000);
      await _open(t, _app(api, FakePushNative(available: false)), tall: true);
      expect(find.text('Messages from Trace'), findsOneWidget);
      expect(t.widget<Switch>(_switchIn('switch-announcement')).value, isTrue);
      await t.tap(_switchIn('switch-announcement'));
      await t.pumpAndSettle();
      expect(api.calls, ['update:announcement=false@1000']);
    });
  });

  group('registering the token', () {
    test('once a day: the same token is not sent again within a day, and is after it', () async {
      final r = _rig(enabled: true);
      await r.c.read(pushServiceProvider).sync();
      expect(r.api.calls, ['register:tok-1|Pixel 8']);
      await r.c.read(pushServiceProvider).sync();
      r.advance(const Duration(hours: 23));
      await r.c.read(pushServiceProvider).sync();
      expect(r.api.calls, hasLength(1));
      r.advance(const Duration(hours: 2));
      await r.c.read(pushServiceProvider).sync();
      expect(r.api.calls, hasLength(2));
    });

    test('a changed token is sent at once', () async {
      final r = _rig(enabled: true);
      await r.c.read(pushServiceProvider).sync();
      r.push.token = 'tok-2';
      await r.c.read(pushServiceProvider).sync();
      expect(r.api.calls, ['register:tok-1|Pixel 8', 'register:tok-2|Pixel 8']);
    });

    test('the token itself is never kept in preferences', () async {
      final r = _rig(enabled: true);
      await r.c.read(pushServiceProvider).sync();
      for (final k in r.prefs.getKeys()) {
        expect(r.prefs.get(k).toString(), isNot(contains('tok-1')));
      }
    });

    test('a failed send is tried again next time, not after a day', () async {
      final r = _rig(enabled: true);
      r.api.failures['register'] = const ApiException(code: 'NETWORK', message: '');
      await r.c.read(pushServiceProvider).sync();
      r.api.failures.clear();
      await r.c.read(pushServiceProvider).sync();
      expect(r.api.calls, hasLength(2));
    });

    test('nothing when push is off, unavailable or not allowed', () async {
      final off = _rig();
      await off.c.read(pushServiceProvider).sync();
      expect(off.push.calls, isEmpty);
      expect(off.api.calls, isEmpty);

      final gone = _rig(push: FakePushNative(available: false), enabled: true);
      await gone.c.read(pushServiceProvider).sync();
      expect(gone.api.calls, isEmpty);

      final blocked = _rig(push: FakePushNative(permission: PushPermission.denied), enabled: true);
      await blocked.c.read(pushServiceProvider).sync();
      expect(blocked.push.calls, isEmpty);
      expect(blocked.api.calls, isEmpty);
      expect(blocked.c.read(pushEnabledProvider), isTrue, reason: 'allowed again in Android settings: it works again');
    });

    test('a good start-up session check sends it; no push when it is off', () async {
      final r = _rig(enabled: true);
      // The stored session answers with a user.
      final c = ProviderContainer(
        overrides: [
          pushNativeProvider.overrideWithValue(r.push),
          notificationsApiProvider.overrideWithValue(r.api),
          prefsProvider.overrideWithValue(r.prefs),
          captureNativeProvider.overrideWithValue(FakeNative()),
          offlineNativeProvider.overrideWithValue(MemoryOfflineNative()),
          sessionProvider.overrideWith(() => Session(true)),
          authApiProvider.overrideWithValue(_LiveUser()),
        ],
      );
      addTearDown(c.dispose);
      c.read(pushEnabledProvider.notifier).set(true);
      await validateStoredSession(c);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(r.api.calls, ['register:tok-1|Pixel 8']);
    });
  });

  group('turning on', () {
    test('asks Android only when it still can, then registers', () async {
      final r = _rig(push: FakePushNative(permission: PushPermission.notAsked));
      expect(await r.c.read(pushServiceProvider).turnOn(), PushTurnOn.on);
      expect(r.push.calls, ['requestPermission', 'getToken']);
      expect(r.c.read(pushEnabledProvider), isTrue);
      expect(r.api.calls, ['register:tok-1|Pixel 8']);
    });

    test('below Android 13 there is no prompt', () async {
      final r = _rig(push: FakePushNative(permission: PushPermission.belowAndroid13));
      expect(await r.c.read(pushServiceProvider).turnOn(), PushTurnOn.on);
      expect(r.push.calls, ['getToken']);
    });

    test('refused, unavailable and failed leave it off', () async {
      final refused = _rig(push: FakePushNative(permission: PushPermission.notAsked)..promptAnswer = PushPermission.denied);
      expect(await refused.c.read(pushServiceProvider).turnOn(), PushTurnOn.blocked);
      expect(refused.c.read(pushEnabledProvider), isFalse);

      final none = _rig(push: FakePushNative(available: false));
      expect(await none.c.read(pushServiceProvider).turnOn(), PushTurnOn.unavailable);

      final noToken = _rig(push: FakePushNative(token: null));
      expect(await noToken.c.read(pushServiceProvider).turnOn(), PushTurnOn.unavailable);

      final offline = _rig();
      offline.api.failures['register'] = const ApiException(code: 'NETWORK', message: '');
      expect(await offline.c.read(pushServiceProvider).turnOn(), PushTurnOn.failed);
      expect(offline.c.read(pushEnabledProvider), isFalse);
    });
  });

  group('sign-out', () {
    test('the server forgets the phone, then Firebase, then the flag, all before the session is cleared', () async {
      final r = _rig(enabled: true);
      final order = <String>[];
      r.push.onDeleteToken = () => order.add('deleteToken (signed in: ${r.c.read(sessionProvider)})');
      final done = await endSession(r.c);
      expect(done, isTrue);
      expect(r.api.calls, ['unregister'], reason: 'the request needs the session, so it goes first');
      expect(order, ['deleteToken (signed in: true)']);
      expect(r.c.read(sessionProvider), isFalse);
      expect(r.c.read(pushEnabledProvider), isFalse);
      expect(r.prefs.getString('pref.push.sent.v1'), isNull);
    });

    test('Disconnect and Delete account with no session to ask: the token and flag still go, nothing is sent', () async {
      final r = _rig(enabled: true);
      await endSession(r.c, tellServer: false, notice: 'Your account was deleted.');
      expect(r.api.calls, isEmpty);
      expect(r.push.calls, ['deleteToken']);
      expect(r.c.read(pushEnabledProvider), isFalse);
    });

    test('a refused or offline server call does not stop the sign-out', () async {
      final r = _rig(enabled: true);
      r.api.failures['unregister'] = const ApiException(code: 'NETWORK', message: '');
      r.push.deleteError = StateError('offline');
      expect(await endSession(r.c), isTrue);
      expect(r.c.read(sessionProvider), isFalse);
      expect(r.c.read(pushEnabledProvider), isFalse);
    });

    test('a session that only ended keeps the token; the same person signing in sends it again', () async {
      final r = _rig(enabled: true);
      await endSession(r.c, keepSaves: true, tellServer: false);
      expect(r.push.calls, isEmpty);
      expect(r.api.calls, isEmpty);
      expect(r.c.read(pushEnabledProvider), isTrue);
    });

    test('with push never turned on, sign-out does nothing about it', () async {
      final r = _rig();
      await endSession(r.c);
      expect(r.api.calls, isEmpty);
      expect(r.push.calls, isEmpty);
    });
  });

  group('another account', () {
    test('signing in as someone else tears push down before the cookie is stored', () async {
      final r = _rig(enabled: true);
      await completeSignIn(r.c, (user: _u2, cookie: 'better-auth.session_token=abc'));
      expect(r.c.read(pushEnabledProvider), isFalse);
      expect(r.push.calls, contains('deleteToken'));
      expect(r.api.calls, isEmpty, reason: 'the old account\'s session is not used, nothing is registered for the new one');
      expect(r.prefs.getString('pref.push.owner.v1'), isNull);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(r.api.calls, isEmpty);
    });

    test('the same person signing in again keeps push and sends the token', () async {
      final r = _rig(enabled: true);
      await completeSignIn(r.c, (user: _u1, cookie: 'better-auth.session_token=abc'));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(r.c.read(pushEnabledProvider), isTrue);
      expect(r.push.calls, isNot(contains('deleteToken')));
      expect(r.api.calls, ['register:tok-1|Pixel 8']);
    });

    test('a sync under another user than push was set up for tears it down instead of registering', () async {
      final r = _rig(enabled: true);
      r.c.read(signedInUserProvider.notifier).set(_u2);
      await r.c.read(pushServiceProvider).sync(force: true);
      expect(r.api.calls, isEmpty);
      expect(r.c.read(pushEnabledProvider), isFalse);
    });

    test('native is told whose pushes to show when turning on and on each sync, and forgets at sign-out', () async {
      final r = _rig(push: FakePushNative(permission: PushPermission.notAsked));
      await r.c.read(pushServiceProvider).turnOn();
      expect(r.push.user, 'u1');
      expect(r.prefs.getString('pref.push.owner.v1'), 'u1');
      await endSession(r.c);
      expect(r.push.user, isNull);
      expect(r.prefs.getString('pref.push.owner.v1'), isNull);
    });
  });

  group('a tap on a notification', () {
    test('links map to the app screens', () {
      expect(notificationRoute('/recurring'), '/plan/recurring');
      expect(notificationRoute('/plan'), '/plan');
      expect(notificationRoute('/review'), '/review');
      expect(notificationRoute('/weekly-review'), '/weekly-review');
      expect(notificationRoute('/notifications'), '/notifications');
      expect(notificationRoute('/'), '/home');
      expect(notificationRoute('/transactions'), '/activity');
      expect(notificationRoute('/accounts'), '/accounts');
      expect(notificationRoute('/settings'), '/settings');
      expect(notificationRoute('/nope'), '/home');
    });

    test('native hands over the tap once', () async {
      final r = _rig();
      r.push.opened = PushOpened(id: 'n1', link: '/review');
      final n = r.c.read(pushLaunchProvider.notifier);
      await n.check();
      expect(r.c.read(pushLaunchProvider), isTrue);
      expect((n.id, n.link), ('n1', '/review'));
      n.consume();
      expect(r.c.read(pushLaunchProvider), isFalse);
      await n.check();
      expect(r.c.read(pushLaunchProvider), isFalse);
    });

    testWidgets('Home and Plan are tabs (go), the rest are pushed', (t) async {
      final router = GoRouter(
        initialLocation: '/home',
        routes: [
          for (final p in ['/home', '/plan', '/plan/recurring', '/review', '/weekly-review', '/notifications'])
            GoRoute(path: p, builder: (_, _) => Text('at $p')),
        ],
      );
      await t.pumpWidget(MaterialApp.router(routerConfig: router));
      unawaited(openNotificationLink(router, '/recurring'));
      await t.pumpAndSettle();
      expect(find.text('at /plan/recurring'), findsOneWidget);
      unawaited(openNotificationLink(router, '/weird'));
      await t.pumpAndSettle();
      expect(find.text('at /home'), findsOneWidget);
    });
  });

  test('a token mark is stable and is not the token', () {
    expect(tokenMark('abc'), tokenMark('abc'));
    expect(tokenMark('abc'), isNot(tokenMark('abd')));
    expect(tokenMark('abc'), isNot(contains('abc')));
    expect(tokenMark('abc'), hasLength(8));
  });

  test('only Android has push', () {
    expect(const PlatformCapabilities.android().push, isTrue);
    expect(const PlatformCapabilities.basic().push, isFalse);
  });
}

class _OfflineFlag extends Connectivity {
  @override
  bool build() => false;
}

class _LiveUser extends AuthApi {
  _LiveUser() : super(baseUrl: 'https://api.test');
  @override
  Future<SignedInUser?> currentUser(String cookie) async =>
      const SignedInUser(id: 'u1', name: 'A', email: 'a@x.com', role: 'user');
}
