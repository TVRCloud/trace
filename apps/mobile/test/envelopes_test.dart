import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/budgets_api.dart' show isOldServer;
import 'package:trace_money/core/api/envelopes_api.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/envelopes.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/features/envelopes/envelope_sheets.dart';
import 'package:trace_money/features/envelopes/envelopes_screen.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/shared/account_reset.dart';
import 'package:trace_money/shared/sheet_kit.dart' show ProgressButton;
import 'package:trace_money/shared/sheets.dart' show SheetAction;
import 'package:trace_money/shared/widgets.dart' show RoundIconButton;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

Map<String, Object?> envelope(String category, int assigned, int spent) => {
  'category': category,
  'assigned': assigned,
  'spent': spent,
  'left': assigned - spent,
  'overspent': spent > assigned,
};

Map<String, Object?> planJson({
  bool enabled = true,
  String month = '2026-10',
  int income = 5000000,
  List<Map<String, Object?>>? envelopes,
  List<Map<String, Object?>> suggested = const [],
  List<Map<String, Object?>> moves = const [],
  bool hasPrevious = false,
}) {
  final list =
      envelopes ??
      [envelope('food', 1500000, 400000), envelope('rent', 2500000, 2500000)];
  final assigned = list.fold<int>(0, (s, e) => s + (e['assigned']! as int));
  return {
    'enabled': enabled,
    'month': month,
    'currency': 'INR',
    'exponent': 2,
    'income': income,
    'assigned': assigned,
    'unassigned': income - assigned,
    'overAssigned': income - assigned < 0,
    'envelopes': list,
    'suggested': suggested,
    'moves': moves,
    'previousMonth': '2026-09',
    'hasPrevious': hasPrevious,
  };
}

class _Auth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async =>
      (baseUrl: 'https://x.test', authorization: 'Bearer k');
}

class _Recorder implements HttpClientAdapter {
  _Recorder(this.respond);
  final (int, Object?) Function(RequestOptions) respond;
  final List<RequestOptions> calls = [];

