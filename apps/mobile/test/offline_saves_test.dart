import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trace_money/core/accounts.dart';
import 'package:trace_money/core/api/accounts_api.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/transactions_api.dart';
import 'package:trace_money/core/auth/app_config.dart';
import 'package:trace_money/core/auth/auth_api.dart';
import 'package:trace_money/core/auth/reauth.dart';
import 'package:trace_money/core/auth/session.dart';
import 'package:trace_money/core/dates.dart';
import 'package:trace_money/features/auth/reauth_sheet.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/offline/connectivity.dart';
import 'package:trace_money/core/offline/drafts.dart';
import 'package:trace_money/core/offline/offline_native.dart';
import 'package:trace_money/core/offline/pending_writes.dart';
import 'package:trace_money/core/offline/resume_gate.dart';
import 'package:trace_money/core/offline/save_runner.dart';
import 'package:trace_money/core/offline/write_recorder.dart';
import 'package:trace_money/core/private_files.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/push.dart';
import 'package:trace_money/core/providers.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

typedef Answer = ({int status, Object? body, Map<String, List<String>>? headers});

/// Answers each request from [answers] in turn (the last one repeats); an [Exception] in the list is thrown.
class ScriptAdapter implements HttpClientAdapter {
  ScriptAdapter(this.answers);
  final List<Object> answers;
  final requests = <({RequestOptions o, Object? body})>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    Object? body;
    if (requestStream != null) {
      final bytes = await requestStream.expand((b) => b).toList();
      body = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
    }
    requests.add((o: options, body: body));
    final a = answers[(requests.length - 1).clamp(0, answers.length - 1)];
    if (a is DioExceptionType) throw DioException(requestOptions: options, type: a);
    final r = a as Answer;
    return ResponseBody.fromString(
      r.body == null ? '' : jsonEncode(r.body),
      r.status,
      headers: {Headers.contentTypeHeader: ['application/json'], ...?r.headers},
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Runs [hook] once, during the first request (a save queued while a flush is sending).
class _HookAdapter extends ScriptAdapter {
  _HookAdapter(super.answers, this.hook);
  Future<void> Function()? hook;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final h = hook;
    hook = null;
    if (h != null) await h();
    return super.fetch(options, requestStream, cancelFuture);
  }
}

Answer ans(int status, [Object? body, Map<String, List<String>>? headers]) => (status: status, body: body, headers: headers);

class _DeadSession extends AuthApi {
  _DeadSession() : super(baseUrl: 'https://api.test');
  @override
  Future<SignedInUser?> currentUser(String cookie) async => null;
}

class _LiveSession extends AuthApi {
  _LiveSession(this.user) : super(baseUrl: 'https://api.test');
  final SignedInUser user;
  @override
  Future<SignedInUser?> currentUser(String cookie) async => user;
}

class _Auth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async =>
      (baseUrl: 'https://api.test', authorization: 'better-auth.session_token=t');
}

ReviewApi apiOver(ScriptAdapter a, {ReauthHandler? onAuthFailure}) =>
    ReviewApi(auth: _Auth(), dio: Dio()..httpClientAdapter = a, onAuthFailure: onAuthFailure);

Map<String, Object?> txnJson(String id) => {
  'id': id,
  'type': 'expense',
  'amount': 25000,
  'accountId': 'a1',
  'occurredAt': 1,
  'localDate': '2026-12-10',
};

/// A runner that never really waits, and remembers how long it would have.
SaveRunner quickRunner(List<Duration> slept, {Duration budget = const Duration(seconds: 25)}) => SaveRunner(
  sleep: (d) async => slept.add(d),
  maxJitter: Duration.zero,
  budget: budget,
);

