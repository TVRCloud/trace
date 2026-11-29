import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/goals_api.dart';
import 'package:trace_money/core/api/idempotency.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fixtures.dart';

class _Recorded {
  _Recorded(this.options, this.body);
  final RequestOptions options;
  final Object? body;
}

/// Answers every request from a handler and records it.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);
  final ({int status, Object? body, Map<String, List<String>>? headers}) Function(RequestOptions o) handler;
  final requests = <_Recorded>[];
  Object? throwError;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    Object? body;
    if (requestStream != null) {
      final bytes = await requestStream.expand((b) => b).toList();
      body = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
    }
    requests.add(_Recorded(options, body));
    if (throwError != null) throw throwError!;
    final r = handler(options);
    return ResponseBody.fromString(
      r.body is String ? r.body! as String : jsonEncode(r.body),
      r.status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
        ...?r.headers,
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

({int status, Object? body, Map<String, List<String>>? headers}) ok(Object data, {int status = 200}) =>
    (status: status, body: {'success': true, 'data': data, 'requestId': 'req-1'}, headers: null);

({int status, Object? body, Map<String, List<String>>? headers}) err(int status, String code,
        {int? retryAfterSeconds, String? reason}) =>
    (
      status: status,
      body: {
        'success': false,
        'error': {'code': code, 'message': 'msg', 'retryAfterSeconds': ?retryAfterSeconds, 'reason': ?reason},
        'requestId': 'req-2',
      },
      headers: null,
    );

void main() {
  late FakeAdapter adapter;
  late ReviewApi api;
  var n = 0;

  ReviewApi make(({int status, Object? body, Map<String, List<String>>? headers}) Function(RequestOptions) h) {
    adapter = FakeAdapter(h);
    final dio = Dio()..httpClientAdapter = adapter;
    return ReviewApi(auth: FixedAuth('https://money.example.com', 'etk_test'), dio: dio, idempotencyKeys: () => 'key-${++n}');
  }

  test('transactions: category and local-day date range go on the query', () async {
    api = make((o) => ok({'data': <Object>[], 'total': 0}));
    await api.transactions(category: 'food', dateFrom: DateTime(2026, 10, 1), dateTo: DateTime(2026, 10, 15));
    final q = adapter.requests.single.options.uri.queryParameters;
    expect(q['category'], 'food');
    expect(DateTime.parse(q['dateFrom']!).toLocal(), DateTime(2026, 10, 1));
    final to = DateTime.parse(q['dateTo']!).toLocal();
    expect([to.year, to.month, to.day, to.hour, to.minute], [2026, 10, 15, 23, 59]);
  });

  group('goals api', () {
    Map<String, dynamic> goal({String id = 'g1', int saved = 0, bool done = false}) => {
          '_id': id,
          'name': 'Trip',
          'targetAmount': 100000,
          'savedAmount': saved,
          'isCompleted': done,
          'icon': '✈️',
          'targetDate': '2026-12-31T18:30:00.000Z',
        };

    test('list reads the goals with a GET and no idempotency key', () async {
      api = make((o) => ok([goal(), goal(id: 'g2', saved: 100000)]));
      final goals = await GoalsApi(api.call).list();
      final r = adapter.requests.single.options;
      expect((r.method, r.uri.path), ('GET', '/api/integrations/goals'));
      expect(r.headers.containsKey('Idempotency-Key'), isFalse);
      expect(goals.map((g) => g.id), ['g1', 'g2']);
      expect(goals.last.reached, isTrue, reason: 'saved >= target even if the flag is not set yet');
      expect(goals.first.reached, isFalse);
      expect(goals.first.targetDate, isNotNull);
      expect(goals.first.progress, 0);
    });

    test('create posts the fields with an idempotency key', () async {
      api = make((o) => ok(goal(), status: 201));
      await GoalsApi(api.call).create(name: 'Trip', targetAmount: 100000, targetDate: DateTime(2026, 12, 31), icon: '✈️', idempotencyKey: 'mine');
      final r = adapter.requests.single;
      expect((r.options.method, r.options.uri.path), ('POST', '/api/integrations/goals'));
      expect(r.options.headers['Idempotency-Key'], 'mine');
      final body = r.body! as Map;
      expect(body['name'], 'Trip');
      expect(body['targetAmount'], 100000);
      expect(body['savedAmount'], 0);
      expect(body['icon'], '✈️');
      expect(DateTime.parse(body['targetDate'] as String).toLocal(), DateTime(2026, 12, 31));
    });

    test('update sends only what changed, delete hits the id', () async {
      api = make((o) => ok(o.method == 'DELETE' ? {'id': 'g1', 'deleted': true} : goal(saved: 5000)));
      final updated = await GoalsApi(api.call).update('g1', savedAmount: 5000);
      var r = adapter.requests.single;
      expect((r.options.method, r.options.uri.path), ('PATCH', '/api/integrations/goals/g1'));
      expect(r.body, {'savedAmount': 5000});
      expect(r.options.headers['Idempotency-Key'], startsWith('key-'));
      expect(updated.savedAmount, 5000);

      await GoalsApi(api.call).delete('g1');
      r = adapter.requests.last;
      expect((r.options.method, r.options.uri.path), ('DELETE', '/api/integrations/goals/g1'));
      expect(r.options.headers['Idempotency-Key'], isNotNull);
    });

    test('a server without the routes answers 404, which stays visible', () async {
      api = make((o) => err(404, 'NOT_FOUND'));
      await expectLater(
        GoalsApi(api.call).list(),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 404)),
      );
    });

    test('an unreadable goal is a bad response, not a crash', () async {
      api = make((o) => ok([<String, Object>{'name': 'x'}]));
      await expectLater(GoalsApi(api.call).list(), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'BAD_RESPONSE')));
    });
  });

  group('app update', () {
    test('latestRelease parses the newest build', () async {
      api = make((o) => ok({
            'configured': true,
            'latest': {'version': '1.1.0', 'build': 11, 'notes': 'Faster.', 'publishedAt': '2026-10-16T08:00:00Z', 'sizeBytes': 100, 'sha256': 'ABC'},
          }));
      final r = await api.latestRelease();
      expect(adapter.requests.single.options.uri.path, '/api/integrations/app-update');
      expect((r!.version, r.build, r.sizeBytes, r.sha256), ('1.1.0', 11, 100, 'abc'));
    });

    test('no release, or a server without the endpoint, means no update', () async {
      api = make((o) => ok({'configured': false, 'latest': null}));
      expect(await api.latestRelease(), isNull);
      api = make((o) => err(404, 'NOT_FOUND'));
      expect(await api.latestRelease(), isNull);
    });

    test('other errors are not hidden', () async {
      api = make((o) => err(401, 'UNAUTHORIZED'));
      expect(api.latestRelease(), throwsA(isA<ApiException>()));
    });

    test('releaseDownloadUrl only accepts an https URL', () async {
      api = make((o) => ok({'url': 'https://objects.example.com/x'}));
      expect(await api.releaseDownloadUrl(), 'https://objects.example.com/x');
      api = make((o) => ok({'url': 'http://objects.example.com/x'}));
      expect(api.releaseDownloadUrl(), throwsA(isA<ApiException>()));
    });
  });

  test('GET summary unwraps envelope and parses paise', () async {
    api = make((_) => ok(summaryJson()));
    final s = await api.summary();
    expect(s.accounts, hasLength(2));
    expect(s.accounts.first.id, 'acc1');
    expect(s.stats.expense, 2345050);
    final r = adapter.requests.single.options;
    expect(r.uri.toString(), 'https://money.example.com/api/integrations/summary');
    expect(r.headers['Authorization'], 'Bearer etk_test');
    expect(r.headers.containsKey('Idempotency-Key'), isFalse, reason: 'GETs carry no idempotency key');
  });

  test('inbox parses both sections', () async {
    api = make((_) => ok(inboxJson()));
    final inbox = await api.inbox();
    expect(inbox.counts.couldntMatch, 3);
    expect(inbox.needsReview.first.source, 'notification');
    expect(inbox.needsReview[1].alsoSeenIn.single.parsed.amount, 26000);
    expect(inbox.couldntMatch[1].relatedTransaction?.id, 'txR');
  });

  test('accounts list', () async {
    api = make((_) => ok([summaryJson()['accounts'][0]]));
    expect((await api.accounts()).single.name, 'HDFC Savings');
  });

  group('mutations always send an Idempotency-Key', () {
    setUp(() => api = make((_) => ok({'transactionId': 'tx9', 'correctionId': 'c1'})));

    test('confirm', () async {
      await api.confirm('tx1');
      final r = adapter.requests.single.options;
      expect(r.method, 'POST');
      expect(r.path, endsWith('/api/integrations/review/transactions/tx1/confirm'));
      expect(r.headers['Idempotency-Key'], matches(idempotencyKeyPattern));
    });

    test('correct sends changes + reason', () async {
      final id = await api.correct('tx1', changes: {'amount': 26000}, reason: 'wrong_amount', idempotencyKey: 'mine-1');
      expect(id, 'c1');
      final rec = adapter.requests.single;
      expect(rec.options.headers['Idempotency-Key'], 'mine-1');
      expect(rec.body, {
        'changes': {'amount': 26000},
        'reason': 'wrong_amount',
      });
    });

    test('resolve create body', () async {
      await api.resolveCapture(
        'q1',
        ResolveAction.create(accountId: 'acc1', type: 'expense', amount: 25000, description: 'Swiggy', rememberDigits: true),
      );
      final rec = adapter.requests.single;
      expect(rec.options.path, endsWith('/review/captures/q1/resolve'));
      expect(rec.body, containsPair('action', 'create'));
      expect(rec.body, containsPair('rememberDigits', true));
      expect(rec.options.headers['Idempotency-Key'], isNotNull);
    });

    test('link / keep_mine / use_sms', () async {
      await api.resolveCapture('q2', ResolveAction.link);
      await api.resolveCapture('q3', ResolveAction.keepMine());
      await api.resolveCapture('q3', ResolveAction.useSms);
      expect(adapter.requests.map((r) => (r.body as Map)['action']), ['link', 'keep_mine', 'use_sms']);
      final keys = adapter.requests.map((r) => r.options.headers['Idempotency-Key']).toSet();
      expect(keys, hasLength(3), reason: 'separate actions get separate keys');
    });

    test('discard is DELETE with key', () async {
      await api.discardCapture('q1');
      final r = adapter.requests.single.options;
      expect(r.method, 'DELETE');
      expect(r.headers['Idempotency-Key'], isNotNull);
    });
  });

  group('error mapping', () {
    test('401', () async {
      api = make((_) => err(401, 'UNAUTHORIZED'));
      await expectLater(api.inbox(), throwsA(isA<ApiException>().having((e) => e.isUnauthorized, 'unauthorized', true)));
    });

    test('plainMessage never shows a raw server string, userMessage keeps its known copy', () {
      const schema = ApiException(code: 'VALIDATION_ERROR', message: 'Expected number, received nan', status: 400);
      expect(schema.plainMessage, isNot(contains('nan')));
      expect(schema.plainMessage, contains('Check what you entered'));
      const unlisted = ApiException(code: 'FUND_LIMIT', message: 'A fund can hold at most 1e12 rupees', status: 400);
      expect(unlisted.plainMessage, isNot(contains('1e12')));
      expect(unlisted.plainMessage, 'Something went wrong. Try again.');
      const clash = ApiException(code: 'CONFLICT', message: 'duplicate key {x:1}', status: 409);
      expect(clash.plainMessage, isNot(contains('duplicate')));
      // The codes the app knows read the same either way.
      for (final e in const [
        ApiException(code: 'NOT_FOUND', message: 'raw'),
        ApiException(code: 'NETWORK', message: ''),
        ApiException(code: 'IDEMPOTENCY_CONFLICT', message: 'raw'),
        ApiException(code: 'RATE_LIMITED', message: 'raw', retryAfterSeconds: 9),
        ApiException(code: 'INTERNAL_ERROR', message: 'raw', status: 500),
      ]) {
        expect(e.plainMessage, e.userMessage);
      }
      // userMessage is unchanged for the screens that rely on it.
      expect(schema.userMessage, 'Expected number, received nan');
    });

    test('429 carries retryAfterSeconds', () async {
      api = make((_) => err(429, 'RATE_LIMITED', retryAfterSeconds: 42));
      await expectLater(
        api.summary(),
        throwsA(isA<ApiException>()
            .having((e) => e.retryAfterSeconds, 'retry', 42)
            .having((e) => e.userMessage, 'copy', contains('42s'))),
      );
    });

    test('409 with service reason', () async {
      api = make((_) => err(409, 'CONFLICT', reason: 'INVALID_STATE'));
      await expectLater(
        api.confirm('tx1'),
        throwsA(isA<ApiException>().having((e) => e.reason, 'reason', 'INVALID_STATE').having((e) => e.status, 'status', 409)),
      );
    });

    test('400 missing key message passes through', () async {
      api = make((_) => err(400, 'VALIDATION_ERROR'));
      await expectLater(api.confirm('tx1'), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION_ERROR')));
    });

    test('non-envelope 502 page', () async {
      api = make((_) => (status: 502, body: '<html>bad gateway</html>', headers: null));
      await expectLater(api.summary(), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'INTERNAL_ERROR')));
    });

    test('network failure', () async {
      api = make((_) => ok({}));
      adapter.throwError = DioException.connectionError(requestOptions: RequestOptions(), reason: 'offline');
      await expectLater(api.summary(), throwsA(isA<ApiException>().having((e) => e.isNetwork, 'network', true)));
    });

    test('not connected', () async {
      final noAuth = ReviewApi(auth: _NoAuth());
      await expectLater(noAuth.inbox(), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'NOT_CONNECTED')));
    });
  });

  test('generated idempotency keys match the backend pattern and differ', () {
    final a = newIdempotencyKey();
    final b = newIdempotencyKey();
    expect(a, matches(idempotencyKeyPattern));
    expect(a, isNot(b));
  });
  test('home: one request when the server has /home', () async {
    api = make((o) => o.uri.path.endsWith('/api/integrations/home') ? ok(homeJson()) : err(500, 'INTERNAL_ERROR'));
    final m = await api.homeJson();
    expect(adapter.requests, hasLength(1));
    expect((m['latest'] as List), hasLength(3));
  });

  test('home: an older server (404) falls back to summary + transactions + review, then stops asking', () async {
    api = make((o) {
      final p = o.uri.path;
      if (p.endsWith('/api/integrations/home')) return err(404, 'NOT_FOUND');
      if (p.endsWith('/api/integrations/summary')) return ok({...summaryJson(), 'user': {'name': 'A'}});
      if (p.endsWith('/api/integrations/transactions')) return ok({'data': ledgerJson().take(3).toList(), 'total': null});
      if (p.endsWith('/api/integrations/review')) return ok(inboxJson());
      return err(500, 'INTERNAL_ERROR');
    });
    final m = await api.homeJson();
    expect(m['reviewCounts'], inboxJson()['counts']);
    expect((m['latest'] as List), hasLength(3));
    expect(adapter.requests.where((r) => r.options.uri.path.endsWith('/home')), hasLength(1));
    await api.homeJson();
    expect(adapter.requests.where((r) => r.options.uri.path.endsWith('/home')), hasLength(1), reason: '404 remembered');
    final tx = adapter.requests.firstWhere((r) => r.options.uri.path.endsWith('/transactions'));
    expect(tx.options.uri.queryParameters['total'], 'false');
  });

}

class _NoAuth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => null;
}
