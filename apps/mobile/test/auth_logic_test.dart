import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/auth/auth_api.dart';
import 'package:trace_money/core/auth/auth_look.dart';
import 'package:trace_money/features/auth/auth_errors.dart';
import 'package:trace_money/features/auth/sign_up_steps.dart';

void main() {
  group('AuthApi.sessionCookie', () {
    Headers h(List<String> lines) => Headers.fromMap({'set-cookie': lines});

    test('takes the session token pair and drops the attributes', () {
      expect(
        AuthApi.sessionCookie(
          h([
            'better-auth.session_token=abc.def; Path=/; HttpOnly; SameSite=Lax',
          ]),
        ),
        'better-auth.session_token=abc.def',
      );
    });
    test('knows the __Secure- prefix and skips other cookies', () {
      expect(
        AuthApi.sessionCookie(
          h([
            'other=1; Path=/',
            '__Secure-better-auth.session_token=tok%3D; Secure',
          ]),
        ),
        '__Secure-better-auth.session_token=tok%3D',
      );
    });
    test('null when there is no token or its value is empty', () {
      expect(AuthApi.sessionCookie(h(['other=1'])), isNull);
      expect(
        AuthApi.sessionCookie(h(['better-auth.session_token=; Max-Age=0'])),
        isNull,
      );
      expect(AuthApi.sessionCookie(Headers()), isNull);
    });
  });

  group('sign-up steps', () {
    test('three steps in order, and a field maps to its step', () {
      expect(signUpSteps.map((s) => s.field), [
        SignUpField.name,
        SignUpField.email,
        SignUpField.password,
      ]);
      expect(stepOfField(SignUpField.password), 2);
    });
    test('the earliest step with an error wins', () {
      expect(firstErrorStep([SignUpField.password, SignUpField.email]), 1);
      expect(firstErrorStep(const []), isNull);
    });
    test('name and email rules', () {
      expect(validateName('  '), isNotNull);
      expect(validateName('Amegh'), isNull);
      expect(validateName('x' * 81), isNotNull);
      expect(validateEmail(''), isNotNull);
      expect(validateEmail('nope'), isNotNull);
      expect(validateEmail(' a@b.co '), isNull);
    });
    test('password: min 10, max 128, not the email', () {
      expect(validateNewPassword('short', 'a@b.co'), contains('at least 10'));
      expect(validateNewPassword('x' * 10, 'a@b.co'), isNull);
      expect(validateNewPassword('x' * 128, 'a@b.co'), isNull);
      expect(validateNewPassword('x' * 129, 'a@b.co'), contains('at most 128'));
      expect(
        validateNewPassword('A@b.co.uk.x', 'a@b.co.uk.x'),
        contains('other than your email'),
      );
    });
    test(
      'checklist ticks live; the too-long line shows only when it fails',
      () {
        expect(passwordChecks('short', 'a@b.co').map((c) => c.met), [
          false,
          true,
        ]);
        expect(
          passwordChecks('a long enough one', 'a@b.co').every((c) => c.met),
          isTrue,
        );
        expect(
          passwordChecks('x' * 129).any((c) => c.id == 'notTooLong'),
          isTrue,
        );
        expect(
          passwordChecks('x' * 20).any((c) => c.id == 'notTooLong'),
          isFalse,
        );
      },
    );
  });

  group('server errors in plain words', () {
    test('wrong password', () {
      final e = authFormErrors(
        const ApiException(
          code: 'INVALID_EMAIL_OR_PASSWORD',
          message: 'x',
          status: 401,
        ),
      );
      expect(e.form, contains("don't match"));
    });
    test('email taken goes on the email field', () {
      final e = authFormErrors(
        const ApiException(
          code: 'USER_ALREADY_EXISTS',
          message: 'x',
          status: 422,
        ),
      );
      expect(e.fields[SignUpField.email], contains('already exists'));
    });
    test('rate limit says how long', () {
      final e = authFormErrors(
        const ApiException(
          code: 'RATE_LIMITED',
          message: '',
          status: 429,
          retryAfterSeconds: 12,
        ),
      );
      expect(e.form, contains('12s'));
    });
    test('validation issues land on their fields', () {
      final e = authFormErrors(
        const ApiException(
          code: 'VALIDATION_ERROR',
          message: 'bad',
          details: {
            'issues': [
              {'path': 'password', 'message': 'Too weak.'},
            ],
          },
        ),
      );
      expect(e.fields[SignUpField.password], 'Too weak.');
    });
    test('no network uses the shared copy', () {
      expect(
        authFormErrors(const ApiException(code: 'NETWORK', message: '')).form,
        contains("Couldn't reach"),
      );
    });
  });

  group('auth look', () {
    test('sheet is the only other value; anything unknown is dark', () {
      expect(parseAuthLook('sheet'), AuthLook.sheet);
      expect(parseAuthLook('dark'), AuthLook.dark);
      expect(parseAuthLook('neon'), AuthLook.dark);
      expect(parseAuthLook(null), AuthLook.dark);
    });
  });
}
