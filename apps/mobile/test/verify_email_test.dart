import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/auth/auth_api.dart';
import 'package:trace_money/core/auth/auth_look.dart';
import 'package:trace_money/core/auth/session.dart';
import 'package:trace_money/core/legal.dart';
import 'package:trace_money/core/offline/connectivity.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/auth/auth_screen.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/features/settings/verify_email_row.dart';
import 'package:trace_money/shared/widgets.dart';
import 'package:trace_money/theme/app_theme.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.status, this.body, {this.headers = const {}});
  final int status;
  final Object? body;
  final Map<String, List<String>> headers;
  RequestOptions? seen;
  Object? sent;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    seen = options;
    if (requestStream != null) {
      final bytes = await requestStream.expand((b) => b).toList();
      sent = jsonDecode(utf8.decode(bytes));
    }
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: ['application/json'],
      ...headers,
    });
  }

  @override
  void close({bool force = false}) {}
}

const _unverified = SignedInUser(id: 'u1', name: 'Amegh', email: 'a@example.com', role: 'user', emailVerified: false);
const _verified = SignedInUser(id: 'u1', name: 'Amegh', email: 'a@example.com', role: 'user', emailVerified: true);

/// The row inside its Account group, the way Profile shows it.
Widget _row({
  required Future<void> Function(String) send,
  Brightness brightness = Brightness.light,
  double scale = 1,
}) => harness(
  screen: Scaffold(
    body: ListView(children: const [GroupedSection(header: 'Account', children: [VerifyEmailRow(user: _unverified)])]),
  ),
  brightness: brightness,
  textScale: scale,
  native: FakeNative(),
  extra: [verificationSenderProvider.overrideWithValue(send)],
);

class _FakeAuth extends AuthApi {
  _FakeAuth() : super(baseUrl: 'https://api.test');
}

class _Look extends AuthLookState {
  _Look(this._look);
  final AuthLook _look;
  @override
  AuthLook build() => _look;
}

Widget _signIn(AuthLook look, UrlOpener opener, {Brightness brightness = Brightness.light, double scale = 1}) {
  final router = GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => const AuthScreen(initialMode: AuthMode.signIn))]);
  return ProviderScope(
    retry: (_, _) => null,
    overrides: [
      authApiProvider.overrideWithValue(_FakeAuth()),
      captureNativeProvider.overrideWithValue(FakeNative(connected: false)),
      authLookProvider.overrideWith(() => _Look(look)),
      urlOpenerProvider.overrideWithValue(opener),
    ],
    child: MaterialApp.router(
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: true),
        child: child!,
      ),
      routerConfig: router,
    ),
  );
}

