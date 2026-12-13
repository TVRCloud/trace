import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/idempotency.dart';
import 'package:trace_money/core/api/notifications_api.dart';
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
  final ({int status, Object? body, Map<String, List<String>>? headers})
  Function(RequestOptions o)
  handler;
  final requests = <_Recorded>[];
  Object? throwError;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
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

({int status, Object? body, Map<String, List<String>>? headers}) ok(
  Object data, {
  int status = 200,
}) => (
  status: status,
  body: {'success': true, 'data': data, 'requestId': 'req-1'},
  headers: null,
);

({int status, Object? body, Map<String, List<String>>? headers}) err(
  int status,
  String code, {
  int? retryAfterSeconds,
  String? reason,
}) => (
  status: status,
  body: {
    'success': false,
    'error': {
      'code': code,
      'message': 'msg',
      'retryAfterSeconds': ?retryAfterSeconds,
      'reason': ?reason,
    },
    'requestId': 'req-2',
  },
  headers: null,
);

void main() {
  test('baseHeaders skips unknown and 0 (models default a missing updatedAt to 0)', () {
    expect(ReviewApi.baseHeaders(0), isNull);
    expect(ReviewApi.baseHeaders(-1), isNull);
    expect(ReviewApi.baseHeaders(null), isNull);
    expect(ReviewApi.baseHeaders(1700), {'X-Base-Updated-At': '1700'});
  });

  late FakeAdapter adapter;
  late ReviewApi api;
  var n = 0;

  ReviewApi make(
    ({int status, Object? body, Map<String, List<String>>? headers}) Function(
      RequestOptions,
    )
    h,
  ) {
    adapter = FakeAdapter(h);
    final dio = Dio()..httpClientAdapter = adapter;
    return ReviewApi(
      auth: FixedAuth('https://money.example.com', 'etk_test'),
      dio: dio,
      idempotencyKeys: () => 'key-${++n}',
    );
  }

  group('notification settings base', () {
    Object settingsBody() => {'enabled': {'bill_due': false}, 'updatedAt': 0};

    test('a base of 0 (the default row) is sent as X-Base-Updated-At: 0', () async {
      api = make((o) => ok(settingsBody()));
      await NotificationsApi(api).updateSettings({'bill_due': false}, baseUpdatedAt: 0);
      expect(adapter.requests.single.options.headers['X-Base-Updated-At'], '0');
    });

    test('a real base is sent as is, no base sends no header', () async {
      api = make((o) => ok(settingsBody()));
      await NotificationsApi(api).updateSettings({'bill_due': false}, baseUpdatedAt: 1700);
      await NotificationsApi(api).updateSettings({'bill_due': false});
      expect(adapter.requests[0].options.headers['X-Base-Updated-At'], '1700');
      expect(adapter.requests[1].options.headers.containsKey('X-Base-Updated-At'), isFalse);
    });
  });

  group('app update', () {
    Map<String, Object?> latest({String? sha = 'abc'}) => {
      'version': '1.1.0',
      'build': 11,
      'notes': 'Faster.',
      'size': 100,
      'sha256': sha,
      'url': 'https://github.com/TVRCloud/trace/releases/download/v1.1.0/trace-1.1.0-11.apk',
      'publishedAt': '2026-10-16T08:00:00Z',
    };

    test('latestRelease reads GET /api/app/update', () async {
      api = make(
        (o) => (status: 200, body: {'latest': latest()}, headers: null),
      );
      final r = await api.latestRelease();
      expect(adapter.requests.single.options.uri.path, '/api/app/update');
      expect(
        (r!.version, r.build, r.sizeBytes, r.sha256),
        ('1.1.0', 11, 100, 'abc'),
      );
      expect(r.url, startsWith('https://github.com/'));
    });

    test('a release without a digest has no sha256', () async {
      api = make(
        (o) =>
            (status: 200, body: {'latest': latest(sha: null)}, headers: null),
      );
      expect((await api.latestRelease())!.sha256, isNull);
    });

    test('no release means no update', () async {
      api = make((o) => (status: 200, body: {'latest': null}, headers: null));
      expect(await api.latestRelease(), isNull);
    });

    test('a release whose link is not https is ignored', () async {
      api = make(
        (o) => (
          status: 200,
          body: {
            'latest': {...latest(), 'url': 'http://github.com/x.apk'},
          },
          headers: null,
        ),
      );
      expect(await api.latestRelease(), isNull);
    });

    test('errors are not hidden', () async {
      api = make((o) => err(500, 'INTERNAL_ERROR'));
      await expectLater(api.latestRelease(), throwsA(isA<ApiException>()));
    });
  });

  group('review', () {
    test('inbox parses both sections', () async {
      api = make((_) => (status: 200, body: inboxJson(), headers: null));
      final inbox = await api.inbox();
      expect(adapter.requests.single.options.uri.path, '/api/review');
      expect(inbox.needsReview, hasLength(2));
      expect(inbox.needsReview.first.source, 'notification');
      expect(inbox.needsReview.first.title, 'Swiggy');
      expect(inbox.needsReview.first.capture?.channel, 'notification');
      expect(inbox.couldntMatch, hasLength(3));
      expect(inbox.couldntMatch.first.reason, 'no_matching_account');
      expect(inbox.counts.total, 5);
    });

    test('counts read GET /api/review/counts', () async {
      api = make(
        (_) => (
          status: 200,
          body: {'needsReview': 2, 'couldntMatch': 3},
          headers: null,
        ),
      );
      final c = await api.reviewCounts();
      expect(adapter.requests.single.options.uri.path, '/api/review/counts');
      expect((c.needsReview, c.couldntMatch, c.total), (2, 3, 5));
    });

    test('an unreadable row is a bad response', () async {
      api = make(
        (_) => (
          status: 200,
          body: {
            'needsReview': [
              {'id': 'x'},
            ],
            'couldntMatch': [],
          },
          headers: null,
        ),
      );
      await expectLater(
        api.inbox(),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'BAD_RESPONSE'),
        ),
      );
    });

    group('actions', () {
      setUp(
        () => api = make(
          (_) =>
              (status: 200, body: {'id': 'tx9', 'confirmed': 4}, headers: null),
        ),
      );

      test('confirm sends remember', () async {
        await api.confirm('tx1');
        await api.confirm('tx1', remember: true);
        final r = adapter.requests.first.options;
        expect(r.method, 'POST');
        expect(r.path, endsWith('/api/review/transactions/tx1/confirm'));
        expect(adapter.requests.map((x) => x.body), [
          {'remember': false},
          {'remember': true},
        ]);
      });

      test('confirm all answers how many', () async {
        expect(await api.confirmAll(), 4);
        expect(
          adapter.requests.single.options.path,
          endsWith('/api/review/confirm-all'),
        );
      });

      test('a correction is a PATCH of the transaction', () async {
        await api.correct('tx1', {'amount': 26000, 'payee': null});
        final rec = adapter.requests.single;
        expect(rec.options.method, 'PATCH');
        expect(rec.options.path, endsWith('/api/transactions/tx1'));
        expect(rec.body, {'amount': 26000, 'payee': null});
      });

      test('not mine deletes the transaction and Undo restores it', () async {
        await api.removeCaptured('tx1');
        await api.restoreCaptured('tx1');
        expect(
          adapter.requests.map(
            (r) => '${r.options.method} ${r.options.uri.path}',
          ),
          [
            'DELETE /api/transactions/tx1',
            'POST /api/transactions/tx1/restore',
          ],
        );
      });

      test(
        'resolve sends the transaction id, account, category and amount',
        () async {
          final id = await api.resolveCapture(
            'q1',
            transactionId: 'new-id',
            accountId: 'acc1',
            categoryId: 'cat-food',
            type: 'expense',
            amount: 25000,
            payee: ' Swiggy ',
            rememberDigits: true,
          );
          expect(id, 'tx9');
          final rec = adapter.requests.single;
          expect(rec.options.path, endsWith('/api/review/captures/q1/resolve'));
          expect(rec.body, {
            'transactionId': 'new-id',
            'accountId': 'acc1',
            'categoryId': 'cat-food',
            'type': 'expense',
            'amount': 25000,
            'payee': 'Swiggy',
            'rememberDigits': true,
          });
        },
      );

      test('a card bill resolve answers the id of the transaction the server returns', () async {
        api = make((_) => (status: 200, body: {'id': 'earlier-transfer', 'type': 'transfer'}, headers: null));
        final id = await api.resolveCapture(
          'q1',
          transactionId: 'new-id',
          accountId: 'bank',
          toAccountId: 'card',
          type: 'transfer',
          amount: 5000,
        );
        expect(id, 'earlier-transfer', reason: 'the returned transaction, not the id the app sent');
        expect(adapter.requests.last.body, containsPair('toAccountId', 'card'));
      });

      test('discard is DELETE of the capture', () async {
        await api.discardCapture('q1');
        final r = adapter.requests.single.options;
        expect(r.method, 'DELETE');
        expect(r.path, endsWith('/api/review/captures/q1'));
      });
    });
  });

  group('error mapping', () {
    test('401', () async {
      api = make((_) => err(401, 'UNAUTHORIZED'));
      await expectLater(
        api.inbox(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.isUnauthorized,
            'unauthorized',
            true,
          ),
        ),
      );
    });

    test('plainMessage never shows a raw server string, userMessage keeps its known copy', () {
      const schema = ApiException(
        code: 'VALIDATION_ERROR',
        message: 'Expected number, received nan',
        status: 400,
      );
      expect(schema.plainMessage, isNot(contains('nan')));
      expect(schema.plainMessage, contains('Check what you entered'));
      const unlisted = ApiException(
        code: 'FUND_LIMIT',
        message: 'A fund can hold at most 1e12 rupees',
        status: 400,
      );
      expect(unlisted.plainMessage, isNot(contains('1e12')));
      expect(unlisted.plainMessage, 'Something went wrong. Try again.');
      const clash = ApiException(
        code: 'CONFLICT',
        message: 'duplicate key {x:1}',
        status: 409,
      );
      expect(clash.plainMessage, isNot(contains('duplicate')));
      // The codes the app knows read the same either way.
      for (final e in const [
        ApiException(code: 'NOT_FOUND', message: 'raw'),
        ApiException(code: 'NETWORK', message: ''),
        ApiException(code: 'IDEMPOTENCY_CONFLICT', message: 'raw'),
        ApiException(
          code: 'RATE_LIMITED',
          message: 'raw',
          retryAfterSeconds: 9,
        ),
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
        api.reviewCounts(),
        throwsA(
          isA<ApiException>()
              .having((e) => e.retryAfterSeconds, 'retry', 42)
              .having((e) => e.userMessage, 'copy', contains('42s')),
        ),
      );
    });

    test('409 with service reason', () async {
      api = make((_) => err(409, 'CONFLICT', reason: 'INVALID_STATE'));
      await expectLater(
        api.confirm('tx1'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.reason, 'reason', 'INVALID_STATE')
              .having((e) => e.status, 'status', 409),
        ),
      );
    });

    test('400 missing key message passes through', () async {
      api = make((_) => err(400, 'VALIDATION_ERROR'));
      await expectLater(
        api.confirm('tx1'),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'VALIDATION_ERROR'),
        ),
      );
    });

    test('non-envelope 502 page', () async {
      api = make(
        (_) => (status: 502, body: '<html>bad gateway</html>', headers: null),
      );
      await expectLater(
        api.reviewCounts(),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'INTERNAL_ERROR'),
        ),
      );
    });

    test('network failure', () async {
      api = make((_) => ok({}));
      adapter.throwError = DioException.connectionError(
        requestOptions: RequestOptions(),
        reason: 'offline',
      );
      await expectLater(
        api.reviewCounts(),
        throwsA(
          isA<ApiException>().having((e) => e.isNetwork, 'network', true),
        ),
      );
    });

    test('not connected', () async {
      final noAuth = ReviewApi(auth: _NoAuth());
      await expectLater(
        noAuth.inbox(),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'NOT_CONNECTED'),
        ),
      );
    });
  });

  test('generated idempotency keys match the backend pattern and differ', () {
    final a = newIdempotencyKey();
    final b = newIdempotencyKey();
    expect(a, matches(idempotencyKeyPattern));
    expect(a, isNot(b));
  });
}

class _NoAuth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => null;
}
