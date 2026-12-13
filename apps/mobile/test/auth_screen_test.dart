import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/auth/auth_api.dart';
import 'package:trace_money/core/auth/auth_look.dart';
import 'package:trace_money/core/auth/session.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/auth/auth_screen.dart';
import 'package:trace_money/theme/app_theme.dart';

import 'helpers/fake_native.dart';

class _FakeAuth extends AuthApi {
  _FakeAuth() : super(baseUrl: 'https://api.test');
  final calls = <String>[];
  bool taken = false;
  ApiException? signInError;

  static const user = SignedInUser(
    id: 'u1',
    name: 'Amegh',
    email: 'a@example.com',
    role: 'admin',
  );

  @override
  Future<SignIn> signIn({
    required String email,
    required String password,
  }) async {
    calls.add('signIn:$email');
    if (signInError != null) throw signInError!;
    return (user: user, cookie: 'better-auth.session_token=abc');
  }

  @override
  Future<SignIn> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    calls.add('signUp:$name:$email');
    return (user: user, cookie: 'better-auth.session_token=abc');
  }

  @override
  Future<bool> emailAvailable(String email) async {
    calls.add('check:$email');
    return !taken;
  }
}

Widget _app(
  _FakeAuth auth,
  FakeNative native, {
  AuthLook look = AuthLook.dark,
  double scale = 1,
  AuthMode mode = AuthMode.signIn,
}) {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => AuthScreen(initialMode: mode),
      ),
    ],
  );
  return ProviderScope(
    retry: (_, _) => null,
    overrides: [
      authApiProvider.overrideWithValue(auth),
      captureNativeProvider.overrideWithValue(native),
      authLookProvider.overrideWith(() => _Look(look)),
    ],
    child: MaterialApp.router(
      theme: buildTheme(Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: child!,
      ),
      routerConfig: router,
    ),
  );
}

class _Look extends AuthLookState {
  _Look(this._look);
  final AuthLook _look;
  @override
  AuthLook build() => _look;
}

void _phone(WidgetTester t, {Size size = const Size(360, 800)}) {
  t.view.devicePixelRatio = 3;
  t.view.physicalSize = size * 3;
  addTearDown(t.view.reset);
}