  /// When set, every answer waits for it (a request that is still in flight).
  Future<void>? hold;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    if (hold != null) await hold;
    final (status, body) = respond(options);
    return ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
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

/// The server's error shape: the integration `code` on top, the service's own code in `details.errorCode`
/// (ENVELOPES_DISABLED is 409 CONFLICT, INSUFFICIENT and TOO_MANY are 400 VALIDATION_ERROR, ENVELOPE_NOT_FOUND and
/// NOTHING_TO_COPY are 404 NOT_FOUND, PLAN_NOT_EMPTY is 409 CONFLICT, the base currency one carries its own code).
Map<String, Object?> fail(int status, String code, String errorCode) => {
  'success': false,
  'error': {
    'code': code,
    'message': 'm',
    'details': {'errorCode': errorCode},
  },
  'requestId': 'r',
};

(_Recorder, EnvelopesApi) api((int, Object?) Function(RequestOptions) respond) {
  final adapter = _Recorder(respond);
  final dio = Dio()..httpClientAdapter = adapter;
  return (adapter, EnvelopesApi(ReviewApi(auth: _Auth(), dio: dio)));
}

/// A save shows a check for a beat before the sheet closes.
Future<void> finishSave(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pumpAndSettle();
}

void main() {
  group('EnvelopePlan', () {
    test('reads a plan, with the numbers the server worked out', () {
      final p = EnvelopePlan.fromJson(
        planJson(
          suggested: [
            {'category': 'fuel', 'limitAmount': 300000},
          ],
          moves: [
            {
              'from': 'food',
              'to': 'rent',
              'amount': 1000,
              'at': '2026-10-03T10:00:00.000Z',
            },
          ],
          hasPrevious: true,
        ),
      );
      expect(p.enabled, isTrue);
      expect(p.unassigned, 1000000);
      expect(p.settled, isFalse);
      expect(p.envelopes.map((e) => e.category), ['food', 'rent']);
      expect(p.envelope('food')!.left, 1100000);
      expect(p.envelope('rent')!.overspent, isFalse);
      expect(p.suggested.single.limitAmount, 300000);
      expect(p.moves.single.amount, 1000);
      expect(p.previousMonth, '2026-09');
      expect(p.hasPrevious, isTrue);
      expect(p.taken, {'food', 'rent'});
    });

    test('over-assigned has a negative unassigned', () {
      final p = EnvelopePlan.fromJson(planJson(income: 1000000));
      expect(p.unassigned, -3000000);
      expect(p.overAssigned, isTrue);
    });

    test('settled means income is fully assigned', () {
      expect(EnvelopePlan.fromJson(planJson(income: 4000000)).settled, isTrue);
      expect(
        EnvelopePlan.fromJson(planJson(income: 0, envelopes: [])).settled,
        isFalse,
      );
    });

    test('mode off arrives as an empty plan', () {
      final p = EnvelopePlan.fromJson({'enabled': false});
      expect(p.enabled, isFalse);
      expect(p.envelopes, isEmpty);
      expect(p.isEmpty, isTrue);
    });

    test(
      'left and overspent are worked out when the server leaves them out',
      () {
        final e = Envelope.fromJson({
          'category': 'food',
          'assigned': 100,
          'spent': 150,
        });
        expect(e.left, -50);
        expect(e.overspent, isTrue);
        expect(e.used, 1.5);
      },
    );

    test('something that is not a plan is a bad response', () {
      expect(() => EnvelopePlan.fromJson('x'), throwsA(isA<ApiException>()));
      expect(
        () => Envelope.fromJson({'assigned': 1}),
        throwsA(isA<ApiException>()),
      );
    });

    test('monthKey pads', () {
      expect(monthKey(DateTime(2026, 3)), '2026-03');
    });

    test('parseAssigned accepts zero as well as a positive amount', () {
      expect(parseAssigned('1,500.50'), 150050);
      expect(parseAssigned('0'), 0);
      expect(parseAssigned('0.00'), 0);
      expect(parseAssigned(''), isNull);
      expect(parseAssigned('abc'), isNull);
      expect(parseAssigned('-5'), isNull);
    });
  });

  group('error words', () {
    String? say(String code, {int status = 400}) => envelopeErrorMessage(
      ApiException(
        code: 'X',
        message: '',
        status: status,
        details: {'errorCode': code},
      ),
    );

    test('every code the server sends has plain words', () {
      for (final code in [
        'ENVELOPES_DISABLED',
        'PLAN_NOT_EMPTY',
        'ENVELOPE_NOT_FOUND',
        'NOTHING_TO_COPY',
        'INSUFFICIENT',
        'TOO_MANY',
        'BASE_CURRENCY_ONLY_TWO_DECIMALS',
      ]) {
        expect(say(code), isNotNull, reason: code);
      }
      expect(say('BASE_CURRENCY_ONLY_TWO_DECIMALS'), contains('two decimals'));
      expect(say('SOMETHING_ELSE'), isNull);
    });

    test('an old server\'s plain 404 says to update', () {
      expect(
        envelopeErrorMessage(
          const ApiException(code: 'BAD_RESPONSE', message: '', status: 404),
        ),
        contains('Update the server'),
      );
      expect(
        envelopeErrorMessage(
          const ApiException(code: 'NOT_FOUND', message: '', status: 404),
        ),
        isNull,
      );
    });
  });

  group('EnvelopesApi', () {
    test('reads a month', () async {
      final (rec, a) = api((_) => (200, ok(planJson())));
      final p = await a.plan('2026-10');
      expect(p.envelopes, hasLength(2));
      expect(
        rec.calls.single.uri.toString(),
        'https://x.test/api/integrations/envelopes?month=2026-10',
      );
    });

    test('writes carry an Idempotency-Key and the right bodies', () async {
      final (rec, a) = api((_) => (200, ok(planJson())));
      await a.assign(
        month: '2026-10',
        income: 5000000,
        assign: {'food': 100},
        remove: ['rent'],
        idempotencyKey: 'k1',
      );
      await a.move(
        month: '2026-10',
        from: 'food',
        to: 'rent',
        amount: 500,
        idempotencyKey: 'k2',
      );
      await a.move(
        month: '2026-10',
        from: 'food',
        to: 'rent',
        amount: 500,
        allowOverdraw: true,
        idempotencyKey: 'k3',
      );
      await a.copy(month: '2026-10', idempotencyKey: 'k4');
      await a.setEnabled(false, idempotencyKey: 'k5');
      expect(rec.calls.map((c) => '${c.method} ${c.uri.path}'), [
        'PUT /api/integrations/envelopes',
        'POST /api/integrations/envelopes/move',
        'POST /api/integrations/envelopes/move',
        'POST /api/integrations/envelopes/copy',
        'PUT /api/integrations/envelopes/settings',
      ]);
      expect(rec.calls.map((c) => c.headers['Idempotency-Key']), [
        'k1',
        'k2',
        'k3',
        'k4',
        'k5',
      ]);
      expect(rec.calls[0].data, {
        'month': '2026-10',
        'income': 5000000,
        'assign': [
          {'category': 'food', 'assigned': 100},
        ],
        'remove': ['rent'],
      });
      expect(rec.calls[1].data, {
        'month': '2026-10',
        'from': 'food',
        'to': 'rent',
        'amount': 500,
      }, reason: 'no overdraw flag unless asked');
      expect(rec.calls[2].data, containsPair('allowOverdraw', true));
      expect(rec.calls[3].data, {'month': '2026-10'});
      expect(rec.calls[4].data, {'enabled': false});
    });

    test('only what is given is sent', () async {
      final (rec, a) = api((_) => (200, ok(planJson())));
      await a.assign(month: '2026-10', income: 0, idempotencyKey: 'k');
      expect(rec.calls.single.data, {'month': '2026-10', 'income': 0});
    });

    test('a server error keeps its errorCode', () async {
      final (_, a) = api((_) => (409, fail(409, 'CONFLICT', 'PLAN_NOT_EMPTY')));
      await expectLater(
        a.copy(month: '2026-10', idempotencyKey: 'k'),
        throwsA(
          predicate(
            (e) => e is ApiException && e.errorCode == 'PLAN_NOT_EMPTY',
          ),
        ),
      );
    });

    test(
      'an old server\'s 404 is told apart from a missing envelope',
      () async {
        final (_, old) = api((_) => (404, null));
        await expectLater(old.plan('2026-10'), throwsA(predicate(isOldServer)));
        final (_, gone) = api(
          (_) => (404, fail(404, 'NOT_FOUND', 'ENVELOPE_NOT_FOUND')),
        );
        await expectLater(
          gone.plan('2026-10'),
          throwsA(
            predicate((Object? e) => e is ApiException && !isOldServer(e)),
          ),
        );
      },
    );
  });

  group('uncertain outcomes', () {
    ApiException err(int status, String code) =>
        ApiException(code: code, message: '', status: status);

    test('what counts as no answer', () {
      expect(
        isUncertainOutcome(const ApiException(code: 'NETWORK', message: '')),
        isTrue,
      );
      expect(
        isUncertainOutcome(const ApiException(code: 'TIMEOUT', message: '')),
        isTrue,
      );
      expect(isUncertainOutcome(err(500, 'INTERNAL_ERROR')), isTrue);
      expect(isUncertainOutcome(err(408, 'X')), isTrue);
      expect(isUncertainOutcome(err(425, 'X')), isTrue);
      expect(
        isUncertainOutcome(err(400, 'BAD_RESPONSE')),
        isTrue,
        reason: 'a proxy page',
      );
      expect(isUncertainOutcome(err(409, 'IDEMPOTENCY_CONFLICT')), isTrue);
      expect(isUncertainOutcome(err(400, 'VALIDATION_ERROR')), isFalse);
      expect(isUncertainOutcome(err(404, 'NOT_FOUND')), isFalse);
      expect(isUncertainOutcome(StateError('x')), isFalse);
    });

    test(
      'settings: any 2xx is applied, whatever the body looks like',
      () async {
        final (_, a) = api((_) => (200, 'not the envelope'));
        expect(await a.setEnabled(true, idempotencyKey: 'k'), isTrue);
        final (_, b) = api((_) => (500, null));
        await expectLater(
          b.setEnabled(true, idempotencyKey: 'k'),
          throwsA(isA<ApiException>()),
        );
      },
    );
  });

  group('partial answers', () {
    test('any 2xx is a committed write: a body that is not even the envelope gives a partial plan', () async {
      for (final body in <Object?>[
        'garbage',
        {'hello': 'world'},
        {'success': false},
        [1, 2],
      ]) {
        final (_, a) = api((_) => (200, body));
        final p = await a.move(
          month: '2026-10',
          from: 'food',
          to: 'rent',
          amount: 1,
          idempotencyKey: 'k',
        );
        expect(p.partial, isTrue, reason: '$body');
        final q = await a.assign(
          month: '2026-10',
          income: 1,
          idempotencyKey: 'k',
        );
        expect(q.partial, isTrue);
        final r = await a.copy(month: '2026-10', idempotencyKey: 'k');
        expect(r.partial, isTrue);
      }
    });

    test('a 4xx or 5xx stays an error', () async {
      final (_, a) = api((_) => (500, null));
      await expectLater(
        a.move(
          month: '2026-10',
          from: 'a',
          to: 'b',
          amount: 1,
          idempotencyKey: 'k',
        ),
        throwsA(isA<ApiException>()),
      );
    });

    test(
      'partial defaults to false and reads true when the server says so',
      () {
        expect(EnvelopePlan.fromJson(planJson()).partial, isFalse);
        expect(
          EnvelopePlan.fromJson({...planJson(), 'partial': false}).partial,
          isFalse,
        );
        final p = EnvelopePlan.fromJson({
          'enabled': true,
          'month': '2026-10',
          'currency': '',
          'income': 0,
          'envelopes': [],
          'moves': [],
          'partial': true,
        });
        expect(p.partial, isTrue);
      },
    );

    test(
      'a write answers a plan the API hands back untouched, partial or not',
      () async {
        final (_, a) = api(
          (_) => (
            200,
            ok({
              'enabled': true,
              'month': '2026-10',
              'currency': '',
              'partial': true,
            }),
          ),
        );
        final p = await a.copy(month: '2026-10', idempotencyKey: 'k');
        expect(p.partial, isTrue);
      },
    );
  });

  group('MoveKeys', () {
    ApiException err(int status, String code) =>
        ApiException(code: code, message: '', status: status);

    String sig(
      String from,
      String to, {
      int amount = 100,
      bool overdraw = false,
    }) => MoveKeys.signature(
      month: '2026-10',
      from: from,
      to: to,
      amount: amount,
      overdraw: overdraw,
    );

    test('who gets a key back: only a definite 4xx refusal ends it', () {
      expect(isDefiniteRefusal(err(400, 'VALIDATION_ERROR')), isTrue);
      expect(isDefiniteRefusal(err(404, 'NOT_FOUND')), isTrue);
      expect(isDefiniteRefusal(err(409, 'IDEMPOTENCY_CONFLICT')), isFalse);
      expect(isDefiniteRefusal(err(500, 'INTERNAL_ERROR')), isFalse);
      expect(isDefiniteRefusal(err(429, 'RATE_LIMITED')), isFalse);
      expect(isDefiniteRefusal(err(401, 'UNAUTHORIZED')), isFalse);
      expect(
        isDefiniteRefusal(const ApiException(code: 'NETWORK', message: '')),
        isFalse,
      );
      expect(
        isDefiniteRefusal(const ApiException(code: 'TIMEOUT', message: '')),
        isFalse,
      );
      expect(isDefiniteRefusal(StateError('x')), isFalse);
      expect(isDefiniteRefusal(err(502, 'BAD_RESPONSE')), isFalse);
      expect(
        isDefiniteRefusal(err(400, 'BAD_RESPONSE')),
        isFalse,
        reason: 'a body that is not the API\'s own says nothing',
      );
      expect(isDefiniteRefusal(err(408, 'TIMEOUT_FROM_PROXY')), isFalse);
    });

    test('free-text categories cannot make two different moves look alike', () {
      expect(sig('a|b', 'c'), isNot(sig('a', 'b|c')));
      expect(sig('a', 'b'), isNot(sig('a', 'b', overdraw: true)));
      expect(sig('a', 'b'), isNot(sig('a', 'b', amount: 101)));
    });

    test('a move keeps its key through a timeout, a 5xx and a conflict, and loses it on success or a refusal', () async {
      final keys = MoveKeys();
      final s = sig('food', 'rent');
      final seen = <String>[];
      Future<void> go(Object? fail) => keys.run(s, (k) async {
        seen.add(k);
        if (fail != null) throw fail;
      });
      await expectLater(
        go(const ApiException(code: 'TIMEOUT', message: '')),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        go(err(500, 'INTERNAL_ERROR')),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        go(err(409, 'IDEMPOTENCY_CONFLICT')),
        throwsA(isA<ApiException>()),
      );
      expect(seen.toSet(), hasLength(1));
      expect(keys.pending, [s]);
      await expectLater(
        go(err(400, 'VALIDATION_ERROR')),
        throwsA(isA<ApiException>()),
      );
      expect(keys.pending, isEmpty, reason: 'a definite refusal ends it');
      await go(null);
      expect(keys.pending, isEmpty, reason: 'success ends it');
      expect(
        seen.last,
        isNot(seen.first),
        reason: 'the next move is a new write',
      );
    });

    test('the same move sent twice at once is one request, and its key is kept while it runs', () async {
      final keys = MoveKeys();
      final s = sig('food', 'rent');
      final gate = Completer<String>();
      var calls = 0;
      final first = keys.run(s, (k) {
        calls++;
        return gate.future;
      });
      final second = keys.run(s, (k) {
        calls++;
        return Future.value('second');
      });
      expect(keys.moving, isTrue);
      expect(keys.pending, [s], reason: 'the key is kept while its call runs');
      gate.complete('done');
      expect(await first, 'done');
      expect(
        await second,
        'done',
        reason: 'the second caller joined the first call',
      );
      expect(calls, 1);
      expect(keys.pending, isEmpty);
      expect(keys.moving, isFalse);
    });

    test(
      'a joined call that fails fails for both callers and keeps the key',
      () async {
        final keys = MoveKeys();
        final s = sig('food', 'rent');
        final gate = Completer<String>();
        final first = keys.run(s, (k) => gate.future);
        final second = keys.run(s, (k) => Future.value('x'));
        final both = Future.wait([
          expectLater(first, throwsA(isA<ApiException>())),
          expectLater(second, throwsA(isA<ApiException>())),
        ]);
        gate.completeError(const ApiException(code: 'NETWORK', message: ''));
        await both;
        expect(keys.pending, [s]);
      },
    );

    test(
      'a call that throws before its first await does not leave the lock held',
      () async {
        final keys = MoveKeys();
        await expectLater(
          keys.run(sig('a', 'b'), (k) => throw StateError('sync')),
          throwsA(isA<StateError>()),
        );
        expect(keys.moving, isFalse);
        expect(await keys.run(sig('a', 'c'), (k) async => 'ok'), 'ok');
      },
    );

    test('a move that was sent keeps its flag: pendingOverdraw finds it under either flag', () async {
      final keys = MoveKeys();
      bool? find(String from, int amount) => keys.pendingOverdraw(
        month: '2026-10',
        from: from,
        to: 'rent',
        amount: amount,
      );
      expect(find('food', 100), isNull);
      for (final (f, a, o) in [('food', 100, false), ('fuel', 200, true)]) {
        await expectLater(
          keys.run(
            MoveKeys.signature(
              month: '2026-10',
              from: f,
              to: 'rent',
              amount: a,
              overdraw: o,
            ),
            (k) async => throw const ApiException(code: 'NETWORK', message: ''),
          ),
          throwsA(isA<ApiException>()),
        );
      }
      expect(find('food', 100), isFalse);
      expect(find('fuel', 200), isTrue);
      expect(
        find('food', 101),
        isNull,
        reason: 'another amount is another move',
      );
      expect(find('a|b', 100), isNull);
    });

    test('only one move is in flight at a time', () async {
      final keys = MoveKeys();
      final gate = Completer<String>();
      final first = keys.run(sig('food', 'rent'), (k) => gate.future);
      await expectLater(
        keys.run(sig('food', 'fuel'), (k) async => 'x'),
        throwsA(isA<MoveInFlight>()),
      );
      gate.complete('ok');
      await first;
      expect(await keys.run(sig('food', 'fuel'), (k) async => 'y'), 'y');
    });
  });

  group('screen', () {
    /// A server that answers from [plans] by month and records everything.
    (_Recorder, Widget) build({
      Brightness brightness = Brightness.light,
      double scale = 1,
      bool hidden = false,
      (int, Object?) Function(RequestOptions)? respond,
      Map<String, Object?>? plan,
    }) {
      final adapter = _Recorder(
        respond ??
            (o) => (
              200,
              ok(
                plan ??
                    planJson(
                      month: o.uri.queryParameters['month'] ?? '2026-10',
                    ),
              ),
            ),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      return (
        adapter,
        harness(
          screen: const EnvelopesScreen(),
          brightness: brightness,
          textScale: scale,
          native: FakeNative(),
          extra: [
            envelopesApiProvider.overrideWithValue(
              EnvelopesApi(ReviewApi(auth: _Auth(), dio: dio)),
            ),
            balanceHiddenProvider.overrideWith(() => _Hidden(hidden)),
          ],
        ),
      );
    }

    Future<_Recorder> show(
      WidgetTester tester, {
      Map<String, Object?>? plan,
      (int, Object?) Function(RequestOptions)? respond,
      Brightness brightness = Brightness.light,
      double scale = 1,
      bool hidden = false,
    }) async {
      usePhone(tester, logical: const Size(360, 1400));
      final (rec, w) = build(
        plan: plan,
        respond: respond,
        brightness: brightness,
        scale: scale,
        hidden: hidden,
      );
      await tester.pumpWidget(w);
      await tester.pumpAndSettle();
      return rec;
    }

    testWidgets(
      'shows unassigned, income, assigned and each envelope with words for its state',
      (tester) async {
        await show(tester);
        expect(find.text('Unassigned'), findsOneWidget);
        expect(find.text('₹10,000.00'), findsWidgets);
        expect(find.text('Income'), findsOneWidget);
        expect(find.text('₹50,000.00'), findsOneWidget);
        expect(find.text('Assigned'), findsOneWidget);
        expect(find.text('Food'), findsOneWidget);
        expect(find.text('₹11,000.00 left'), findsOneWidget);
        expect(find.text('₹4,000.00 spent'), findsOneWidget);
        expect(find.text('Still to give a job.'), findsOneWidget);
      },
    );

    testWidgets('all income assigned says every rupee has a job', (
      tester,
    ) async {
      await show(tester, plan: planJson(income: 4000000));
      expect(find.text('Every rupee has a job.'), findsOneWidget);
    });

    testWidgets('over-assigned says so in words and shows the excess', (
      tester,
    ) async {
      await show(tester, plan: planJson(income: 1000000));
      expect(find.text('Over-assigned'), findsOneWidget);
      expect(find.text('₹30,000.00'), findsWidgets);
      expect(
        find.textContaining('Take it back from an envelope'),
        findsOneWidget,
      );
    });

    testWidgets('an overspent envelope is listed first and says by how much', (
      tester,
    ) async {
      await show(
        tester,
        plan: planJson(
          envelopes: [
            envelope('food', 1000000, 200000),
            envelope('rent', 1000000, 1200000),
          ],
        ),
      );
      expect(find.text('Overspent by ₹2,000.00'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Rent')).dy,
        lessThan(tester.getTopLeft(find.text('Food')).dy),
      );
    });

    testWidgets('hide balances masks every amount', (tester) async {
      await show(
        tester,
        hidden: true,
        plan: planJson(
          moves: [
            {
              'from': 'food',
              'to': 'rent',
              'amount': 1000,
              'at': '2026-10-03T10:00:00.000Z',
            },
          ],
        ),
      );
      expect(find.textContaining('₹'), findsNothing);
      expect(find.textContaining('••••'), findsWidgets);
    });

    testWidgets(
      'an empty month with a previous one offers to copy it, and copying sends one POST',
      (tester) async {
        final rec = await show(
          tester,
          respond: (o) =>
              (200, ok(planJson(income: 0, envelopes: [], hasPrevious: true))),
        );
        expect(find.text('No envelopes yet'), findsOneWidget);
        expect(find.text('Copy from September'), findsOneWidget);
        await tester.tap(find.text('Copy from September'));
        await tester.pumpAndSettle();
        final copy = rec.calls.where((c) => c.method == 'POST').single;
        expect(copy.uri.path, '/api/integrations/envelopes/copy');
        // The copy goes to the month the screen is on, which starts as the current one.
        final now = DateTime.now();
        expect(copy.data, {'month': '${now.year}-${now.month.toString().padLeft(2, '0')}'});
        expect(copy.headers['Idempotency-Key'], isNotEmpty);
      },
    );

    testWidgets('no previous month means no copy button', (tester) async {
      await show(
        tester,
        respond: (o) =>
            (200, ok(planJson(income: 0, envelopes: [], hasPrevious: false))),
      );
      expect(find.textContaining('Copy from'), findsNothing);
      expect(find.text('Add an envelope'), findsOneWidget);
    });

    testWidgets('a failed copy says why in words', (tester) async {
      await show(
        tester,
        respond: (o) => o.method == 'POST'
            ? (404, fail(404, 'NOT_FOUND', 'NOTHING_TO_COPY'))
            : (200, ok(planJson(income: 0, envelopes: [], hasPrevious: true))),
      );
      await tester.tap(find.text('Copy from September'));
      await tester.pumpAndSettle();
      expect(
        find.text('The month before has no envelopes to copy.'),
        findsOneWidget,
      );
    });

    testWidgets('a suggestion becomes an envelope at its budget limit', (
      tester,
    ) async {
      final rec = await show(
        tester,
        plan: planJson(
          suggested: [
            {'category': 'fuel', 'limitAmount': 300000},
          ],
        ),
      );
      expect(find.text('From your budgets'), findsOneWidget);
      await tester.ensureVisible(find.text('Fuel'));
      await tester.tap(find.text('Fuel'));
      await tester.pumpAndSettle();
      final put = rec.calls.firstWhere((c) => c.method == 'PUT');
      expect(put.data, {
        'month': monthKey(DateTime(DateTime.now().year, DateTime.now().month)),
        'assign': [
          {'category': 'fuel', 'assigned': 300000},
        ],
      });
    });

    testWidgets('mode off explains envelopes and turns them on', (
      tester,
    ) async {
      final rec = await show(
        tester,
        respond: (o) => (
          200,
          ok(o.method == 'PUT' ? {'enabled': true} : {'enabled': false}),
        ),
      );
      expect(find.textContaining('Give every rupee a job'), findsWidgets);
      expect(find.text('Turn on envelopes'), findsOneWidget);
      expect(find.byTooltip('Add envelope'), findsNothing);
      await tester.tap(find.text('Turn on envelopes'));
      await tester.pumpAndSettle();
      final put = rec.calls.singleWhere((c) => c.method == 'PUT');
      expect(put.uri.path, '/api/integrations/envelopes/settings');
      expect(put.data, {'enabled': true});
    });

    testWidgets('an old server gets a plain "update the server" message', (
      tester,
    ) async {
      await show(tester, respond: (_) => (404, null));
      expect(find.text('Update the server'), findsOneWidget);
    });

    testWidgets('a failed load says why and offers Try again', (tester) async {
      await show(tester, respond: (_) => (500, null));
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('the month picker asks the server for the month it moved to', (
      tester,
    ) async {
      final rec = await show(tester);
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
      final now = DateTime.now();
      expect(
        rec.calls.last.uri.queryParameters['month'],
        monthKey(DateTime(now.year, now.month + 1)),
      );
    });

    testWidgets('the month is a sideways swipe away', (tester) async {
      final rec = await show(tester);
      await tester.fling(find.text('Unassigned'), const Offset(-300, 0), 1500);
      await tester.pumpAndSettle();
      final now = DateTime.now();
      expect(
        rec.calls.last.uri.queryParameters['month'],
        monthKey(DateTime(now.year, now.month + 1)),
      );
    });

    testWidgets(
      'a copy that got no answer, retried, is told the month is not empty and has envelopes: it was copied',
      (tester) async {
        var posts = 0;
        final rec = await show(
          tester,
          respond: (o) {
            if (o.method == 'POST') {
              if (posts++ == 0) {
                throw DioException(
                  requestOptions: o,
                  type: DioExceptionType.connectionError,
                );
              }
              return (409, fail(409, 'CONFLICT', 'PLAN_NOT_EMPTY'));
            }
            // The month is filled once the copy has gone through.
            return (
              200,
              ok(
                posts >= 2
                    ? planJson(hasPrevious: true)
                    : planJson(income: 0, envelopes: [], hasPrevious: true),
              ),
            );
          },
        );
        await tester.tap(find.text('Copy from September'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining("Couldn't reach the server"),
          findsOneWidget,
        );
        await tester.tap(find.text('Copy from September'));
        await tester.pumpAndSettle();
        expect(find.text('Copied from September'), findsOneWidget);
        expect(
          find.text('This month already has envelopes, so nothing was copied.'),
          findsNothing,
        );
        expect(rec.calls.where((c) => c.method == 'POST'), hasLength(2));
      },
    );

    testWidgets(
      'a month filled by another device does not show a false Copied',
      (tester) async {
        var posts = 0;
        await show(
          tester,
          respond: (o) {
            if (o.method == 'POST') {
              if (posts++ == 0) {
                throw DioException(
                  requestOptions: o,
                  type: DioExceptionType.connectionError,
                );
              }
              return (409, fail(409, 'CONFLICT', 'PLAN_NOT_EMPTY'));
            }
            // The plan still reads as empty: nothing of ours is in it.
            return (
              200,
              ok(planJson(income: 0, envelopes: [], hasPrevious: true)),
            );
          },
        );
        await tester.tap(find.text('Copy from September'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Copy from September'));
        await tester.pumpAndSettle();
        expect(find.text('Copied from September'), findsNothing);
        expect(
          find.text('This month already has envelopes, so nothing was copied.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'PLAN_NOT_EMPTY with no earlier uncertain copy is still the plain message',
      (tester) async {
        await show(
          tester,
          respond: (o) => o.method == 'POST'
              ? (409, fail(409, 'CONFLICT', 'PLAN_NOT_EMPTY'))
              : (
                  200,
                  ok(planJson(income: 0, envelopes: [], hasPrevious: true)),
                ),
        );
        await tester.tap(find.text('Copy from September'));
        await tester.pumpAndSettle();
        expect(
          find.text('This month already has envelopes, so nothing was copied.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'a partial answer to a write is never shown: the plan is fetched again',
      (tester) async {
        var gets = 0;
        final rec = await show(
          tester,
          respond: (o) {
            if (o.method == 'POST') {
              return (
                200,
                ok({
                  'enabled': true,
                  'month': '2026-10',
                  'currency': '',
                  'partial': true,
                }),
              );
            }
            gets++;
            return (
              200,
              ok(planJson(income: 0, envelopes: [], hasPrevious: true)),
            );
          },
        );
        expect(gets, 1);
        await tester.tap(find.text('Copy from September'));
        await tester.pumpAndSettle();
        expect(rec.calls.where((c) => c.method == 'POST'), hasLength(1));
        expect(gets, 2, reason: 'the plan was read again');
        expect(find.text('No envelopes yet'), findsOneWidget);
      },
    );

    testWidgets(
      'the 60 envelope cap disables Add and the suggestions, with words',
      (tester) async {
        await show(
          tester,
          plan: planJson(
            envelopes: [for (var i = 0; i < 60; i++) envelope('c$i', 100, 0)],
            suggested: [
              {'category': 'fuel', 'limitAmount': 300000},
            ],
          ),
        );
        expect(
          find.byTooltip('A month can have 60 envelopes at most'),
          findsOneWidget,
        );
        final add = tester.widget<RoundIconButton>(
          find.byWidgetPredicate(
            (w) =>
                w is RoundIconButton &&
                w.tooltip == 'A month can have 60 envelopes at most',
          ),
        );
        expect(add.onPressed, isNull);
        expect(
          find.text('A month can have 60 envelopes at most.'),
          findsOneWidget,
          reason: 'the suggestions say why they are off',
        );
      },
    );

    testWidgets(
      'a currency that is not two-decimal is not shown as wrong figures',
      (tester) async {
        await show(
          tester,
          plan: {...planJson(), 'currency': 'KWD', 'exponent': 3},
        );
        expect(find.text("Can't show envelopes"), findsOneWidget);
        expect(find.textContaining('two decimals'), findsOneWidget);
        expect(find.text('Unassigned'), findsNothing);
      },
    );

    testWidgets('a load failure uses the envelope words', (tester) async {
      await show(
        tester,
        respond: (_) => (409, fail(409, 'CONFLICT', 'ENVELOPES_DISABLED')),
      );
      expect(
        find.text('Envelopes are switched off. Turn them on first.'),
        findsOneWidget,
      );
    });

    for (final (brightness, scale) in variants) {
      testWidgets('fits at ${scale}x text in ${brightness.name}', (
        tester,
      ) async {
        usePhone(tester);
        final (_, w) = build(
          brightness: brightness,
          scale: scale,
          plan: planJson(
            envelopes: [
              envelope('food', 1000000, 1200000),
              envelope('transport_and_commuting_costs', 1000000, 200000),
            ],
            suggested: [
              {'category': 'fuel', 'limitAmount': 300000},
            ],
            moves: [
              {
                'from': 'food',
                'to': 'transport_and_commuting_costs',
                'amount': 1000,
                'at': '2026-10-03T10:00:00.000Z',
              },
            ],
          ),
        );
        await tester.pumpWidget(w);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, -3000),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets('off state fits at ${scale}x text in ${brightness.name}', (
        tester,
      ) async {
        usePhone(tester);
        final (_, w) = build(
          brightness: brightness,
          scale: scale,
          plan: {'enabled': false},
        );
        await tester.pumpWidget(w);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('sheets', () {
    Future<_Recorder> open(
      WidgetTester tester,
      Future<Object?> Function(BuildContext) opener, {
      (int, Object?) Function(RequestOptions)? respond,
      double scale = 1,
      Brightness brightness = Brightness.light,
      bool hidden = false,
      List<Override> extra = const [],
    }) async {
      usePhone(tester, logical: const Size(360, 900));
      final adapter = _Recorder(respond ?? (_) => (200, ok(planJson())));
      final dio = Dio()..httpClientAdapter = adapter;
      await tester.pumpWidget(
        harness(
          screen: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => opener(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
          brightness: brightness,
          textScale: scale,
          native: FakeNative(),
          extra: [
            envelopesApiProvider.overrideWithValue(
              EnvelopesApi(ReviewApi(auth: _Auth(), dio: dio)),
            ),
            balanceHiddenProvider.overrideWith(() => _Hidden(hidden)),
            ...extra,
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return adapter;
    }

    final plan = EnvelopePlan.fromJson(planJson());

    testWidgets(
      'a new envelope needs a category and an amount, and says what is wrong',
      (tester) async {
        await open(tester, (c) => showEnvelopeSheet(c, plan: plan));
        await tester.tap(find.text('Add envelope'));
        await tester.pumpAndSettle();
        expect(find.text('Pick or type a category'), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextField, 'Category'),
          'food',
        );
        await tester.tap(find.text('Add envelope'));
        await tester.pumpAndSettle();
        expect(
          find.text('There is already a food envelope this month'),
          findsOneWidget,
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Category'),
          'Gym',
        );
        await tester.tap(find.text('Add envelope'));
        await tester.pumpAndSettle();
        expect(find.text('Enter an amount, like 5000'), findsOneWidget);
      },
    );

    testWidgets('saving sends one assign with the typed amount', (
      tester,
    ) async {
      final rec = await open(tester, (c) => showEnvelopeSheet(c, plan: plan));
      await tester.enterText(find.widgetWithText(TextField, 'Category'), 'Gym');
      await tester.enterText(
        find.byKey(const ValueKey('envelope-amount')),
        '1,250.50',
      );
      await tester.tap(find.text('Add envelope'));
      await finishSave(tester);
      final put = rec.calls.single;
      expect(put.method, 'PUT');
      expect(put.data, {
        'month': '2026-10',
        'assign': [
          {'category': 'Gym', 'assigned': 125050},
        ],
      });
      expect(find.text('open'), findsOneWidget, reason: 'the sheet closed');
    });

    testWidgets('categories that are envelopes already are not offered', (
      tester,
    ) async {
      await open(tester, (c) => showEnvelopeSheet(c, plan: plan));
      expect(find.widgetWithText(ChoicePill, 'Food'), findsNothing);
      expect(find.widgetWithText(ChoicePill, 'Groceries'), findsOneWidget);
    });

    testWidgets('editing can set an envelope to zero', (tester) async {
      final rec = await open(
        tester,
        (c) =>
            showEnvelopeSheet(c, plan: plan, envelope: plan.envelope('food')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('envelope-amount')),
        '0',
      );
      await tester.tap(find.text('Save'));
      await finishSave(tester);
      expect(rec.calls.single.data, {
        'month': '2026-10',
        'assign': [
          {'category': 'food', 'assigned': 0},
        ],
      });
    });

    testWidgets('remove sends remove', (tester) async {
      final rec = await open(
        tester,
        (c) =>
            showEnvelopeSheet(c, plan: plan, envelope: plan.envelope('food')),
      );
      await tester.tap(find.text('Remove envelope'));
      await finishSave(tester);
      expect(rec.calls.single.data, {
        'month': '2026-10',
        'remove': ['food'],
      });
    });

    testWidgets('a server refusal shows in words and keeps the sheet open', (
      tester,
    ) async {
      await open(
        tester,
        (c) =>
            showEnvelopeSheet(c, plan: plan, envelope: plan.envelope('food')),
        respond: (_) => (400, fail(400, 'VALIDATION_ERROR', 'TOO_MANY')),
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        find.text('A month can have 60 envelopes at most.'),
        findsOneWidget,
      );
      expect(find.text('Save'), findsOneWidget);
    });

    testWidgets('a currency that is not two-decimal gets a plain message', (
      tester,
    ) async {
      await open(
        tester,
        (c) => showIncomeSheet(c, plan: plan),
        respond: (_) => (
          400,
          fail(
            400,
            'BASE_CURRENCY_ONLY_TWO_DECIMALS',
            'BASE_CURRENCY_ONLY_TWO_DECIMALS',
          ),
        ),
      );
      await tester.enterText(
        find.byKey(const ValueKey('income-amount')),
        '100',
      );
      await tester.tap(find.text('Save income'));
      await tester.pumpAndSettle();
      expect(find.textContaining('two decimals'), findsOneWidget);
    });

    testWidgets('income saves with the typed amount', (tester) async {
      final rec = await open(tester, (c) => showIncomeSheet(c, plan: plan));
      await tester.enterText(
        find.byKey(const ValueKey('income-amount')),
        '60000',
      );
      await tester.tap(find.text('Save income'));
      await finishSave(tester);
      expect(rec.calls.single.data, {'month': '2026-10', 'income': 6000000});
    });

    testWidgets('move needs both ends and an amount the source holds', (
      tester,
    ) async {
      await open(tester, (c) => showMoveSheet(c, plan: plan, from: 'food'));
      await tester.tap(find.text('Move').last);
      await tester.pumpAndSettle();
      expect(find.text('Pick the envelope to give it to'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoicePill, 'Rent').last);
      await tester.pump();
      await tester.tap(find.text('Move').last);
      await tester.pumpAndSettle();
      expect(find.text('Enter an amount greater than 0'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('move-amount')),
        '99999',
      );
      await tester.tap(find.text('Move').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('is in Food'), findsOneWidget);
    });

    testWidgets('moving within what is left sends no overdraw flag', (
      tester,
    ) async {
      final rec = await open(
        tester,
        (c) => showMoveSheet(c, plan: plan, from: 'food'),
      );
      await tester.tap(find.widgetWithText(ChoicePill, 'Rent').last);
      await tester.enterText(find.byKey(const ValueKey('move-amount')), '1000');
      await tester.tap(find.text('Move').last);
      await finishSave(tester);
      expect(rec.calls.single.uri.path, '/api/integrations/envelopes/move');
      expect(rec.calls.single.data, {
        'month': '2026-10',
        'from': 'food',
        'to': 'rent',
        'amount': 100000,
      });
    });

    testWidgets(
      'moving more than is left asks first, and only then overdraws',
      (tester) async {
        final rec = await open(
          tester,
          (c) => showMoveSheet(c, plan: plan, from: 'food'),
        );
        await tester.tap(find.widgetWithText(ChoicePill, 'Rent').last);
        // Food holds 15,000, 11,000 of it unspent: 12,000 overdraws.
        await tester.enterText(
          find.byKey(const ValueKey('move-amount')),
          '12000',
        );
        await tester.tap(find.text('Move').last);
        await tester.pumpAndSettle();
        expect(find.text('Move anyway?'), findsOneWidget);
        expect(rec.calls, isEmpty, reason: 'nothing is sent before the answer');
        await tester.tap(find.text('Cancel').last);
        await tester.pumpAndSettle();
        expect(rec.calls, isEmpty);
        await tester.tap(find.text('Move').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Move anyway'));
        await finishSave(tester);
        expect(rec.calls.single.data, containsPair('allowOverdraw', true));
      },
    );

    testWidgets(
      'a server that says INSUFFICIENT gets one retry after the person agrees',
      (tester) async {
        var n = 0;
        final rec = await open(
          tester,
          (c) => showMoveSheet(c, plan: plan, from: 'food'),
          respond: (o) => n++ == 0
              ? (400, fail(400, 'VALIDATION_ERROR', 'INSUFFICIENT'))
              : (200, ok(planJson())),
        );
        await tester.tap(find.widgetWithText(ChoicePill, 'Rent').last);
        await tester.enterText(
          find.byKey(const ValueKey('move-amount')),
          '1000',
        );
        await tester.tap(find.text('Move').last);
        // The button spins while the question is open, so pumpAndSettle would never settle.
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Move anyway?'), findsOneWidget);
        await tester.tap(find.text('Move anyway'));
        await finishSave(tester);
        expect(rec.calls, hasLength(2));
        expect(rec.calls.first.data, isNot(contains('allowOverdraw')));
        expect(rec.calls.last.data, containsPair('allowOverdraw', true));
        expect(
          rec.calls.last.headers['Idempotency-Key'],
          isNot(rec.calls.first.headers['Idempotency-Key']),
        );
      },
    );

    testWidgets(
      'hidden balances stay dots in the move sheet and its question',
      (tester) async {
        await open(
          tester,
          (c) => showMoveSheet(c, plan: plan, from: 'food'),
          hidden: true,
        );
        expect(find.textContaining(RegExp(r'₹\d')), findsNothing);
        await tester.tap(find.widgetWithText(ChoicePill, 'Rent').last);
        await tester.enterText(
          find.byKey(const ValueKey('move-amount')),
          '12000',
        );
        await tester.tap(find.text('Move').last);
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Move anyway?'), findsOneWidget);
        expect(
          find.textContaining(RegExp(r'₹\d')),
          findsNothing,
          reason: 'the question has no figures when hidden',
        );
      },
    );

    testWidgets('settings explain the mode and flip the switch', (
      tester,
    ) async {
      final rec = await open(
        tester,
        (c) => showEnvelopeSettingsSheet(c, enabled: true),
        respond: (o) => (200, ok({'enabled': false})),
      );
      expect(find.textContaining('zero-based budgeting'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(rec.calls.single.data, {'enabled': false});
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    });

    testWidgets('settings put the switch back when the server fails', (
      tester,
    ) async {
      await open(
        tester,
        (c) => showEnvelopeSettingsSheet(c, enabled: true),
        respond: (_) => (500, null),
      );
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      expect(find.textContaining('server had a problem'), findsOneWidget);
    });

    DioException dropped(RequestOptions o) =>
        DioException(requestOptions: o, type: DioExceptionType.connectionError);

    testWidgets('a typed category keeps its case: the server only trims', (
      tester,
    ) async {
      final rec = await open(tester, (c) => showEnvelopeSheet(c, plan: plan));
      await tester.enterText(
        find.widgetWithText(TextField, 'Category'),
        '  Dining Out ',
      );
      await tester.enterText(
        find.byKey(const ValueKey('envelope-amount')),
        '500',
      );
      await tester.tap(find.text('Add envelope'));
      await finishSave(tester);
      expect(rec.calls.single.data, {
        'month': '2026-10',
        'assign': [
          {'category': 'Dining Out', 'assigned': 50000},
        ],
      });
    });

    testWidgets(
      'a validation error from the server (no errorCode) is shown plainly and ends the key',
      (tester) async {
        var n = 0;
        final rec = await open(
          tester,
          (c) => showIncomeSheet(c, plan: plan),
          respond: (o) => n++ == 0
              ? (
                  400,
                  {
                    'success': false,
                    'error': {
                      'code': 'VALIDATION_ERROR',
                      'message': 'Invalid body',
                      'details': {
                        'formErrors': [],
                        'fieldErrors': {
                          'income': ['Too big'],
                        },
                      },
                    },
                    'requestId': 'r',
                  },
                )
              : (200, ok(planJson())),
        );
        await tester.enterText(
          find.byKey(const ValueKey('income-amount')),
          '100',
        );
        await tester.tap(find.text('Save income'));
        await tester.pumpAndSettle();
        expect(find.textContaining("didn't go through"), findsOneWidget);
        await tester.tap(find.text('Save income'));
        await finishSave(tester);
        expect(
          rec.calls[0].headers['Idempotency-Key'],
          isNot(rec.calls[1].headers['Idempotency-Key']),
        );
      },
    );

    testWidgets(
      'a value-setting save sends a fresh key every time, even after a dropped connection',
      (tester) async {
        var n = 0;
        final rec = await open(
          tester,
          (c) => showIncomeSheet(c, plan: plan),
          respond: (o) {
            if (n++ == 0) {
              throw dropped(o);
            }
            return (200, ok(planJson()));
          },
        );
        await tester.enterText(
          find.byKey(const ValueKey('income-amount')),
          '100',
        );
        await tester.tap(find.text('Save income'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save income'));
        await finishSave(tester);
        expect(rec.calls, hasLength(2));
        expect(
          rec.calls[0].headers['Idempotency-Key'],
          isNot(rec.calls[1].headers['Idempotency-Key']),
        );
      },
    );

    testWidgets(
      'a move retried after a dropped connection reuses its key, also from a sheet opened again',
      (tester) async {
        var n = 0;
        final rec = await open(
          tester,
          (c) => showMoveSheet(c, plan: plan, from: 'food'),
          respond: (o) {
            if (n++ == 0) {
              throw dropped(o);
            }
            return (200, ok(planJson()));
          },
        );
        await tester.tap(find.widgetWithText(ChoicePill, 'Rent').last);
        await tester.enterText(
          find.byKey(const ValueKey('move-amount')),
          '1000',
        );
        await tester.tap(find.text('Move').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ChoicePill, 'Rent').last);
        await tester.enterText(
          find.byKey(const ValueKey('move-amount')),
          '1000',
        );
        await tester.tap(find.text('Move').last);
        await finishSave(tester);
        expect(rec.calls, hasLength(2));
        expect(
          rec.calls[0].headers['Idempotency-Key'],
          rec.calls[1].headers['Idempotency-Key'],
        );
      },
    );

    testWidgets(
      'while a move is being sent the sheet cannot be closed or saved again',
      (tester) async {
        final gate = Completer<void>();
        final rec = await open(
          tester,
          (c) => showMoveSheet(c, plan: plan, from: 'food'),
        );
        rec.hold = gate.future;
        await tester.tap(find.widgetWithText(ChoicePill, 'Rent').last);
        await tester.enterText(
          find.byKey(const ValueKey('move-amount')),
          '1000',
        );
        await tester.tap(find.text('Move').last);
        await tester.pump(const Duration(milliseconds: 100));
        // Back (and the scrim, which asks the same way) does nothing while the request runs.
        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Move money'), findsOneWidget);
        final cancel = tester.widget<SheetAction>(
          find.widgetWithText(SheetAction, 'Cancel'),
        );
        expect(cancel.onPressed, isNull);
        await tester.tap(find.byType(ProgressButton), warnIfMissed: false);
        await tester.pump();
        expect(rec.calls, hasLength(1), reason: 'no second request');
        gate.complete();
        await finishSave(tester);
        expect(find.text('Move money'), findsNothing);
      },
    );

    testWidgets(
      'a 2xx the app cannot read still settles the move: the key is gone and the sheet closes',
      (tester) async {
        final rec = await open(
          tester,
          (c) => showMoveSheet(c, plan: plan, from: 'food'),
          respond: (_) => (200, ok('garbage')),
        );
        final keys = ProviderScope.containerOf(
          tester.element(find.text('Move money')),
        ).read(moveKeysProvider);
        await tester.tap(find.widgetWithText(ChoicePill, 'Rent').last);
        await tester.enterText(
          find.byKey(const ValueKey('move-amount')),
          '1000',
        );
        await tester.tap(find.text('Move').last);
        await finishSave(tester);
        expect(rec.calls, hasLength(1));
        expect(keys.pending, isEmpty);
        expect(find.text('Move money'), findsNothing);
      },
    );

    /// Opens the move sheet from the plan [current] says, so a test can change what the next sheet is built from.
    Future<_Recorder> moveOpener(
      WidgetTester tester,
      EnvelopePlan Function() current,
      (int, Object?) Function(RequestOptions) respond,
    ) => open(
      tester,
      (c) => showMoveSheet(c, plan: current(), from: 'food'),
      respond: respond,
    );

    Future<void> tapMove(WidgetTester tester, {String amount = '1000'}) async {
      await tester.tap(find.widgetWithText(ChoicePill, 'Rent').last);
      await tester.enterText(find.byKey(const ValueKey('move-amount')), amount);
      await tester.tap(find.text('Move').last);
    }

    testWidgets(
      'an uncertain move says so, offers only Check the plan (which closes the sheet), and never Start over',
      (tester) async {
        final rec = await open(
          tester,
          (c) => showMoveSheet(c, plan: plan, from: 'food'),
          respond: (o) =>
              (409, fail(409, 'IDEMPOTENCY_CONFLICT', 'WRITE_UNCERTAIN')),
        );
        await tapMove(tester);
        await tester.pumpAndSettle();
        expect(
          find.text(
            'This move may already have gone through. Check Recent moves on the Envelopes screen. If it is listed, you are done.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('Start over'), findsNothing);
        // The Move button is off: the same move is not sent again from this sheet.
        final move = tester.widget<ProgressButton>(find.byType(ProgressButton));
        expect(move.onPressed, isNull);
        await tester.tap(find.byType(ProgressButton), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(rec.calls, hasLength(1));
        // Changing the move makes it a different move: the button is back.
        await tester.enterText(
          find.byKey(const ValueKey('move-amount')),
          '2000',
        );
        await tester.pump();
        expect(
          tester.widget<ProgressButton>(find.byType(ProgressButton)).onPressed,
          isNotNull,
        );
        await tester.enterText(
          find.byKey(const ValueKey('move-amount')),
          '1000',
        );
        await tester.tap(find.text('Move').last);
        await tester.pumpAndSettle();
        expect(find.text('Check the plan'), findsOneWidget);
        await tester.tap(find.text('Check the plan'));
        await tester.pumpAndSettle();
        expect(
          find.text('Move money'),
          findsNothing,
          reason: 'Check the plan closes the sheet',
        );
      },
    );

    for (final (name, make) in <(String, Object Function(RequestOptions))>[
      (
        'a dropped connection',
        (o) => DioException(
          requestOptions: o,
          type: DioExceptionType.connectionError,
        ),
      ),
    ]) {
      testWidgets('$name is uncertain too, in the same words', (tester) async {
        await moveOpener(tester, () => plan, (o) => throw make(o));
        await tapMove(tester);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('may already have gone through'),
          findsOneWidget,
        );
      });
    }

    testWidgets('a 5xx is uncertain, a plain refusal is not', (tester) async {
      await moveOpener(tester, () => plan, (_) => (500, null));
      await tapMove(tester);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('may already have gone through'),
        findsOneWidget,
      );
    });

    testWidgets('a definite refusal does not say the move may have happened', (
      tester,
    ) async {
      await moveOpener(
        tester,
        () => plan,
        (_) => (404, fail(404, 'NOT_FOUND', 'ENVELOPE_NOT_FOUND')),
      );
      await tapMove(tester);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('may already have gone through'),
        findsNothing,
      );
      expect(find.text('Check the plan'), findsNothing);
    });

    testWidgets(
      'an overdraw move that timed out is resent with overdraw and its key, even when the new plan has enough left',
      (tester) async {
        var current = plan;
        var n = 0;
        final rec = await moveOpener(tester, () => current, (o) {
          if (n++ == 0) {
            throw dropped(o);
          }
          return (200, ok(planJson()));
        });
        // Food: 15,000 set aside, 4,000 spent, so 11,000 left: 12,000 overdraws, and the person says move anyway.
        await tapMove(tester, amount: '12000');
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('Move anyway'));
        await tester.pumpAndSettle();
        expect(rec.calls.single.data, containsPair('allowOverdraw', true));
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        // The plan changed meanwhile: Food now has everything left, so a new move would not overdraw.
        current = EnvelopePlan.fromJson(
          planJson(
            envelopes: [
              envelope('food', 1500000, 0),
              envelope('rent', 2500000, 2500000),
            ],
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tapMove(tester, amount: '12000');
        await finishSave(tester);
        expect(
          find.text('Move anyway?'),
          findsNothing,
          reason: 'no new question: the move was already confirmed',
        );
        expect(rec.calls, hasLength(2));
        expect(rec.calls[1].data, containsPair('allowOverdraw', true));
        expect(
          rec.calls[1].headers['Idempotency-Key'],
          rec.calls[0].headers['Idempotency-Key'],
        );
      },
    );

    testWidgets(
      'a plain move that timed out is resent plain with its key, even when the new plan has less left',
      (tester) async {
        var current = plan;
        var n = 0;
        final rec = await moveOpener(tester, () => current, (o) {
          if (n++ == 0) {
            throw dropped(o);
          }
          return (200, ok(planJson()));
        });
        await tapMove(tester, amount: '5000');
        await tester.pumpAndSettle();
        expect(rec.calls.single.data, isNot(contains('allowOverdraw')));
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        // Spending landed meanwhile: only 1,000 is left in Food, so 5,000 would now be an overdraw question.
        current = EnvelopePlan.fromJson(
          planJson(
            envelopes: [
              envelope('food', 1500000, 1400000),
              envelope('rent', 2500000, 2500000),
            ],
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tapMove(tester, amount: '5000');
        await finishSave(tester);
        expect(find.text('Move anyway?'), findsNothing);
        expect(rec.calls, hasLength(2));
        expect(rec.calls[1].data, isNot(contains('allowOverdraw')));
        expect(
          rec.calls[1].headers['Idempotency-Key'],
          rec.calls[0].headers['Idempotency-Key'],
        );
      },
    );

    testWidgets(
      'the overdraw retry after INSUFFICIENT keeps its own key, and a reopened sheet goes straight to it',
      (tester) async {
        var n = 0;
        final rec = await moveOpener(tester, () => plan, (o) {
          n++;
          // 1: the plain move is refused (its key ends), 2: the overdraw retry is lost on the wire, 3: the retry again.
          if (n == 1) {
            return (400, fail(400, 'VALIDATION_ERROR', 'INSUFFICIENT'));
          }
          if (n == 2) {
            throw dropped(o);
          }
          return (200, ok(planJson()));
        });
        await tapMove(tester);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('Move anyway'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('may already have gone through'),
          findsOneWidget,
        );
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tapMove(tester);
        await finishSave(tester);
        expect(
          find.text('Move anyway?'),
          findsNothing,
          reason: 'the overdraw is already settled on',
        );
        final keys = [for (final c in rec.calls) c.headers['Idempotency-Key']];
        expect(keys, hasLength(3));
        expect(
          keys[2],
          keys[1],
          reason: 'the overdraw write keeps its key until it settles',
        );
        expect(keys[0], isNot(keys[1]));
        expect(rec.calls[1].data, containsPair('allowOverdraw', true));
        expect(rec.calls[2].data, containsPair('allowOverdraw', true));
      },
    );

    testWidgets('an envelope that is gone loads the plan again', (
      tester,
    ) async {
      var loads = 0;
      await open(
        tester,
        (c) =>
            showEnvelopeSheet(c, plan: plan, envelope: plan.envelope('food')),
        respond: (_) => (404, fail(404, 'NOT_FOUND', 'ENVELOPE_NOT_FOUND')),
        extra: [
          envelopesProvider.overrideWith((ref, month) async {
            loads++;
            return EnvelopePlan.fromJson(planJson());
          }),
        ],
      );
      final c = ProviderScope.containerOf(tester.element(find.text('Save')));
      c.listen(envelopesProvider('2026-10'), (_, _) {});
      await tester.pump();
      final before = loads;
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('That envelope is gone. Refreshing.'), findsOneWidget);
      expect(loads, before + 1);
    });

    testWidgets('a full month (60 envelopes) refuses another in words', (
      tester,
    ) async {
      final full = EnvelopePlan.fromJson(
        planJson(
          envelopes: [for (var i = 0; i < 60; i++) envelope('c$i', 100, 0)],
        ),
      );
      final rec = await open(tester, (c) => showEnvelopeSheet(c, plan: full));
      await tester.enterText(
        find.widgetWithText(TextField, 'Category'),
        'Extra',
      );
      await tester.enterText(
        find.byKey(const ValueKey('envelope-amount')),
        '5',
      );
      await tester.tap(find.text('Add envelope'));
      await tester.pumpAndSettle();
      expect(
        find.text('A month can have 60 envelopes at most.'),
        findsOneWidget,
      );
      expect(rec.calls, isEmpty);
    });

    for (final (brightness, scale) in variants) {
      testWidgets(
        'the move sheet fits at ${scale}x text in ${brightness.name}',
        (tester) async {
          await open(
            tester,
            (c) => showMoveSheet(c, plan: plan, from: 'food'),
            scale: scale,
            brightness: brightness,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('wiring', () {
    test('realtime refreshes the open month on the envelopes event and on spending, not for an unopened screen', () async {
      var fetches = 0;
      final c = ProviderContainer(
        overrides: [
          envelopesProvider.overrideWith((ref, month) async {
            fetches++;
            return EnvelopePlan.fromJson(planJson(month: month));
          }),
        ],
      );
      addTearDown(c.dispose);
      final d = RealtimeDispatcher(
        c.read(_ref),
        debounce: const Duration(milliseconds: 5),
      );
      d.request([Resource.envelopes]);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(fetches, 0, reason: 'nobody has the screen open');
      final now = DateTime.now();
      c.listen(
        envelopesProvider(monthKey(DateTime(now.year, now.month))),
        (_, _) {},
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      fetches = 0;
      d.request([Resource.envelopes]);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(fetches, 1);
      d.request([Resource.transactions]);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(fetches, 2, reason: 'spending moves what is left');
    });

    testWidgets(
      'Disconnect drops the plan and the month, so the next account loads fresh',
      (tester) async {
        usePhone(tester);
        var loads = 0;
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        await tester.pumpWidget(
          harness(
            screen: Consumer(
              builder: (context, ref, _) {
                ref.watch(envelopesProvider('2026-10'));
                return TextButton(
                  onPressed: () =>
                      resetAccountData(ProviderScope.containerOf(context)),
                  child: const Text('reset'),
                );
              },
            ),
            brightness: Brightness.light,
            native: FakeNative(),
            extra: [
              prefsProvider.overrideWithValue(prefs),
              envelopesProvider.overrideWith((ref, month) async {
                loads++;
                return EnvelopePlan.fromJson(planJson());
              }),
            ],
          ),
        );
        await tester.pumpAndSettle();
        final c = ProviderScope.containerOf(tester.element(find.text('reset')));
        c.read(envelopesMonthProvider.notifier).shift(3);
        c
            .read(moveKeysProvider)
            .run<void>(
              'pending-move',
              (k) async =>
                  throw const ApiException(code: 'NETWORK', message: ''),
            )
            .catchError((_) {});
        await tester.pump();
        expect(c.read(moveKeysProvider).pending, ['pending-move']);
        c.read(uncertainCopiesProvider).add('2026-10');
        expect(loads, 1);
        await tester.tap(find.text('reset'));
        await tester.pumpAndSettle();
        expect(loads, 2, reason: 'envelopesProvider loads again');
        final now = DateTime.now();
        expect(
          c.read(envelopesMonthProvider),
          DateTime(now.year, now.month),
          reason: 'the month starts over',
        );
        expect(
          c.read(moveKeysProvider).pending,
          isEmpty,
          reason: 'no key of the old account is kept',
        );
        expect(c.read(uncertainCopiesProvider), isEmpty);
      },
    );

    testWidgets('Plan lists Envelopes and opens /plan/envelopes', (
      tester,
    ) async {
      final entry = planGroups
          .expand((g) => g.entries)
          .firstWhere((e) => e.title == 'Envelopes');
      expect(entry.route, '/plan/envelopes');
      expect(entry.section, PlanSection.envelopes);
    });
  });
}

final _ref = Provider<Ref>((ref) => ref);

class _Hidden extends BalanceHidden {
  _Hidden(this.value);
  final bool value;
  @override
  bool build() => value;
}