void main() {
  group('SaveRunner', () {
    test('retries a network error and a timeout with the same id and body, then saves', () async {
      final a = ScriptAdapter([
        DioExceptionType.connectionError,
        DioExceptionType.receiveTimeout,
        ans(201, txnJson('t-1')),
      ]);
      final slept = <Duration>[];
      final api = TransactionsApi(apiOver(a));
      final r = await quickRunner(slept).run(
        () => api.create(id: 't-1', type: 'expense', amount: 25000, accountId: 'a1', categoryId: 'c1', date: DateTime(2026, 12, 10)),
      );
      expect(r, isA<Saved<LedgerTransaction>>());
      expect(a.requests, hasLength(3));
      final bodies = {for (final q in a.requests) jsonEncode(q.body)};
      expect(bodies, hasLength(1), reason: 'every try sends the same body');
      expect((a.requests.first.body! as Map)['id'], 't-1');
      expect(slept, const [Duration(seconds: 1), Duration(seconds: 2)]);
    });

    test('every try of a write keeps one Idempotency-Key', () async {
      final a = ScriptAdapter([DioExceptionType.connectionError, ans(200, {})]);
      final api = apiOver(a);
      final r = await quickRunner([]).run(() => api.write('POST', '/api/review/confirm-all'));
      expect(r, isA<Saved<Object?>>());
      final keys = {for (final q in a.requests) q.o.headers['Idempotency-Key']};
      expect(keys, hasLength(1));
      expect(keys.single, isNotNull);
    });

    test('a timeout on every try is offline and unknown, never a failure, with the writes to queue', () async {
      final a = ScriptAdapter([DioExceptionType.receiveTimeout]);
      final api = TransactionsApi(apiOver(a));
      final r = await quickRunner([]).run(
        () => api.create(id: 't-2', type: 'expense', amount: 100, accountId: 'a1', categoryId: 'c1', date: DateTime(2026)),
      );
      expect(r, isA<SaveOffline<LedgerTransaction>>());
      final off = r as SaveOffline<LedgerTransaction>;
      expect(off.unknown, isTrue);
      expect(a.requests, hasLength(4), reason: 'the first try and three retries');
      expect(off.writes.single.method, 'POST');
      expect((off.writes.single.body! as Map)['id'], 't-2');
    });

    test('stops retrying when the overall budget would be passed', () async {
      final a = ScriptAdapter([DioExceptionType.connectionError]);
      final r = await quickRunner([], budget: const Duration(milliseconds: 1500)).run(
        () => apiOver(a).request('POST', '/api/x', body: const {}),
      );
      expect(r, isA<SaveOffline<Object?>>());
      expect(a.requests.length, lessThan(4));
    });

    test('a repeated delete that answers not found, or 204 with no body, counts as done', () async {
      final gone = ScriptAdapter([ans(404, {'code': 'NOT_FOUND', 'message': 'gone'})]);
      final r1 = await quickRunner([]).run(() => TransactionsApi(apiOver(gone)).delete('t'), deleting: true);
      expect(r1, isA<Saved<LedgerTransaction?>>());
      final empty = ScriptAdapter([ans(204)]);
      final r2 = await quickRunner([]).run(() => TransactionsApi(apiOver(empty)).delete('t'), deleting: true);
      expect(r2, isA<Saved<LedgerTransaction?>>());
      expect((r2 as Saved<LedgerTransaction?>).value, isNull);
    });

    test('an edit sends its base updatedAt; a 409 with other values is a conflict with the latest row', () async {
      final a = ScriptAdapter([
        ans(409, {'code': 'CONFLICT', 'message': 'changed', 'current': {...txnJson('t'), 'amount': 999}}),
      ]);
      final r = await quickRunner([]).run(
        () => TransactionsApi(apiOver(a)).update('t', {'amount': 500}, baseUpdatedAt: 1234),
      );
      expect(a.requests.single.o.headers['X-Base-Updated-At'], '1234');
      expect(r, isA<SaveConflict<LedgerTransaction>>());
      expect((r as SaveConflict<LedgerTransaction>).current?['amount'], 999);
    });

    test('a retried edit answered 409 with exactly what it sent is settled, not a conflict', () async {
      final a = ScriptAdapter([
        DioExceptionType.receiveTimeout,
        ans(409, {'code': 'CONFLICT', 'message': 'changed', 'current': {...txnJson('t'), 'amount': 500}}),
      ]);
      final r = await quickRunner([]).run(() => TransactionsApi(apiOver(a)).update('t', {'amount': 500}, baseUpdatedAt: 1));
      expect(r, isA<Saved<LedgerTransaction>>());
    });

    test('429 waits for Retry-After, then tries again', () async {
      final a = ScriptAdapter([
        ans(429, {'code': 'RATE_LIMITED', 'message': 'slow down'}, {'retry-after': ['3']}),
        ans(200, {}),
      ]);
      final slept = <Duration>[];
      final r = await quickRunner(slept).run(() => apiOver(a).request('PATCH', '/api/settings', body: const {}));
      expect(r, isA<Saved<Object?>>());
      expect(slept, const [Duration(seconds: 3)]);
    });

    test('a refusal is not retried; any error, not only ApiException, ends as SaveFailed', () async {
      final a = ScriptAdapter([ans(400, {'code': 'VALIDATION_ERROR', 'message': 'bad'})]);
      final r = await quickRunner([]).run(() => apiOver(a).request('POST', '/api/x', body: const {}));
      expect(r, isA<SaveFailed<Object?>>());
      expect(a.requests, hasLength(1));
      final crash = await quickRunner([]).run<void>(() async => throw StateError('bug'));
      expect(crash, isA<SaveFailed<void>>());
      expect((crash as SaveFailed<void>).message, 'Something went wrong. Try again.');
    });

    test('says the connection is weak after the slow mark', () async {
      var slow = false;
      final r = await SaveRunner(slowAfter: const Duration(milliseconds: 1)).run(() async {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        return 1;
      }, onSlow: () => slow = true);
      expect(r, isA<Saved<int>>());
      expect(slow, isTrue);
    });
  });

  group('request id', () {
    test('every error path keeps x-request-id', () async {
      final a = ScriptAdapter([ans(400, {'code': 'VALIDATION_ERROR', 'message': 'bad'}, {'x-request-id': ['rid-9']})]);
      await expectLater(
        apiOver(a).request('POST', '/api/x', body: const {}),
        throwsA(isA<ApiException>().having((e) => e.requestId, 'requestId', 'rid-9')),
      );
      final o = RequestOptions(path: '/x');
      final dio = DioException(
        requestOptions: o,
        type: DioExceptionType.badResponse,
        response: Response(requestOptions: o, statusCode: 500, headers: Headers.fromMap({'x-request-id': ['rid-1']})),
      );
      expect(ApiException.fromDio(dio).requestId, 'rid-1');
      expect(ApiException.fromDio(DioException(requestOptions: o, type: DioExceptionType.connectionError)).requestId, isNull);
    });
  });

  group('re-auth', () {
    test('a 401 asks for sign-in again and sends the same call once more', () async {
      final a = ScriptAdapter([ans(401, {'code': 'UNAUTHORIZED', 'message': 'sign in'}), ans(200, {'ok': true})]);
      var asked = 0;
      final api = apiOver(a, onAuthFailure: (_) async {
        asked++;
        return true;
      });
      expect(await api.request('GET', '/api/overview'), {'ok': true});
      expect(asked, 1);
      expect(a.requests, hasLength(2));
    });

    test('SESSION_NOT_FRESH asks too; a refused sign-in throws the original error', () async {
      final a = ScriptAdapter([ans(403, {'code': 'SESSION_NOT_FRESH', 'message': 'again'})]);
      final api = apiOver(a, onAuthFailure: (e) async => !e.isSessionNotFresh);
      await expectLater(api.request('POST', '/api/x', body: const {}), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'SESSION_NOT_FRESH')));
      expect(a.requests, hasLength(1));
    });

    test('calls failing together share one sheet; closing it keeps quiet for a while', () async {
      final c = ProviderContainer(overrides: [sessionProvider.overrideWith(() => Session(true))]);
      addTearDown(c.dispose);
      final coordinator = c.read(reauthCoordinatorProvider);
      var shown = 0;
      final gate = Completer<ReauthOutcome>();
      coordinator.prompt = ({required bool notFresh}) {
        shown++;
        return gate.future;
      };
      const e = ApiException(code: 'UNAUTHORIZED', message: '', status: 401);
      final both = Future.wait([coordinator.handle(e), coordinator.handle(e)]);
      gate.complete(ReauthOutcome.dismissed);
      expect(await both, [false, false]);
      expect(shown, 1);
      expect(await coordinator.handle(e), isFalse);
      expect(shown, 1, reason: 'dismissed: no new sheet for 30 seconds');
    });
  });

  group('re-auth sheet', () {
    Future<(FakeNative, _SameUserAuth, ValueNotifier<ReauthOutcome?>)> open(WidgetTester tester, {double scale = 1}) async {
      usePhone(tester);
      final native = FakeNative();
      final auth = _SameUserAuth();
      final outcome = ValueNotifier<ReauthOutcome?>(null);
      await tester.pumpWidget(
        harness(
          brightness: Brightness.light,
          textScale: scale,
          native: native,
          extra: [authApiProvider.overrideWithValue(auth)],
          screen: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async => outcome.value = await showReauthSheet(context, notFresh: false),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return (native, auth, outcome);
    }

    testWidgets('says the changes are kept; signing in again as the same person stores the cookie in place', (tester) async {
      final (native, auth, outcome) = await open(tester);
      expect(find.text(reauthSignedOutText), findsOneWidget);
      expect(find.text('a@example.com'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('reauthPassword')), 'pw-123456789');
      await tester.pump();
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(auth.signIns, 1);
      expect(native.storedKey, 'better-auth.session_token=new');
      expect(outcome.value, ReauthOutcome.signedIn);
    });

    testWidgets('while signing in, Back and Cancel do not close the sheet; afterwards Cancel dismisses it', (tester) async {
      final (_, auth, outcome) = await open(tester);
      auth.gate = Completer<void>();
      await tester.enterText(find.byKey(const Key('reauthPassword')), 'pw-123456789');
      await tester.pump();
      await tester.tap(find.text('Sign in'));
      await tester.pump();
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Sign in again'), findsOneWidget, reason: 'Back is held while a sign-in is in flight');
      expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Cancel')).onPressed, isNull);
      auth.error = const ApiException(code: 'INVALID_EMAIL_OR_PASSWORD', message: '', status: 401);
      auth.gate!.complete();
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in again'), findsNothing);
      expect(outcome.value, ReauthOutcome.dismissed);
    });

    testWidgets('a wrong password says so and keeps the sheet', (tester) async {
      final (_, auth, outcome) = await open(tester);
      auth.error = const ApiException(code: 'INVALID_EMAIL_OR_PASSWORD', message: '', status: 401);
      await tester.enterText(find.byKey(const Key('reauthPassword')), 'nope-nope-nope');
      await tester.pump();
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(find.textContaining("don't match"), findsOneWidget);
      expect(outcome.value, isNull);
    });

    /// Polls (real time, then a pump) until [done] holds or 5 s pass; the test's expects then report what is missing.
    Future<void> waitUntil(WidgetTester tester, bool Function() done) async {
      final end = DateTime.now().add(const Duration(seconds: 5));
      while (!done() && DateTime.now().isBefore(end)) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    /// The sheet over a phone with one entry waiting and an unsent draft; [owner] false leaves the list unowned.
    Future<
      ({
        MemoryOfflineNative offline,
        SharedPreferences prefs,
        ProviderContainer c,
        ScriptAdapter adapter,
      })
    >
    openWithSaves(
      WidgetTester tester, {
      bool owner = true,
      PushService Function(Ref ref)? push,
    }) async {
      usePhone(tester);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final offline = MemoryOfflineNative();
      final adapter = ScriptAdapter([ans(201, {})]);
      await tester.pumpWidget(
        harness(
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            offlineNativeProvider.overrideWithValue(offline),
            prefsProvider.overrideWithValue(prefs),
            sessionProvider.overrideWith(() => Session(true)),
            reviewApiProvider.overrideWithValue(apiOver(adapter)),
            authApiProvider.overrideWithValue(_SameUserAuth()),
            privateFilesWiperProvider.overrideWith(
              (ref) =>
                  () async => const WipeResult(),
            ),
            if (push != null) pushServiceProvider.overrideWith(push),
          ],
          screen: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showReauthSheet(context, notFresh: false),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final c = ProviderScope.containerOf(tester.element(find.text('open')));
      await tester.runAsync(() async {
        await c
            .read(pendingWritesProvider.notifier)
            .add(
              kind: 'transaction',
              label: 'Lunch',
              writes: [
                const RecordedWrite(
                  method: 'POST',
                  path: '/api/transactions',
                  body: {'id': 't1', 'amount': 100},
                ),
              ],
              draft: {'amount': '1'},
            );
        await c.read(draftStoreProvider).saveNow(newTransactionDraft, {
          'amount': '9',
        });
        if (!owner) {
          // A remembered person with no id: the sheet has an email to sign in with but no owner is known.
          c
              .read(signedInUserProvider.notifier)
              .set(
                const SignedInUser(
                  id: '',
                  name: '',
                  email: 'a@example.com',
                  role: 'user',
                ),
              );
          await prefs.remove(listOwnerKey);
        }
      });
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return (offline: offline, prefs: prefs, c: c, adapter: adapter);
    }

    testWidgets(
      'Sign out instead keeps the waiting entries and drafts, encrypted, for the same person',
      (tester) async {
        final r = await openWithSaves(tester);
        await tester.tap(find.byKey(const Key('reauthSignOut')));
        await waitUntil(tester, () => !r.c.read(sessionProvider));
        await tester.pumpAndSettle();
        expect(r.c.read(sessionProvider), isFalse);
        expect(
          r.offline.pending,
          isNotNull,
          reason: 'still in the encrypted file',
        );
        expect(r.prefs.getString('pref.savesOwner.v1'), 'u1');
        expect(
          r.prefs.getString(listOwnerKey),
          'u1',
          reason: 'the list owner is kept',
        );
        expect(r.c.read(draftStoreProvider).has(newTransactionDraft), isTrue);
        expect(r.c.read(sessionNoticeProvider), sessionEndedWithSavesNotice);
      },
    );

    testWidgets(
      'Sign out instead tears push down locally, before the session goes, and keeps the entries',
      (tester) async {
        late _RecordingPush push;
        final r = await openWithSaves(
          tester,
          push: (ref) => push = _RecordingPush(ref),
        );
        await tester.tap(find.byKey(const Key('reauthSignOut')));
        await waitUntil(tester, () => !r.c.read(sessionProvider));
        await tester.pumpAndSettle();
        expect(push.calls, [(tellServer: false, sessionWasOn: true)]);
        expect(r.offline.pending, isNotNull);
      },
    );

    /// Signs in with no owner known, so the "send waiting entries" question comes up.
    Future<void> askToSend(WidgetTester tester) async {
      await tester.enterText(
        find.byKey(const Key('reauthPassword')),
        'pw-123456789',
      );
      await tester.pump();
      await tester.tap(find.text('Sign in'));
      // The busy button spins until the question is answered, so no pumpAndSettle here.
      await waitUntil(
        tester,
        () => find.byKey(const Key('confirmSendSaves')).evaluate().isNotEmpty,
      );
    }

    testWidgets(
      'the send-or-delete question says the entries will be deleted and a tap outside does not answer it',
      (tester) async {
        final r = await openWithSaves(tester, owner: false);
        await askToSend(tester);
        expect(find.byKey(const Key('confirmSendSaves')), findsOneWidget);
        expect(
          find.text('Send 1 waiting entry to this account?'),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            "delete them. Deleted entries can't be brought back.",
          ),
          findsOneWidget,
        );
        expect(find.text('Delete them'), findsOneWidget);
        await tester.tapAt(const Offset(5, 5));
        await tester.pump(const Duration(milliseconds: 500));
        expect(
          find.byKey(const Key('confirmSendSaves')),
          findsOneWidget,
          reason: 'the barrier does not dismiss it',
        );
        expect(r.offline.pending, isNotNull);
      },
    );

    testWidgets(
      'the system back does not answer the send-or-delete question either',
      (tester) async {
        final r = await openWithSaves(tester, owner: false);
        await askToSend(tester);
        expect(find.byKey(const Key('confirmSendSaves')), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 500));
        expect(
          find.byKey(const Key('confirmSendSaves')),
          findsOneWidget,
          reason: 'back is ignored',
        );
        expect(r.offline.pending, isNotNull);
        expect(r.c.read(pendingWritesProvider), isNotEmpty);
      },
    );

    testWidgets('Delete them wipes the waiting entries', (tester) async {
      final r = await openWithSaves(tester, owner: false);
      await askToSend(tester);
      await tester.tap(find.byKey(const Key('confirmSendNo')));
      await waitUntil(tester, () => r.offline.pending == null);
      await tester.pumpAndSettle();
      expect(r.offline.pending, isNull);
      expect(r.c.read(pendingWritesProvider), isEmpty);
      expect(r.adapter.requests.where((q) => q.o.method == 'POST'), isEmpty);
    });

    testWidgets('Send keeps the waiting entries and sends them', (
      tester,
    ) async {
      final r = await openWithSaves(tester, owner: false);
      await askToSend(tester);
      await tester.tap(find.byKey(const Key('confirmSendYes')));
      await waitUntil(
        tester,
        () => r.adapter.requests.any((q) => q.o.method == 'POST'),
      );
      await tester.pumpAndSettle();
      expect(
        r.adapter.requests.where((q) => q.o.method == 'POST'),
        hasLength(1),
      );
    });

    testWidgets('fits at 200% text', (tester) async {
      await open(tester, scale: 2);
      expect(tester.takeException(), isNull);
      expect(find.text('Sign out instead'), findsOneWidget);
    });
  });

  group('session cache cookie', () {
    test('parses, replaces and clears session_data', () {
      Headers h(List<String> v) => Headers.fromMap({'set-cookie': v});
      expect(AuthApi.sessionDataCookie(h(['__Secure-better-auth.session_data=abc; Path=/; HttpOnly'])), '__Secure-better-auth.session_data=abc');
      expect(AuthApi.sessionDataCookie(h(['better-auth.session_data=; Max-Age=0'])), '');
      expect(AuthApi.sessionDataCookie(h(['other=1'])), isNull);
      const token = 'better-auth.session_token=t.s';
      expect(AuthApi.withSessionData(token, 'better-auth.session_data=d1'), '$token; better-auth.session_data=d1');
      expect(AuthApi.withSessionData('$token; better-auth.session_data=d1', 'better-auth.session_data=d2'), '$token; better-auth.session_data=d2');
      expect(AuthApi.withSessionData('$token; better-auth.session_data=d1', ''), token);
    });

    test('a Set-Cookie session_data is stored natively and sent on the next call; a network error marks offline', () async {
      final offline = MemoryOfflineNative();
      final adapter = ScriptAdapter([
        ans(200, {}, {'set-cookie': ['better-auth.session_data=cache1; Path=/; HttpOnly']}),
        ans(200, {}),
        DioExceptionType.connectionError,
        ans(200, {}),
      ]);
      final c = ProviderContainer(overrides: [
        captureNativeProvider.overrideWithValue(FakeNative()),
        offlineNativeProvider.overrideWithValue(offline),
        reviewDioProvider.overrideWithValue(() => Dio()..httpClientAdapter = adapter),
      ]);
      addTearDown(c.dispose);
      final api = c.read(reviewApiProvider);
      await api.request('GET', '/api/overview');
      await Future<void>.delayed(Duration.zero);
      expect(offline.sessionData, 'better-auth.session_data=cache1');
      await api.request('GET', '/api/overview');
      expect(adapter.requests[1].o.headers['Cookie'], contains('better-auth.session_data=cache1'));
      await expectLater(api.request('GET', '/api/overview'), throwsA(isA<ApiException>()));
      expect(c.read(connectivityProvider), isTrue);
      await api.request('GET', '/api/overview');
      expect(c.read(connectivityProvider), isFalse);
    });
  });

  group('pending writes', () {
    ProviderContainer container(MemoryOfflineNative offline, ScriptAdapter adapter) {
      final c = ProviderContainer(overrides: [
        offlineNativeProvider.overrideWithValue(offline),
        sessionProvider.overrideWith(() => Session(true)),
        reviewApiProvider.overrideWithValue(apiOver(adapter)),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    RecordedWrite create(String path, Map<String, Object?> body) => RecordedWrite(method: 'POST', path: path, body: body);

    test('kept encrypted natively, survive a restart, and a write needing a new account waits for it', () async {
      final offline = MemoryOfflineNative();
      final adapter = ScriptAdapter([DioExceptionType.connectionError]);
      final c = container(offline, adapter);
      final pending = c.read(pendingWritesProvider.notifier);
      await pending.add(kind: 'account', label: 'New account Cash', writes: [create('/api/accounts', {'id': 'acc-1', 'name': 'Cash'})]);
      final t = await pending.add(
        kind: 'transaction',
        label: 'Expense',
        writes: [create('/api/transactions', {'id': 'txn-1', 'accountId': 'acc-1'})],
        draft: {'amount': '250'},
      );
      expect(t.dependsOn, ['acc-1']);
      expect(offline.pending, isNotNull);
      expect(offline.schedules, greaterThan(0), reason: 'the WorkManager job is asked for');

      // A new app run reads the same list back.
      final c2 = container(offline, adapter);
      await c2.read(pendingWritesProvider.notifier).load();
      final items = c2.read(pendingWritesProvider);
      expect([for (final i in items) i.label], ['New account Cash', 'Expense']);
      expect(items.last.draft, {'amount': '250'});
    });

    test('an edit of a row still waiting to be created waits for that create', () async {
      final offline = MemoryOfflineNative();
      final c = container(offline, ScriptAdapter([DioExceptionType.connectionError]));
      final pending = c.read(pendingWritesProvider.notifier);
      await pending.add(kind: 'transaction', label: 'add', writes: [create('/api/transactions', {'id': 'txn-1'})]);
      final edit = await pending.add(
        kind: 'transaction',
        label: 'edit',
        writes: [const RecordedWrite(method: 'PATCH', path: '/api/transactions/txn-1', body: {'amount': 1})],
      );
      expect(edit.dependsOn, ['txn-1']);
    });

    test('sends dependencies first, in order, then empties the list', () async {
      final offline = MemoryOfflineNative();
      final adapter = ScriptAdapter([ans(201, {})]);
      final c = container(offline, adapter);
      final pending = c.read(pendingWritesProvider.notifier);
      await pending.add(kind: 'account', label: 'a', writes: [create('/api/accounts', {'id': 'acc-1'})]);
      await pending.add(kind: 'transaction', label: 't', writes: [create('/api/transactions', {'id': 'txn-1', 'accountId': 'acc-1'})]);
      await pending.flush();
      expect([for (final r in adapter.requests) r.o.path], ['https://api.test/api/accounts', 'https://api.test/api/transactions']);
      expect(c.read(pendingWritesProvider), isEmpty);
      expect(offline.pending, isNull);
      expect(offline.cancels, greaterThan(0));
    });

    test('a save queued while a flush is sending is sent right after it, not at the next trigger', () async {
      final offline = MemoryOfflineNative();
      late ProviderContainer c;
      final adapter = _HookAdapter([ans(201, {})], () async {
        await c.read(pendingWritesProvider.notifier).add(
          kind: 'transaction',
          label: 'second',
          writes: [create('/api/transactions', {'id': 'txn-2'})],
        );
      });
      c = container(offline, adapter);
      final pending = c.read(pendingWritesProvider.notifier);
      await pending.add(kind: 'transaction', label: 'first', writes: [create('/api/transactions', {'id': 'txn-1'})]);
      await pending.flush();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(
        [for (final r in adapter.requests) r.body is Map ? (r.body! as Map)['id'] : null],
        ['txn-1', 'txn-2'],
      );
      expect(c.read(pendingWritesProvider), isEmpty);
    });

    test('a refused account fails ("tap to fix") and the transaction on it fails with it, unsent', () async {
      final offline = MemoryOfflineNative();
      final adapter = ScriptAdapter([ans(400, {'code': 'VALIDATION_ERROR', 'message': 'bad'})]);
      final c = container(offline, adapter);
      final pending = c.read(pendingWritesProvider.notifier);
      await pending.add(kind: 'account', label: 'a', writes: [create('/api/accounts', {'id': 'acc-1'})]);
      await pending.add(kind: 'transaction', label: 't', writes: [create('/api/transactions', {'id': 'txn-1', 'accountId': 'acc-1'})]);
      await pending.flush();
      final items = c.read(pendingWritesProvider);
      expect(adapter.requests, hasLength(1));
      expect(items.first.failed, isTrue);
      expect(items.first.error, "Couldn't save, tap to fix.");
      expect(items.last.failed, isTrue, reason: 'it needs the account, so it fails with it');
      expect(items.last.error, contains('needs "a"'));
    });

    test('a network error stops the run and keeps the list; a repeated delete answered 404 is done', () async {
      final offline = MemoryOfflineNative();
      final down = ScriptAdapter([DioExceptionType.connectionError]);
      final c = container(offline, down);
      final pending = c.read(pendingWritesProvider.notifier);
      await pending.add(kind: 'transaction', label: 'del', writes: [const RecordedWrite(method: 'DELETE', path: '/api/transactions/x')]);
      await pending.flush();
      expect(c.read(pendingWritesProvider), hasLength(1));
      final gone = ScriptAdapter([ans(404, {'code': 'NOT_FOUND', 'message': 'gone'})]);
      final c2 = container(offline, gone);
      await c2.read(pendingWritesProvider.notifier).flush();
      expect(c2.read(pendingWritesProvider), isEmpty);
    });

    test('a failed start-up read never overwrites the stored list; the new save joins it once a read works', () async {
      final offline = _FlakyOfflineNative();
      // A list from an earlier run, with a row the new save names.
      final first = container(offline, ScriptAdapter([DioExceptionType.connectionError]));
      await first.read(pendingWritesProvider.notifier).add(kind: 'account', label: 'Old account', writes: [create('/api/accounts', {'id': 'acc-1'})]);
      final stored = offline.pending;
      expect(stored, isNotNull);

      // New run: every read fails (a channel or Keystore hiccup).
      offline.failLoads = 1 << 30;
      final c = container(offline, ScriptAdapter([DioExceptionType.connectionError]));
      final pending = c.read(pendingWritesProvider.notifier);
      final t = await pending.add(kind: 'transaction', label: 'New', writes: [create('/api/transactions', {'id': 'txn-1', 'accountId': 'acc-1'})]);
      expect(offline.pending, stored, reason: 'the file is not replaced with only the new save');
      expect(offline.saves, 1, reason: 'nothing written while unread');
      expect(pending.keptOnPhone, isFalse);
      expect([for (final i in c.read(pendingWritesProvider)) i.label], ['New']);

      // The read works again: stored first, the new save behind it, its dependency found, all written.
      offline.failLoads = 0;
      await pending.load();
      final items = c.read(pendingWritesProvider);
      expect([for (final i in items) i.label], ['Old account', 'New']);
      expect(items.last.id, t.id);
      expect(items.last.dependsOn, ['acc-1']);
      expect(pending.keptOnPhone, isTrue);
      final c2 = container(offline, ScriptAdapter([DioExceptionType.connectionError]));
      await c2.read(pendingWritesProvider.notifier).load();
      expect([for (final i in c2.read(pendingWritesProvider)) i.label], ['Old account', 'New']);
    });

    test('add tries the read again first, so one transient failure loses nothing', () async {
      final offline = _FlakyOfflineNative();
      final first = container(offline, ScriptAdapter([DioExceptionType.connectionError]));
      await first.read(pendingWritesProvider.notifier).add(kind: 'account', label: 'Old', writes: [create('/api/accounts', {'id': 'acc-1'})]);
      offline.failLoads = 1; // only the start-up read fails
      final c = container(offline, ScriptAdapter([DioExceptionType.connectionError]));
      final pending = c.read(pendingWritesProvider.notifier);
      await pending.load();
      expect(c.read(pendingWritesProvider), isEmpty);
      await pending.add(kind: 'transaction', label: 'New', writes: [create('/api/transactions', {'id': 'txn-1'})]);
      expect(pending.keptOnPhone, isTrue);
      final c2 = container(offline, ScriptAdapter([DioExceptionType.connectionError]));
      await c2.read(pendingWritesProvider.notifier).load();
      expect([for (final i in c2.read(pendingWritesProvider)) i.label], ['Old', 'New']);
    });

    test('sign-out wipes the list', () async {
      final offline = MemoryOfflineNative();
      final c = container(offline, ScriptAdapter([DioExceptionType.connectionError]));
      final pending = c.read(pendingWritesProvider.notifier);
      await pending.add(kind: 'x', label: 'x', writes: [create('/api/x', {'id': 'i'})]);
      await pending.wipe();
      expect(c.read(pendingWritesProvider), isEmpty);
      expect(offline.pending, isNull);
    });
  });

  group('a dead session keeps the waiting saves', () {
    const me = SignedInUser(id: 'u1', name: 'A', email: 'a@x.com', role: 'user');
    final signIn = (user: me, cookie: 'better-auth.session_token=abc');

    Future<({ProviderContainer c, MemoryOfflineNative offline, SharedPreferences prefs, ScriptAdapter adapter})> rig({
      SignedInUser? user = me,
      List<Object>? answers,
      AuthApi? auth,
      DateTime Function()? clock,
    }) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final offline = MemoryOfflineNative();
      final adapter = ScriptAdapter(answers ?? [ans(201, {})]);
      final c = ProviderContainer(overrides: [
        offlineNativeProvider.overrideWithValue(offline),
        captureNativeProvider.overrideWithValue(FakeNative()),
        prefsProvider.overrideWithValue(prefs),
        sessionProvider.overrideWith(() => Session(true)),
        reviewApiProvider.overrideWithValue(apiOver(adapter)),
        authApiProvider.overrideWithValue(auth ?? _DeadSession()),
        if (clock != null) clockProvider.overrideWithValue(clock),
        privateFilesWiperProvider.overrideWith((ref) => () async => const WipeResult()),
      ]);
      addTearDown(c.dispose);
      if (user != null) c.read(signedInUserProvider.notifier).set(user);
      final pending = c.read(pendingWritesProvider.notifier);
      await pending.add(
        kind: 'transaction',
        label: 'Lunch',
        writes: [const RecordedWrite(method: 'POST', path: '/api/transactions', body: {'id': 't1', 'amount': 100})],
        draft: {'amount': '1'},
      );
      await c.read(draftStoreProvider).saveNow(newTransactionDraft, {'amount': '9'});
      return (c: c, offline: offline, prefs: prefs, adapter: adapter);
    }

    test('start-up with a dead session signs out but keeps saves and drafts, and asks to sign in', () async {
      final r = await rig();
      await validateStoredSession(r.c);
      expect(r.c.read(sessionProvider), isFalse);
      expect(r.c.read(sessionNoticeProvider), sessionEndedWithSavesNotice);
      expect(r.c.read(pendingWritesProvider), hasLength(1));
      expect(r.offline.pending, isNotNull, reason: 'still in the encrypted file');
      expect(r.c.read(draftStoreProvider).has(newTransactionDraft), isTrue);
      expect(r.adapter.requests, isEmpty, reason: 'nothing is sent with no session');
    });

    test('kept saves and drafts are wiped 72 hours after the session ended, not before', () async {
      var now = DateTime.utc(2026, 1, 1);
      final r = await rig(clock: () => now);
      await validateStoredSession(r.c);
      expect(r.prefs.getInt('pref.savesEndedAt.v1'), now.millisecondsSinceEpoch);
      now = now.add(keptSavesTtl - const Duration(minutes: 1));
      await expireKeptSaves(r.c);
      expect(r.offline.pending, isNotNull);
      expect(r.c.read(draftStoreProvider).has(newTransactionDraft), isTrue);
      now = now.add(const Duration(minutes: 1));
      await expireKeptSaves(r.c);
      expect(r.offline.pending, isNull);
      expect(r.c.read(pendingWritesProvider), isEmpty);
      expect(r.c.read(draftStoreProvider).has(newTransactionDraft), isFalse);
      expect(r.prefs.getString('pref.savesOwner.v1'), isNull);
      expect(r.prefs.getInt('pref.savesEndedAt.v1'), isNull);
    });

    test('the notice carries no amount or payee, and forgetting wipes at once', () async {
      final r = await rig();
      await validateStoredSession(r.c);
      expect(sessionEndedWithSavesNotice, isNot(contains('Lunch')));
      expect(sessionEndedWithSavesNotice, isNot(matches(RegExp(r'\d'))));
      await forgetKeptSaves(r.c);
      expect(r.offline.pending, isNull);
      expect(r.c.read(draftStoreProvider).has(newTransactionDraft), isFalse);
      expect(r.c.read(sessionNoticeProvider), isNull);
      expect(r.prefs.getString('pref.savesOwner.v1'), isNull);
    });

    test('the same person signing in again sends them', () async {
      final r = await rig();
      await validateStoredSession(r.c);
      await completeSignIn(r.c, signIn);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(r.adapter.requests.where((q) => q.o.method == 'POST').map((q) => q.o.path), ['https://api.test/api/transactions']);
      expect(r.c.read(pendingWritesProvider), isEmpty);
      expect(r.prefs.getString('pref.savesOwner.v1'), isNull);
    });

    test('another person signing in wipes them', () async {
      final r = await rig();
      await validateStoredSession(r.c);
      await completeSignIn(r.c, (user: const SignedInUser(id: 'u2', name: 'B', email: 'b@x.com', role: 'user'), cookie: 'c'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(r.adapter.requests.where((q) => q.o.method == 'POST'), isEmpty);
      expect(r.c.read(pendingWritesProvider), isEmpty);
      expect(r.offline.pending, isNull);
      expect(r.c.read(draftStoreProvider).has(newTransactionDraft), isFalse);
    });

    test('an unknown owner cannot be told apart, so the saves go', () async {
      final r = await rig(user: null);
      await validateStoredSession(r.c);
      expect(r.c.read(pendingWritesProvider), isEmpty);
      expect(r.offline.pending, isNull);
    });

    test('the person signing out keeps nothing', () async {
      final r = await rig();
      await endSession(r.c);
      expect(r.c.read(pendingWritesProvider), isEmpty);
      expect(r.offline.pending, isNull);
      expect(r.prefs.getString('pref.savesOwner.v1'), isNull);
    });

    test('resume asks for the background job again (it stops on a 401) and sends', () async {
      final r = await rig(answers: [ans(401, {'code': 'UNAUTHORIZED', 'message': 'no'}), ans(201, {})]);
      final pending = r.c.read(pendingWritesProvider.notifier);
      await pending.flush();
      expect(r.c.read(pendingWritesProvider), hasLength(1), reason: 'a 401 keeps the save');
      final before = r.offline.schedules;
      await pending.resume();
      expect(r.offline.schedules, greaterThan(before));
      expect(r.c.read(pendingWritesProvider), isEmpty);
    });

    test('a good start-up session check resumes sending', () async {
      final r = await rig(auth: _LiveSession(me));
      await validateStoredSession(r.c);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(r.adapter.requests, hasLength(1));
      expect(r.c.read(pendingWritesProvider), isEmpty);
    });
  });

  group('owner of waiting saves', () {
    const me = SignedInUser(id: 'u1', name: 'A', email: 'a@x.com', role: 'user');
    const other = SignedInUser(id: 'u2', name: 'B', email: 'b@x.com', role: 'user');

    ProviderContainer make(_FlakyOfflineNative offline, SharedPreferences prefs, ScriptAdapter adapter) {
      final c = ProviderContainer(overrides: [
        offlineNativeProvider.overrideWithValue(offline),
        captureNativeProvider.overrideWithValue(FakeNative()),
        prefsProvider.overrideWithValue(prefs),
        sessionProvider.overrideWith(() => Session(true)),
        reviewApiProvider.overrideWithValue(apiOver(adapter)),
        authApiProvider.overrideWithValue(_DeadSession()),
        privateFilesWiperProvider.overrideWith((ref) => () async => const WipeResult()),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    Future<({ProviderContainer c, _FlakyOfflineNative offline, SharedPreferences prefs, ScriptAdapter adapter})> rig({
      SignedInUser? user = me,
    }) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final offline = _FlakyOfflineNative();
      final adapter = ScriptAdapter([ans(201, {})]);
      final c = make(offline, prefs, adapter);
      if (user != null) c.read(signedInUserProvider.notifier).set(user);
      await c.read(pendingWritesProvider.notifier).add(
        kind: 'transaction',
        label: 'Lunch',
        writes: [const RecordedWrite(method: 'POST', path: '/api/transactions', body: {'id': 't1', 'amount': 100})],
      );
      return (c: c, offline: offline, prefs: prefs, adapter: adapter);
    }

    test('the signed-in user is stored before the session turns true (before any save can exist)', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(overrides: [
        offlineNativeProvider.overrideWithValue(MemoryOfflineNative()),
        captureNativeProvider.overrideWithValue(FakeNative()),
        prefsProvider.overrideWithValue(prefs),
        sessionProvider.overrideWith(() => Session(false)),
        privateFilesWiperProvider.overrideWith((ref) => () async => const WipeResult()),
      ]);
      addTearDown(c.dispose);
      String? seen;
      c.listen<bool>(sessionProvider, (was, now) {
        if (now) seen = prefs.getString('pref.user.v1');
      });
      await completeSignIn(c, (user: me, cookie: 'better-auth.session_token=abc'));
      expect(seen, isNotNull, reason: 'pref.user.v1 is written before the session is true');
      expect(jsonDecode(seen!)['id'], 'u1');
    });

    test('the first save stamps its owner, a wipe removes the stamp', () async {
      final r = await rig();
      expect(r.prefs.getString(listOwnerKey), 'u1');
      await r.c.read(pendingWritesProvider.notifier).wipe();
      expect(r.prefs.getString(listOwnerKey), isNull);
    });

    test('an unread list is kept when the session ends, and sent after the same person signs in', () async {
      final r = await rig();
      r.offline.failLoads = 1 << 30;
      final c = make(r.offline, r.prefs, r.adapter); // a new run: the stored list is not read yet
      await endSession(c, keepSaves: true, tellServer: false);
      expect(r.offline.pending, isNotNull, reason: 'the unread file is never wiped');
      expect(r.prefs.getString('pref.savesOwner.v1'), 'u1');
      r.offline.failLoads = 0;
      await completeSignIn(c, (user: me, cookie: 'c'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(r.adapter.requests.where((q) => q.o.method == 'POST'), hasLength(1));
    });

    test('an unread list with no known owner is not wiped by the end of the session', () async {
      final r = await rig(user: null);
      r.offline.failLoads = 1 << 30;
      final c = make(r.offline, r.prefs, r.adapter);
      await endSession(c, keepSaves: true, tellServer: false);
      expect(r.offline.pending, isNotNull);
    });

    test('re-auth with no remembered user and the saves stamped for someone else signs out and wipes', () async {
      final r = await rig();
      r.c.read(signedInUserProvider.notifier).set(null);
      final same = await reauthenticate(r.c, (user: other, cookie: 'c'));
      expect(same, isFalse);
      expect(r.offline.pending, isNull);
    });

    test('re-auth with no remembered user and the stamped owner signing in keeps the saves', () async {
      final r = await rig();
      r.c.read(signedInUserProvider.notifier).set(null);
      final same = await reauthenticate(r.c, (user: me, cookie: 'c'));
      expect(same, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(r.adapter.requests.where((q) => q.o.method == 'POST'), hasLength(1), reason: 'the stamped owner is the same person');
    });

    test('re-auth with no owner at all asks, and declining wipes', () async {
      final r = await rig();
      r.c.read(signedInUserProvider.notifier).set(null);
      await r.prefs.remove(listOwnerKey);
      int? asked = -1;
      final same = await reauthenticate(r.c, (user: me, cookie: 'c'), confirmSend: (n) async {
        asked = n;
        return false;
      });
      expect(asked, 1);
      expect(same, isFalse);
      expect(r.offline.pending, isNull);
      expect(r.adapter.requests, isEmpty);
    });

    test('re-auth with no owner at all and a yes keeps and sends the saves', () async {
      final r = await rig();
      r.c.read(signedInUserProvider.notifier).set(null);
      await r.prefs.remove(listOwnerKey);
      final same = await reauthenticate(r.c, (user: me, cookie: 'c'), confirmSend: (n) async => true);
      expect(same, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(r.adapter.requests.where((q) => q.o.method == 'POST'), hasLength(1));
    });

    test('re-auth with no owner and no callback never assumes the same person', () async {
      final r = await rig();
      r.c.read(signedInUserProvider.notifier).set(null);
      await r.prefs.remove(listOwnerKey);
      expect(await reauthenticate(r.c, (user: me, cookie: 'c')), isFalse);
      expect(r.adapter.requests, isEmpty);
    });

    test('re-auth with nothing waiting and no owner needs no question', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(overrides: [
        offlineNativeProvider.overrideWithValue(MemoryOfflineNative()),
        captureNativeProvider.overrideWithValue(FakeNative()),
        prefsProvider.overrideWithValue(prefs),
        sessionProvider.overrideWith(() => Session(true)),
        authApiProvider.overrideWithValue(_DeadSession()),
      ]);
      addTearDown(c.dispose);
      expect(await reauthenticate(c, (user: me, cookie: 'c')), isTrue);
    });
  });

  group('drafts races', () {
    test('a saveNow in flight across a wipe does not write the old account draft', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final native = _SlowEncryptNative();
      final c = ProviderContainer(overrides: [
        prefsProvider.overrideWithValue(prefs),
        captureNativeProvider.overrideWithValue(native),
      ]);
      addTearDown(c.dispose);
      final store = c.read(draftStoreProvider);
      final inFlight = store.saveNow('x', {'a': 1});
      await store.wipe();
      native.gate.complete();
      await inFlight;
      expect(store.has('x'), isFalse);
      expect(prefs.getKeys().where((k) => k.startsWith('draft.')), isEmpty);
      await store.saveNow('x', {'a': 2});
      expect(store.has('x'), isTrue, reason: 'a save after the wipe is a new account\'s');
    });

    test('a transient decrypt failure keeps the draft; a damaged blob drops it', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final native = FakeNative();
      final c = ProviderContainer(overrides: [
        prefsProvider.overrideWithValue(prefs),
        captureNativeProvider.overrideWithValue(native),
      ]);
      addTearDown(c.dispose);
      final store = c.read(draftStoreProvider);
      await store.saveNow('x', {'a': 1});
      native.cacheCryptoBroken = true; // a busy Keystore: a plain failure, not a key-gone one
      expect(await store.read('x'), isNull);
      expect(store.has('x'), isTrue, reason: 'kept for the next try');
      native.cacheCryptoBroken = false;
      expect(await store.read('x'), {'a': 1});
      await prefs.setString('draft.v1.y', 'garbage');
      expect(await store.read('y'), isNull);
      expect(store.has('y'), isFalse, reason: 'key-gone or damaged: removed for good');
    });
  });

  group('drafts', () {
    test('kept encrypted, read back after a restart, wiped on sign-out', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      ProviderContainer make() {
        final c = ProviderContainer(overrides: [
          prefsProvider.overrideWithValue(prefs),
          captureNativeProvider.overrideWithValue(FakeNative()),
        ]);
        addTearDown(c.dispose);
        return c;
      }

      final store = make().read(draftStoreProvider);
      await store.saveNow(newTransactionDraft, {'amount': '250', 'payee': 'Swiggy'});
      final raw = prefs.getString('draft.v1.$newTransactionDraft')!;
      expect(raw, isNot(contains('Swiggy')), reason: 'never plain text');
      final again = make().read(draftStoreProvider);
      expect(again.has(newTransactionDraft), isTrue);
      expect(await again.read(newTransactionDraft), {'amount': '250', 'payee': 'Swiggy'});
      await again.wipe();
      expect(again.has(newTransactionDraft), isFalse);
    });

    test('no Keystore: nothing is kept', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(overrides: [
        prefsProvider.overrideWithValue(prefs),
        captureNativeProvider.overrideWithValue(FakeNative()..cacheCryptoBroken = true),
      ]);
      addTearDown(c.dispose);
      await c.read(draftStoreProvider).saveNow('x', {'a': 1});
      expect(prefs.getKeys().where((k) => k.startsWith('draft.')), isEmpty);
    });
  });

  group('traffic', () {
    test('resume refreshes only after a real trip to the background, at most once per gap', () {
      var now = DateTime(2026, 12, 10, 9);
      final gate = ResumeGate(minGap: const Duration(seconds: 90), clock: () => now);
      expect(gate.resumed(), isFalse, reason: 'inactive to resumed (the shade) is not a return');
      gate.left();
      expect(gate.resumed(), isTrue);
      now = now.add(const Duration(seconds: 30));
      gate.left();
      expect(gate.resumed(), isFalse, reason: 'within 90 s');
      now = now.add(const Duration(seconds: 61));
      gate.left();
      expect(gate.resumed(), isTrue);
    });

    test('GET /api/config is asked once for the look and the screenshot policy, then kept for the TTL', () async {
      var calls = 0;
      var now = DateTime(2026);
      final gate = Completer<Map<String, Object?>?>();
      final cache = AppConfigCache(() {
        calls++;
        return calls == 1 ? gate.future : Future.value({'auth_look': 'dark'});
      }, clock: () => now);
      final both = Future.wait([cache.get(), cache.get()]);
      gate.complete({'auth_look': 'sheet', 'screenshots_allowed': false});
      expect((await both).first?['auth_look'], 'sheet');
      expect(calls, 1);
      await cache.get();
      expect(calls, 1);
      now = now.add(const Duration(minutes: 6));
      expect((await cache.get())?['auth_look'], 'dark');
      expect(calls, 2);
    });

    test('one accounts fetch feeds every reader, cleared after a write', () async {
      final fake = _CountingAccounts();
      final loader = AccountsLoader(fake, MemoryHomeCache());
      final r = await Future.wait([loader.load(), loader.load()]);
      expect(r.first.single.id, 'a1');
      await loader.load();
      expect(fake.lists, 1);
      loader.clear();
      await loader.load();
      expect(fake.lists, 2);
    });

    test('offline, the accounts saved with Home are answered', () async {
      final fake = _CountingAccounts()..fail = true;
      final cache = MemoryHomeCache();
      await cache.write(HomeData.fromJson({
        'overview': overviewJson(),
        'accounts': [
          {'id': 'saved', 'name': 'Saved', 'type': 'bank'},
        ],
        'categories': const [],
      }));
      expect((await AccountsLoader(fake, cache).load()).single.id, 'saved');
    });
  });
}

class _NoAuth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => null;
}

class _CountingAccounts extends AccountsApi {
  _CountingAccounts() : super(ReviewApi(auth: _NoAuth()));
  int lists = 0;
  bool fail = false;

  @override
  Future<List<Account>> list() async {
    lists++;
    if (fail) throw const ApiException(code: 'NETWORK', message: '');
    await Future<void>.delayed(Duration.zero);
    return const [Account(id: 'a1', name: 'Bank', type: 'bank')];
  }
}

class _SameUserAuth extends AuthApi {
  _SameUserAuth() : super(baseUrl: 'https://api.test');
  int signIns = 0;
  ApiException? error;

  /// When set, a sign-in waits for it (a request in flight).
  Completer<void>? gate;

  @override
  Future<SignIn> signIn({required String email, required String password}) async {
    signIns++;
    if (gate != null) await gate!.future;
    if (error != null) throw error!;
    return (
      user: const SignedInUser(id: 'u1', name: 'Amegh', email: 'a@example.com', role: 'user'),
      cookie: 'better-auth.session_token=new',
    );
  }
}

/// Memory storage whose next [failLoads] reads throw, as the channel does when the Keystore or the file is busy.
class _FlakyOfflineNative extends MemoryOfflineNative {
  int failLoads = 0;
  int saves = 0;

  @override
  Future<String?> loadPending() async {
    if (failLoads > 0) {
      failLoads--;
      throw PlatformException(code: 'offline_failed', message: 'Offline storage failed');
    }
    return super.loadPending();
  }

  @override
  Future<void> savePending(String json) async {
    saves++;
    return super.savePending(json);
  }
}

/// Encryption that waits for [gate], so a save can be held in flight.
class _SlowEncryptNative extends FakeNative {
  final gate = Completer<void>();

  @override
  Future<String> encryptCache(String plain) async {
    await gate.future;
    return super.encryptCache(plain);
  }
}

/// Records the sign-out teardown instead of touching native push.
class _RecordingPush extends PushService {
  _RecordingPush(this.ref) : super(ref);

  final Ref ref;

  final calls = <({bool tellServer, bool sessionWasOn})>[];

  @override
  Future<void> teardownForSignOut({required bool tellServer}) async {
    calls.add((
      tellServer: tellServer,
      sessionWasOn: ref.read(sessionProvider),
    ));
  }
}