void main() {
  group('emailVerified on the user', () {
    test('true when the server leaves it out, false only when it says so', () {
      expect(SignedInUser.fromJson({'id': 'u1'}).emailVerified, isTrue);
      expect(SignedInUser.fromJson({'id': 'u1', 'emailVerified': true}).emailVerified, isTrue);
      expect(SignedInUser.fromJson({'id': 'u1', 'emailVerified': false}).emailVerified, isFalse);
    });

    test('is remembered on the phone with the rest of the user', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
      addTearDown(c.dispose);
      c.read(signedInUserProvider.notifier).set(_unverified);
      await Future<void>.delayed(Duration.zero);
      final c2 = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
      addTearDown(c2.dispose);
      expect(c2.read(signedInUserProvider)?.emailVerified, isFalse);
    });
  });

  group('AuthApi.sendVerificationEmail', () {
    test('posts the email and the web callback with the cookie', () async {
      final a = _Adapter(200, {'status': true});
      await AuthApi(baseUrl: 'https://t.example', dio: Dio()..httpClientAdapter = a).sendVerificationEmail(
        cookie: 'better-auth.session_token=abc',
        email: ' a@example.com ',
        callbackUrl: verifyEmailCallbackUri.toString(),
      );
      expect(a.seen!.uri.toString(), 'https://t.example/api/auth/send-verification-email');
      expect(a.seen!.method, 'POST');
      expect(a.sent, {'email': 'a@example.com', 'callbackURL': verifyEmailCallbackUri.toString()});
      expect(a.seen!.headers['Cookie'], 'better-auth.session_token=abc');
      expect(verifyEmailCallbackUri.path, '/app');
    });

    test('a 400 EMAIL_ALREADY_VERIFIED is read as already verified', () async {
      final a = _Adapter(400, {'code': 'EMAIL_ALREADY_VERIFIED', 'message': 'Email is already verified'});
      final api = AuthApi(baseUrl: 'https://t.example', dio: Dio()..httpClientAdapter = a);
      await expectLater(
        api.sendVerificationEmail(cookie: 'c=1', email: 'a@example.com', callbackUrl: 'https://w/app'),
        throwsA(isA<ApiException>().having(isAlreadyVerified, 'already verified', isTrue)),
      );
      expect(isAlreadyVerified(const ApiException(code: 'VALIDATION_ERROR', message: 'Bad email')), isFalse);
      expect(isAlreadyVerified(const ApiException(code: 'BAD_REQUEST', message: 'Email is already verified')), isTrue);
    });

    test('a 429 carries Retry-After', () async {
      final a = _Adapter(429, {'code': 'RATE_LIMITED', 'message': 'Too many requests'}, headers: {
        'retry-after': ['90'],
      });
      final api = AuthApi(baseUrl: 'https://t.example', dio: Dio()..httpClientAdapter = a);
      await expectLater(
        api.sendVerificationEmail(cookie: 'c=1', email: 'a@example.com', callbackUrl: 'https://w/app'),
        throwsA(isA<ApiException>().having((e) => e.isRateLimited, 'rate limited', isTrue).having((e) => e.retryAfterSeconds, 'retry', 90)),
      );
    });
  });

  test('Retry-After in words', () {
    expect(retryAfterWords(null), 'in a few minutes');
    expect(retryAfterWords(1), 'in 1 second');
    expect(retryAfterWords(45), 'in 45 seconds');
    expect(retryAfterWords(60), 'in 1 minute');
    expect(retryAfterWords(61), 'in 2 minutes');
  });

  test('forgot password opens the web page', () {
    expect(forgotPasswordUri.path, '/forgot-password');
    expect(forgotPasswordUri.scheme, 'https');
  });

  group('Verify your email row', () {
    for (final (brightness, scale) in variants) {
      testWidgets('sending, then Check your inbox (${brightness.name}, ${scale}x)', (t) async {
        usePhone(t);
        final done = Completer<void>();
        final sent = <String>[];
        await t.pumpWidget(_row(
          send: (email) {
            sent.add(email);
            return done.future;
          },
          brightness: brightness,
          scale: scale,
        ));
        await t.pumpAndSettle();
        expect(find.text('Verify your email'), findsOneWidget);
        expect(find.textContaining('Open the link we sent to a@example.com'), findsOneWidget);
        final button = find.widgetWithText(TextButton, 'Resend email');
        expect(t.getSize(button).height, greaterThanOrEqualTo(48));
        await t.tap(button);
        await t.pump();
        expect(find.text('Sending…'), findsOneWidget);
        expect(t.widget<TextButton>(find.byType(TextButton)).onPressed, isNull);
        done.complete();
        await t.pumpAndSettle();
        expect(sent, ['a@example.com']);
        expect(find.textContaining('Check your inbox'), findsOneWidget);
        expect(find.byType(TextButton), findsNothing);
        expect(t.takeException(), isNull);
      });

      testWidgets('rate limited says when to try again (${brightness.name}, ${scale}x)', (t) async {
        usePhone(t);
        await t.pumpWidget(_row(
          send: (_) async =>
              throw const ApiException(code: 'RATE_LIMITED', message: '', status: 429, retryAfterSeconds: 120),
          brightness: brightness,
          scale: scale,
        ));
        await t.pumpAndSettle();
        await t.tap(find.widgetWithText(TextButton, 'Resend email'));
        await t.pumpAndSettle();
        expect(find.text("You've asked for a few already. Try again in 2 minutes."), findsOneWidget);
        expect(find.widgetWithText(TextButton, 'Try again'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('an error offers Try again, which sends again', (t) async {
      usePhone(t);
      var calls = 0;
      await t.pumpWidget(_row(
        send: (_) async {
          calls++;
          if (calls == 1) throw const ApiException(code: 'NETWORK', message: '');
        },
      ));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(TextButton, 'Resend email'));
      await t.pumpAndSettle();
      expect(find.text("Couldn't reach the server. Check your connection."), findsOneWidget);
      await t.tap(find.widgetWithText(TextButton, 'Try again'));
      await t.pumpAndSettle();
      expect(calls, 2);
      expect(find.textContaining('Check your inbox'), findsOneWidget);
    });

    testWidgets('offline says so and still lets the person try', (t) async {
      usePhone(t);
      await t.pumpWidget(_row(send: (_) async {}));
      await t.pumpAndSettle();
      ProviderScope.containerOf(t.element(find.byType(VerifyEmailRow))).read(connectivityProvider.notifier).failed();
      await t.pumpAndSettle();
      expect(find.textContaining("You're offline"), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Resend email'), findsOneWidget);
    });

    testWidgets('already verified on the web: the user is marked verified', (t) async {
      usePhone(t);
      await t.pumpWidget(_row(
        send: (_) async =>
            throw const ApiException(code: 'EMAIL_ALREADY_VERIFIED', message: 'Email is already verified', status: 400),
      ));
      await t.pumpAndSettle();
      final c = ProviderScope.containerOf(t.element(find.byType(VerifyEmailRow)));
      c.read(signedInUserProvider.notifier).set(_unverified);
      await t.tap(find.widgetWithText(TextButton, 'Resend email'));
      await t.pumpAndSettle();
      expect(c.read(signedInUserProvider)?.emailVerified, isTrue);
    });

    testWidgets('Profile shows the row only while the email is unverified', (t) async {
      usePhone(t, logical: const Size(400, 2400));
      await t.pumpWidget(harness(screen: const SettingsScreen(), brightness: Brightness.light));
      await t.pumpAndSettle();
      expect(find.byType(VerifyEmailRow), findsNothing);
      ProviderScope.containerOf(t.element(find.byType(SettingsScreen))).read(signedInUserProvider.notifier).set(_unverified);
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.byType(VerifyEmailRow), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Verify your email'), findsOneWidget);
      expect(find.byTooltip('Not verified'), findsOneWidget);
    });

    testWidgets('Profile marks a verified email with a seal', (t) async {
      usePhone(t, logical: const Size(400, 2400));
      await t.pumpWidget(harness(screen: const SettingsScreen(), brightness: Brightness.light));
      await t.pumpAndSettle();
      ProviderScope.containerOf(t.element(find.byType(SettingsScreen))).read(signedInUserProvider.notifier).set(_verified);
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.byTooltip('Verified'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.byTooltip('Verified'), findsOneWidget);
      expect(find.byType(VerifyEmailRow), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Email, a@example.com, verified')), findsOneWidget);
    });
  });

  group('Forgot password on sign-in', () {
    for (final look in AuthLook.values) {
      for (final (brightness, scale) in variants) {
        testWidgets('opens the web page (${look.name}, ${brightness.name}, ${scale}x)', (t) async {
          usePhone(t, logical: scale > 1 ? const Size(360, 560) : const Size(360, 800));
          final opened = <Uri>[];
          await t.pumpWidget(_signIn(look, (u) async {
            opened.add(u);
            return true;
          }, brightness: brightness, scale: scale));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          final link = find.widgetWithText(TextButton, 'Forgot password?');
          await t.ensureVisible(link);
          await t.pumpAndSettle();
          expect(t.getSize(link).height, greaterThanOrEqualTo(48));
          expect(t.getSize(link).width, greaterThanOrEqualTo(48));
          await t.tap(link);
          await t.pumpAndSettle();
          expect(opened, [forgotPasswordUri]);
        });
      }
    }

    testWidgets('says where to go when no browser opens', (t) async {
      usePhone(t);
      await t.pumpWidget(_signIn(AuthLook.sheet, (_) async => false));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(TextButton, 'Forgot password?'));
      await t.pumpAndSettle();
      expect(find.textContaining("Couldn't open the browser"), findsOneWidget);
    });

    testWidgets('has a button label for screen readers', (t) async {
      usePhone(t);
      final handle = t.ensureSemantics();
      await t.pumpWidget(_signIn(AuthLook.dark, (_) async => true));
      await t.pumpAndSettle();
      expect(
        t.getSemantics(find.widgetWithText(TextButton, 'Forgot password?')),
        matchesSemantics(label: 'Forgot password?', hint: 'Opens the browser', isButton: true, hasTapAction: true, isEnabled: true, hasEnabledState: true, isFocusable: true, hasFocusAction: true),
      );
      handle.dispose();
    });
  });
}
