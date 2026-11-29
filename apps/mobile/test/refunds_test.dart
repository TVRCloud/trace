import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/refunds_api.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/refunds.dart';
import 'package:trace_money/features/refunds/refunds_screen.dart';
import 'package:trace_money/features/review/refund_widgets.dart';
import 'package:trace_money/features/review/review_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

Map<String, dynamic> original({
  String id = 'o1',
  String name = 'Amazon',
  int amount = 49900,
  String cat = 'shopping',
}) => {
  'id': id,
  'accountId': 'acc1',
  'accountName': 'HDFC Savings',
  'amount': amount,
  'currency': 'INR',
  'category': cat,
  'description': name,
  'date': '2026-10-20T10:00:00.000Z',
};

Map<String, dynamic> suggestion({
  String id = 'c1',
  String desc = 'AMAZON REFUND',
  int amount = 49900,
  Map<String, dynamic>? orig,
}) => {
  'id': id,
  'accountId': 'acc1',
  'accountName': 'HDFC Savings',
  'amount': amount,
  'currency': 'INR',
  'category': 'other',
  'description': desc,
  'date': '2026-10-23T09:00:00.000Z',
  'status': 'suggested',
  'original': orig ?? original(),
};

class _Auth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async =>
      (baseUrl: 'https://x.test', authorization: 'Bearer k');
}