void main() {
  testWidgets('the sign-in notice for kept saves has a Forget link that wipes them', (t) async {
    _phone(t);
    await t.pumpWidget(_app(_FakeAuth(), FakeNative(connected: false)));
    await t.pumpAndSettle();
    final container = ProviderScope.containerOf(t.element(find.byType(AuthScreen)));
    container.read(sessionNoticeProvider.notifier).set(sessionEndedWithSavesNotice);
    await t.pumpAndSettle();
    expect(find.text(sessionEndedWithSavesNotice), findsOneWidget);
    await t.tap(find.byKey(const Key('forget-waiting-saves')));
    await t.pumpAndSettle();
    expect(find.text(sessionEndedWithSavesNotice), findsNothing);
    expect(find.byKey(const Key('forget-waiting-saves')), findsNothing);
  });

  for (final look in AuthLook.values) {
    group('sign-in (${look.name} look)', () {
      testWidgets('empty fields show messages and send nothing', (t) async {
        _phone(t);
        final auth = _FakeAuth();
        await t.pumpWidget(
          _app(auth, FakeNative(connected: false), look: look),
        );
        await t.pumpAndSettle();
        await t.tap(find.widgetWithText(FilledButton, 'Sign in'));
        await t.pumpAndSettle();
        expect(find.text('Enter your email.'), findsOneWidget);
        expect(find.text('Enter your password.'), findsOneWidget);
        expect(auth.calls, isEmpty);
      });

      testWidgets(
        'wrong password shows the server message, keeps the email, clears the password',
        (t) async {
          _phone(t);
          final auth = _FakeAuth()
            ..signInError = const ApiException(
              code: 'INVALID_EMAIL_OR_PASSWORD',
              message: 'x',
              status: 401,
            );
          await t.pumpWidget(
            _app(auth, FakeNative(connected: false), look: look),
          );
          await t.pumpAndSettle();
          await t.enterText(find.byType(TextField).at(0), 'a@example.com');
          await t.enterText(find.byType(TextField).at(1), 'wrongwrongwrong');
          await t.tap(find.widgetWithText(FilledButton, 'Sign in'));
          await t.pumpAndSettle();
          expect(find.textContaining("don't match"), findsOneWidget);
          expect(_text(t, 0), 'a@example.com');
          expect(_text(t, 1), '');
        },
      );

      testWidgets(
        'success stores the cookie natively, turns the session on and remembers the user',
        (t) async {
          _phone(t);
          final auth = _FakeAuth();
          final native = FakeNative(connected: false);
          await t.pumpWidget(_app(auth, native, look: look));
          await t.pumpAndSettle();
          final c = ProviderScope.containerOf(
            t.element(find.byType(AuthScreen)),
          );
          await t.enterText(find.byType(TextField).at(0), 'a@example.com');
          await t.enterText(
            find.byType(TextField).at(1),
            'correct horse battery',
          );
          await t.tap(find.widgetWithText(FilledButton, 'Sign in'));
          await t.pump(const Duration(milliseconds: 200));
          await t.pump(const Duration(milliseconds: 200));
          expect(native.storedKey, 'better-auth.session_token=abc');
          expect(c.read(sessionProvider), isTrue);
          expect(c.read(signedInUserProvider)?.isAdmin, isTrue);
        },
      );

      testWidgets('survives 200% text on a short phone', (t) async {
        _phone(t, size: const Size(360, 560));
        await t.pumpWidget(
          _app(_FakeAuth(), FakeNative(connected: false), look: look, scale: 2),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
      });
    });

    group('sign-up (${look.name} look)', () {
      testWidgets(
        'three steps, email checked before moving on, then creates the account',
        (t) async {
          _phone(t);
          final auth = _FakeAuth();
          final native = FakeNative(connected: false);
          await t.pumpWidget(
            _app(auth, native, look: look, mode: AuthMode.signUp),
          );
          await t.pumpAndSettle();
          await t.enterText(find.byType(TextField), 'Amegh');
          await t.tap(find.widgetWithText(FilledButton, 'Continue'));
          await t.pumpAndSettle();
          await t.enterText(find.byType(TextField), 'a@example.com');
          await t.tap(find.widgetWithText(FilledButton, 'Continue'));
          await t.pumpAndSettle();
          expect(auth.calls, contains('check:a@example.com'));
          await t.enterText(find.byType(TextField), 'short');
          await t.tap(find.widgetWithText(FilledButton, 'Create account'));
          await t.pumpAndSettle();
          expect(find.text('Use at least 10 characters.'), findsOneWidget);
          await t.enterText(find.byType(TextField), 'long enough password');
          await t.tap(find.widgetWithText(FilledButton, 'Create account'));
          await t.pump(const Duration(milliseconds: 200));
          await t.pump(const Duration(milliseconds: 200));
          expect(auth.calls.last, 'signUp:Amegh:a@example.com');
          expect(native.storedKey, 'better-auth.session_token=abc');
        },
      );

      testWidgets('a taken email stops on the email step and offers sign in', (
        t,
      ) async {
        _phone(t);
        final auth = _FakeAuth()..taken = true;
        await t.pumpWidget(
          _app(
            auth,
            FakeNative(connected: false),
            look: look,
            mode: AuthMode.signUp,
          ),
        );
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField), 'Amegh');
        await t.tap(find.widgetWithText(FilledButton, 'Continue'));
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField), 'a@example.com');
        await t.tap(find.widgetWithText(FilledButton, 'Continue'));
        await t.pumpAndSettle();
        expect(
          find.text('An account with this email already exists.'),
          findsOneWidget,
        );
        expect(find.text('Sign in with this email'), findsOneWidget);
      });
    });
  }
}

String _text(WidgetTester t, int i) =>
    t.widget<TextField>(find.byType(TextField).at(i)).controller!.text;
