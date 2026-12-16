import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/auth/auth_api.dart';
import 'package:trace_money/features/settings/delete_account_sheet.dart';
import 'package:trace_money/theme/tokens.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.status, this.body);
  final int status;
  final Object? body;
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
    });
  }

  @override
  void close({bool force = false}) {}
}

Widget _sheet(Future<void> Function(String) delete, {double scale = 1}) => harness(
  screen: Scaffold(body: SingleChildScrollView(child: DeleteAccountSheet(delete: delete))),
  brightness: Brightness.light,
  textScale: scale,
  native: FakeNative(),
);

void main() {
  group('AuthApi.deleteAccount', () {
    test('posts the password with the cookie to delete-user', () async {
      final a = _Adapter(200, {'success': true});
      await AuthApi(baseUrl: 'https://t.example', dio: Dio()..httpClientAdapter = a).deleteAccount('better-auth.session_token=abc', 'pw');
      expect(a.seen!.uri.toString(), 'https://t.example/api/auth/delete-user');
      expect(a.seen!.method, 'POST');
      expect(a.sent, {'password': 'pw'});
      expect(a.seen!.headers['Cookie'], 'better-auth.session_token=abc');
    });

    test('a wrong password or a refusal throws the envelope', () async {
      final a = _Adapter(400, {'code': 'INVALID_PASSWORD', 'message': 'Invalid password'});
      final api = AuthApi(baseUrl: 'https://t.example', dio: Dio()..httpClientAdapter = a);
      await expectLater(api.deleteAccount('c=1', 'x'), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'INVALID_PASSWORD')));
    });
  });

  group('deleteAccountError', () {
    test('wrong password, refusal, offline', () {
      expect(deleteAccountError(const ApiException(code: 'INVALID_PASSWORD', message: 'Invalid password', status: 400)), 'That password is not right. Try again.');
      expect(
        deleteAccountError(const ApiException(code: 'FORBIDDEN', message: 'You are the only admin, hand over the role first.', status: 403)),
        'You are the only admin, hand over the role first.',
      );
      expect(deleteAccountError(const ApiException(code: 'NETWORK', message: '')), "Couldn't reach the server. Check your connection.");
    });
  });

  group('DeleteAccountSheet', () {
    testWidgets('the final button is red and only "cannot be undone" is emphasised (P5)', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(_sheet((_) async {}));
      await tester.pumpAndSettle();
      final c = tester.element(find.byType(FilledButton)).colors;
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).style!.backgroundColor!.resolve({}), c.expense);
      final para = tester.widget<RichText>(find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().startsWith('This deletes your accounts')));
      final spans = <TextSpan>[];
      para.text.visitChildren((s) {
        if (s is TextSpan && s.style?.color == c.expense) spans.add(s);
        return true;
      });
      expect(spans.map((s) => s.text), ['cannot be undone']);
      expect(para.text.style?.color, c.ink);
    });

    testWidgets('button needs the password and the word DELETE', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(_sheet((_) async {}));
      await tester.pumpAndSettle();
      FilledButton button() => tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button().onPressed, isNull);
      await tester.enterText(find.byKey(const ValueKey('delete-password')), 'secret');
      await tester.enterText(find.byKey(const ValueKey('delete-word')), 'delete me');
      await tester.pump();
      expect(button().onPressed, isNull);
      await tester.enterText(find.byKey(const ValueKey('delete-word')), 'DELETE');
      await tester.pump();
      expect(button().onPressed, isNotNull);
      expect(find.textContaining('cannot be undone'), findsOneWidget);
    });

    testWidgets('a wrong password shows inline and keeps the sheet', (tester) async {
      usePhone(tester);
      String? sent;
      await tester.pumpWidget(_sheet((pw) async {
        sent = pw;
        throw const ApiException(code: 'INVALID_PASSWORD', message: 'Invalid password', status: 400);
      }));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('delete-password')), 'nope');
      await tester.enterText(find.byKey(const ValueKey('delete-word')), 'DELETE');
      await tester.pump();
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(sent, 'nope');
      expect(find.text('That password is not right. Try again.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);
    });

    testWidgets('offline shows the connection line', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(_sheet((_) async => throw const ApiException(code: 'NETWORK', message: '')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('delete-password')), 'pw');
      await tester.enterText(find.byKey(const ValueKey('delete-word')), 'DELETE');
      await tester.pump();
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't reach the server. Check your connection."), findsOneWidget);
    });

    testWidgets('survives 200% text', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(_sheet((_) async {}, scale: 2));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