class _Recorder implements HttpClientAdapter {
  _Recorder(this.respond);
  final (int, Object?) Function(RequestOptions) respond;
  final calls = <(RequestOptions, Object?)>[];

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
    calls.add((options, body));
    final (status, data) = respond(options);
    return ResponseBody.fromString(
      jsonEncode(data),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, Object?> ok(Object? data) => {
  'success': true,
  'data': data,
  'requestId': 'r',
};

/// Answers the UI and records what it was asked, with no network.
class FakeRefunds extends RefundsApi {
  FakeRefunds(this.items, {this.failConfirm, this.listError})
    : super(ReviewApi(auth: _Auth()));
  List<RefundSuggestion> items;
  final ApiException? failConfirm;
  final Object? listError;
  final calls = <String>[];
  final keys = <String?>[];

  @override
  Future<List<RefundSuggestion>> list() async {
    calls.add('list');
    if (listError != null) throw listError!;
    return items;
  }

  @override
  Future<RefundSuggestion> confirm(
    String creditId, {
    String? originalId,
    String? idempotencyKey,
  }) async {
    calls.add('confirm:$creditId:${originalId ?? '-'}');
    keys.add(idempotencyKey);
    if (failConfirm != null) throw failConfirm!;
    return items.firstWhere((s) => s.id == creditId, orElse: () => items.first);
  }

  @override
  Future<RefundSuggestion> reject(
    String creditId, {
    String? idempotencyKey,
  }) async {
    calls.add('reject:$creditId');
    keys.add(idempotencyKey);
    return items.firstWhere((s) => s.id == creditId, orElse: () => items.first);
  }
}

List<RefundSuggestion> items() => [
  RefundSuggestion.fromJson(suggestion()),
  RefundSuggestion.fromJson(
    suggestion(
      id: 'c2',
      desc: 'Zomato credit',
      amount: 20000,
      orig: original(id: 'o2', name: 'Zomato', amount: 64000, cat: 'food'),
    ),
  ),
];

Widget screen(
  FakeRefunds fake, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool noAnimations = false,
}) => harness(
  screen: const RefundsScreen(),
  brightness: brightness,
  textScale: scale,
  disableAnimations: noAnimations,
  native: FakeNative(),
  extra: [refundsApiProvider.overrideWithValue(fake)],
);

void main() {
  group('API', () {
    (_Recorder, RefundsApi) api(
      (int, Object?) Function(RequestOptions) respond,
    ) {
      final adapter = _Recorder(respond);
      final dio = Dio()..httpClientAdapter = adapter;
      return (adapter, RefundsApi(ReviewApi(auth: _Auth(), dio: dio)));
    }

    test('list reads the suggestions with their original expense', () async {
      final (a, r) = api((_) => (200, ok([suggestion()])));
      final list = await r.list();
      expect(
        a.calls.single.$1.uri.toString(),
        'https://x.test/api/integrations/refunds',
      );
      expect(a.calls.single.$1.method, 'GET');
      expect(list.single.id, 'c1');
      expect(list.single.amount, 49900);
      expect(list.single.original!.description, 'Amazon');
      expect(list.single.original!.category, 'shopping');
      expect(list.single.isPartial, isFalse);
      expect(
        RefundSuggestion.fromJson(suggestion(amount: 20000)).isPartial,
        isTrue,
      );
    });

    test('confirm posts the chosen expense with an Idempotency-Key and reads the refund back', () async {
      final (a, r) = api(
        (_) => (
          200,
          ok({
            'refund': {...suggestion(), 'status': 'confirmed'},
          }),
        ),
      );
      final done = await r.confirm(
        'c1',
        originalId: 'o1',
        idempotencyKey: 'k1',
      );
      final (opts, body) = a.calls.single;
      expect(opts.uri.path, '/api/integrations/refunds/c1/confirm');
      expect(opts.method, 'POST');
      expect(opts.headers['Idempotency-Key'], 'k1');
      expect(body, {'originalId': 'o1'});
      expect(done.status, RefundStatus.confirmed);
    });

    test('reject posts with a key, a fresh one when none is given', () async {
      final (a, r) = api(
        (_) => (
          200,
          ok({
            'refund': {...suggestion(), 'status': 'rejected', 'original': null},
          }),
        ),
      );
      final done = await r.reject('c1');
      expect(a.calls.single.$1.uri.path, '/api/integrations/refunds/c1/reject');
      expect(a.calls.single.$1.headers['Idempotency-Key'], isNotEmpty);
      expect(done.status, RefundStatus.rejected);
      expect(done.original, isNull);
    });

    test(
      'an old server and a conflict map to errors the screens understand',
      () async {
        final (_, old) = api(
          (_) => (
            404,
            {
              'success': false,
              'error': {'code': 'HTTP_404', 'message': 'x'},
              'requestId': 'r',
            },
          ),
        );
        await expectLater(
          old.list(),
          throwsA(isA<ApiException>().having((e) => e.status, 'status', 404)),
        );
        final (_, busy) = api(
          (_) => (
            409,
            {
              'success': false,
              'error': {
                'code': 'CONFLICT',
                'message': 'That expense has already been refunded',
                'reason': 'INVALID_STATE',
              },
              'requestId': 'r',
            },
          ),
        );
        await expectLater(
          busy.confirm('c1'),
          throwsA(
            isA<ApiException>().having(
              (e) => refundErrorMessage(e),
              'message',
              'That expense has already been refunded.',
            ),
          ),
        );
      },
    );

    test('a row without an id, amount or date is a bad response', () {
      expect(
        () => RefundSuggestion.fromJson({'id': 'x'}),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => RefundSuggestion.fromJson('nope'),
        throwsA(isA<ApiException>()),
      );
    });

    test('the review inbox carries refundSuggestion when present and null when not', () {
      final inbox = ReviewInbox.fromJson({
        'counts': {'needsReview': 2},
        'needsReview': [
          {
            ...txnJson(id: 'a', type: 'income', amount: 49900),
            'refundSuggestion': original(),
          },
          txnJson(id: 'b'),
          {...txnJson(id: 'c'), 'refundSuggestion': null},
        ],
        'couldntMatch': [],
      });
      expect(inbox.needsReview[0].refundSuggestion!.id, 'o1');
      expect(inbox.needsReview[1].refundSuggestion, isNull);
      expect(inbox.needsReview[2].refundSuggestion, isNull);
    });
  });

  group('error words', () {
    test('a conflict keeps the server sentence, a missing credit says so, network is plain', () {
      expect(
        refundErrorMessage(
          const ApiException(
            code: 'CONFLICT',
            message: 'This credit is already linked to an expense',
            status: 409,
          ),
        ),
        'This credit is already linked to an expense.',
      );
      expect(
        refundErrorMessage(
          const ApiException(code: 'CONFLICT', message: '', status: 409),
        ),
        contains('already handled'),
      );
      expect(
        refundErrorMessage(
          const ApiException(code: 'NOT_FOUND', message: 'x', status: 404),
        ),
        contains('nothing to match'),
      );
      expect(refundErrorMessage(StateError('x')), contains("Couldn't reach"));
    });
  });

  group('Refunds screen', () {
    testWidgets('lists each credit with its expense and what a yes does', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1200));
      await tester.pumpWidget(screen(FakeRefunds(items())));
      await tester.pumpAndSettle();
      expect(find.text('2 credits look like money back.'), findsOneWidget);
      expect(find.text('AMAZON REFUND'), findsOneWidget);
      expect(find.text('Amazon'), findsOneWidget);
      expect(
        find.textContaining(
          '₹499.00 comes off Shopping instead of counting as income',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('₹200.00 of ₹640.00 comes off Food'),
        findsOneWidget,
        reason: 'a partial refund says how much',
      );
    });

    testWidgets(
      'yes confirms with the expense and a key, shows the answer, and Undo unlinks',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1200));
        final fake = FakeRefunds(items());
        await tester.pumpWidget(screen(fake));
        await tester.pumpAndSettle();
        fake.calls.clear();
        await tester.tap(find.text("Yes, it's a refund").first);
        await tester.pump();
        await tester.pumpAndSettle();
        expect(fake.calls, ['confirm:c1:o1']);
        expect(fake.keys.single, isNotEmpty);
        expect(find.text('Linked as a refund'), findsOneWidget);
        expect(
          find.text('Counted against Shopping, not as income.'),
          findsOneWidget,
        );
        expect(fake.calls, [
          'confirm:c1:o1',
        ], reason: 'the list does not reload under the card');

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(fake.calls, ['confirm:c1:o1', 'reject:c1']);
        expect(
          find.text('Unlinked. This counts as income again.'),
          findsOneWidget,
        );
      },
    );

    testWidgets('a second yes after an Undo uses a fresh key', (tester) async {
      final fake = FakeRefunds(items());
      final c = ProviderContainer(
        overrides: [refundsApiProvider.overrideWithValue(fake)],
        retry: (_, _) => null,
      );
      addTearDown(c.dispose);
      final actions = RefundActions(c, refresh: false);
      await actions.confirm('c1');
      await actions.reject('c1');
      await actions.confirm('c1');
      expect(
        fake.keys.toSet().length,
        3,
        reason: 'each answer is its own action',
      );
    });

    testWidgets('not a refund closes the card with one plain line', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1200));
      final fake = FakeRefunds(items());
      await tester.pumpWidget(screen(fake));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not a refund').first);
      await tester.pumpAndSettle();
      expect(fake.calls.last, 'reject:c1');
      expect(find.text('Got it. This counts as income.'), findsOneWidget);
    });

    testWidgets(
      'a conflict from the server is shown in its own words and the card stays',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1200));
        final fake = FakeRefunds(
          items(),
          failConfirm: const ApiException(
            code: 'CONFLICT',
            message: 'That expense has already been refunded',
            status: 409,
            reason: 'INVALID_STATE',
          ),
        );
        await tester.pumpWidget(screen(fake));
        await tester.pumpAndSettle();
        await tester.tap(find.text("Yes, it's a refund").first);
        await tester.pumpAndSettle();
        expect(
          find.text('That expense has already been refunded.'),
          findsOneWidget,
        );
        expect(
          find.text("Yes, it's a refund"),
          findsWidgets,
          reason: 'the person can try again or say no',
        );
      },
    );

    testWidgets('empty, old server and failure each get their own state', (
      tester,
    ) async {
      usePhone(tester);
      await tester.pumpWidget(screen(FakeRefunds(const [])));
      await tester.pumpAndSettle();
      expect(find.text('No refunds to check'), findsOneWidget);

      await tester.pumpWidget(
        screen(
          FakeRefunds(
            const [],
            listError: const ApiException(
              code: 'HTTP_404',
              message: '',
              status: 404,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Update the server'), findsOneWidget);

      await tester.pumpWidget(
        screen(
          FakeRefunds(
            const [],
            listError: const ApiException(code: 'NETWORK', message: ''),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('shows skeletons first', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(screen(FakeRefunds(items())));
      expect(find.bySemanticsLabel('Loading'), findsWidgets);
      await tester.pumpAndSettle();
    });

    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
          'fits in ${b.name} at ${scale}x text, with and without animations',
          (tester) async {
            usePhone(tester, logical: const Size(360, 800));
            for (final noAnim in [false, true]) {
              await tester.pumpWidget(
                screen(
                  FakeRefunds(items()),
                  brightness: b,
                  scale: scale,
                  noAnimations: noAnim,
                ),
              );
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              await tester.tap(find.text("Yes, it's a refund").first);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
            }
          },
        );
      }
    }
  });

  group('Review inbox', () {
    ReviewInbox inbox() => ReviewInbox.fromJson({
      'counts': {'needsReview': 2},
      'needsReview': [
        {
          ...txnJson(
            id: 'cr1',
            type: 'income',
            amount: 49900,
            description: 'AMAZON REFUND',
          ),
          'refundSuggestion': original(),
        },
        txnJson(id: 'tx2', description: 'Swiggy'),
      ],
      'couldntMatch': [],
    });

    Widget review(FakeRefunds fake, {double scale = 1}) => harness(
      screen: const ReviewScreen(),
      brightness: Brightness.light,
      textScale: scale,
      native: FakeNative(),
      defaultInbox: false,
      extra: [
        reviewInboxProvider.overrideWith((ref) async => inbox()),
        refundsApiProvider.overrideWithValue(fake),
      ],
    );

    testWidgets(
      'a credit with a match asks "Refund of Amazon?" and only that row does',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1000));
        await tester.pumpWidget(review(FakeRefunds(items())));
        await tester.pumpAndSettle();
        expect(find.text('Refund of Amazon, ₹499.00?'), findsOneWidget);
        expect(find.byType(RefundHint), findsOneWidget);
      },
    );

    testWidgets('yes confirms the match and offers Undo, which unlinks', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1000));
      final fake = FakeRefunds(items());
      await tester.pumpWidget(review(fake));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yes, a refund'));
      await tester.pumpAndSettle();
      expect(fake.calls, containsAllInOrder(['confirm:cr1:o1']));
      expect(
        find.text('Counted against Shopping, not as income'),
        findsOneWidget,
      );
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('reject:cr1'));
    });

    testWidgets('no says it counts as income', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final fake = FakeRefunds(items());
      await tester.pumpWidget(review(fake));
      await tester.pumpAndSettle();
      await tester.tap(find.text('No'));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('reject:cr1'));
      expect(find.text('Got it. This counts as income.'), findsOneWidget);
    });

    testWidgets('credits beyond the ones shown here get a way in to the list', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1000));
      await tester.pumpWidget(review(FakeRefunds(items())));
      await tester.pumpAndSettle();
      expect(
        find.text('One more credit may be a refund'),
        findsOneWidget,
        reason: 'two suggestions, one shown on its row',
      );
    });

    testWidgets('an old server adds nothing to the inbox', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      await tester.pumpWidget(
        review(
          FakeRefunds(
            const [],
            listError: const ApiException(
              code: 'HTTP_404',
              message: '',
              status: 404,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('may be a refund'), findsNothing);
      expect(find.text('Swiggy'), findsOneWidget);
    });

    testWidgets('fits at 200% text', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      await tester.pumpWidget(review(FakeRefunds(items()), scale: 2));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
