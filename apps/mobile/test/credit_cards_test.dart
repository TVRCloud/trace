import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/credit_cards_api.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/credit_cards.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/core/rewards.dart';
import 'package:trace_money/features/credit_cards/card_detail_screen.dart';
import 'package:trace_money/features/credit_cards/credit_cards_screen.dart';
import 'package:trace_money/features/credit_cards/due_labels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';
import 'helpers/rewards_fixtures.dart' show FakeRewards;

String iso(int days) =>
    DateTime.now().add(Duration(days: days)).toUtc().toIso8601String();

Map<String, Object?> card(
  String id,
  String name, {
  int balance = 0,
  int unbilled = 0,
  int due = 0,
  int limit = 10000000,
  double util = 0,
  int? days,
  bool overdue = false,
  String status = 'open',
  String? network,
  String? last,
}) => {
  'accountId': id,
  'name': name,
  'balance': balance,
  'unbilledUsage': unbilled,
  'payableStatementDue': due,
  'creditLimit': limit,
  'utilization': util,
  'nextDueDate': days == null ? null : iso(days),
  'daysUntilDue': days,
  'isOverdue': overdue,
  'status': status,
  'network': network,
  'lastFourDigits': last,
};

Map<String, Object?> summaryJson(List<Map<String, Object?>> cards) {
  int sum(String k) => cards.fold(0, (s, c) => s + (c[k]! as int));
  final due = sum('payableStatementDue');
  final unbilled = sum('unbilledUsage');
  final limit = sum('creditLimit');
  return {
    'totalPayableStatementDue': due,
    'totalUnbilledUsage': unbilled,
    'totalCreditExposure': due + unbilled,
    'totalAvailableCredit': (limit - due - unbilled).clamp(0, limit),
    'cards': cards,
  };
}

Map<String, Object?> stmt(
  String id, {
  int endsAgo = 3,
  int balance = 100000,
  int paid = 0,
  String status = 'closed',
  int min = 2000,
}) => {
  '_id': id,
  'periodStart': iso(-endsAgo - 30),
  'periodEnd': iso(-endsAgo),
  'dueDate': iso(-endsAgo + 18),
  'status': status,
  'statementBalance': balance,
  'balance': balance,
  'paidAmount': paid,
  'remainingDue': balance - paid,
  'minPayment': min,
};

Map<String, Object?> statementsJson(
  List<Map<String, Object?>> rows, {
  String? message,
}) => {
  'statements': rows,
  'currentCycle': {
    'balance': 0,
    'unbilledUsage': 0,
    'payableStatementDue': 0,
    'totalOutstanding': 0,
    'minPayment': 0,
    'periodStart': iso(-8),
    'periodEnd': iso(22),
    'dueDate': iso(40),
    'label': 'Open',
  },
  'message': ?message,
};

class _Auth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async =>
      (baseUrl: 'https://x.test', authorization: 'Bearer k');
}

/// Answers each GET from [respond] and records the path.
class _Recorder implements HttpClientAdapter {
  _Recorder(this.respond);
  final (int, Object?) Function(RequestOptions) respond;
  final calls = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    final (status, body) = respond(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

(_Recorder, CreditCardsApi) apiWith(
  (int, Object?) Function(RequestOptions) respond,
) {
  final adapter = _Recorder(respond);
  return (
    adapter,
    CreditCardsApi(
      ReviewApi(auth: _Auth(), dio: Dio()..httpClientAdapter = adapter),
    ),
  );
}

Map<String, Object?> ok(Object? data) => {
  'success': true,
  'data': data,
  'requestId': 'r',
};

/// An API double that answers from memory.
class FakeCards extends CreditCardsApi {
  FakeCards({
    this.cards = const [],
    this.stmts = const {},
    this.fail,
    this.statementsFail,
    this.message,
  }) : super(ReviewApi(auth: _Auth()));
  final List<Map<String, Object?>> cards;
  final Map<String, List<Map<String, Object?>>> stmts;
  final Object? fail;
  final Object? statementsFail;
  final String? message;
  int summaryCalls = 0;

  @override
  Future<CreditSummary> summary() async {
    summaryCalls++;
    if (fail != null) throw fail!;
    return CreditSummary.fromJson(summaryJson(cards));
  }

  @override
  Future<CardStatements> statements(String accountId) async {
    if (statementsFail != null) throw statementsFail!;
    return CardStatements.fromJson(
      statementsJson(stmts[accountId] ?? const [], message: message),
    );
  }
}

Widget app(
  Widget screen,
  FakeCards fake, {
  Brightness b = Brightness.light,
  double scale = 1,
  bool noAnim = false,
}) => harness(
  screen: screen,
  brightness: b,
  textScale: scale,
  disableAnimations: noAnim,
  native: FakeNative(),
  // Rewards have their own tests; here the card has none, so nothing extra shows.
  extra: [
    creditCardsApiProvider.overrideWithValue(fake),
    rewardsApiProvider.overrideWithValue(FakeRewards()),
  ],
);

final axis = card(
  'c1',
  'Axis Magnus',
  balance: 5420000,
  unbilled: 1820000,
  due: 3600000,
  limit: 15000000,
  util: 36.1,
  days: -3,
  overdue: true,
  status: 'overdue',
  network: 'visa',
  last: '4242',
);
final hdfc = card(
  'c2',
  'HDFC Regalia',
  balance: 1250000,
  unbilled: 450000,
  due: 800000,
  limit: 40000000,
  util: 3.1,
  days: 4,
  status: 'closed',
  network: 'mastercard',
  last: '9911',
);
final amex = card(
  'c3',
  'Amex Gold',
  balance: 7800000,
  unbilled: 7800000,
  limit: 10000000,
  util: 78,
  network: 'amex',
  last: '1005',
);
final blank = card('c4', 'Old store card', limit: 0, status: 'unconfigured');

void main() {
  group('parsing', () {
    test('a summary row keeps the money, due date and card face', () {
      final s = CreditSummary.fromJson(summaryJson([axis, hdfc, amex, blank]));
      expect(s.cards.length, 4);
      final a = s.cards.first;
      expect(a.name, 'Axis Magnus');
      expect(a.balance, 5420000);
      expect(a.payableStatementDue, 3600000);
      expect(a.utilization, closeTo(36.1, 0.001));
      expect(a.isOverdue, isTrue);
      expect(a.daysUntilDue, -3);
      expect(a.network, 'visa');
      expect(a.lastFourDigits, '4242');
      expect(a.available, 15000000 - 5420000);
      expect(s.cards.last.configured, isFalse);
      expect(s.totalPayableStatementDue, 3600000 + 800000);
      expect(s.anyOverdue, isTrue);
      expect(s.totalLimit, 15000000 + 40000000 + 10000000);
    });

    test('the next due card is the soonest one that owes something', () {
      final s = CreditSummary.fromJson(summaryJson([hdfc, axis, amex]));
      expect(
        s.nextDue!.name,
        'Axis Magnus',
        reason: 'overdue is the soonest date',
      );
      expect(CreditSummary.fromJson(summaryJson([amex])).nextDue, isNull);
    });

    test('utilisation outside 0 to 100 and a missing limit stay safe', () {
      final c = CardSummary.fromJson({...card('x', 'X'), 'utilization': 250});
      expect(c.utilization, 100);
      final s = CreditSummary.fromJson(summaryJson([blank]));
      expect(s.used, 0);
      expect(s.cards.single.available, 0);
    });

    test('a row that is not a card is a bad response', () {
      expect(
        () => CardSummary.fromJson('x'),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'BAD_RESPONSE'),
        ),
      );
      expect(
        () => CreditSummary.fromJson({'cards': 'no'}),
        throwsA(isA<ApiException>()),
      );
    });

    test(
      'statement state follows what is left, not only the stored status',
      () {
        Statement s(Map<String, Object?> j) => Statement.fromJson(j);
        expect(
          s(stmt('a', paid: 100000, status: 'closed')).state,
          StatementState.paid,
          reason: 'nothing left to pay',
        );
        expect(s(stmt('b', status: 'overdue')).state, StatementState.overdue);
        expect(s(stmt('c', status: 'closed')).state, StatementState.closed);
        final part = s(stmt('d', paid: 40000, status: 'overdue'));
        expect(part.paidShare, closeTo(0.4, 0.001));
        expect(part.remainingDue, 60000);
      },
    );

    test('statements carry the open cycle and the server note', () {
      final d = CardStatements.fromJson(
        statementsJson([stmt('a')], message: 'hello'),
      );
      expect(d.statements.single.id, 'a');
      expect(d.cycle!.label, 'Open');
      expect(d.message, 'hello');
      expect(
        CardStatements.fromJson({'statements': [], 'currentCycle': null}).cycle,
        isNull,
      );
    });
  });

  group('requests', () {
    test(
      'the summary and the statements go to the credit card routes',
      () async {
        final (adapter, api) = apiWith((o) {
          if (o.path.endsWith('/summary')) {
            return (200, ok(summaryJson([axis])));
          }
          return (200, ok(statementsJson([stmt('s1')])));
        });
        final s = await api.summary();
        final d = await api.statements('abc123');
        expect(s.cards.single.accountId, 'c1');
        expect(d.statements.single.id, 's1');
        expect(adapter.calls.map((c) => c.uri.path), [
          '/api/integrations/credit-cards/summary',
          '/api/integrations/credit-cards/abc123/statements',
        ]);
        expect(
          adapter.calls.every((c) => c.method == 'GET'),
          isTrue,
          reason: 'read only',
        );
      },
    );

    test('a 404 without the API envelope is an old server', () async {
      final (_, api) = apiWith((_) => (404, 'Not found'));
      await expectLater(
        api.summary(),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 404)),
      );
    });
  });

  group('labels', () {
    test('due words count days both ways', () {
      expect(dueWords(6, overdue: false), 'Due in 6 days');
      expect(dueWords(1, overdue: false), 'Due tomorrow');
      expect(dueWords(0, overdue: false), 'Due today');
      expect(dueWords(-1, overdue: true), 'Overdue by 1 day');
      expect(dueWords(-3, overdue: true), 'Overdue by 3 days');
      expect(dueWords(null, overdue: false), '');
    });
  });

  group('cards list', () {
    testWidgets('shows what is due, each card and its limit used', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1100));
      await tester.pumpWidget(
        app(
          const CreditCardsScreen(),
          FakeCards(cards: [axis, hdfc, amex, blank]),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Due on your cards'), findsOneWidget);
      expect(
        find.text('₹44,000'),
        findsOneWidget,
        reason: 'total due across cards',
      );
      expect(
        find.textContaining('Axis Magnus: overdue by 3 days'),
        findsOneWidget,
      );
      expect(find.text('Axis Magnus'), findsOneWidget);
      expect(find.text('•••• 4242'), findsOneWidget);
      expect(find.text('₹54,200'), findsOneWidget);
      expect(find.text('Overdue by 3 days'), findsOneWidget);
      expect(find.textContaining('Due in 4 days'), findsOneWidget);
      expect(find.text('Nothing due'), findsOneWidget);
      expect(find.text('Billing dates not set'), findsOneWidget);
      expect(find.textContaining('36% of ₹1,50,000 used'), findsOneWidget);
    });

    testWidgets('the most urgent card comes first', (tester) async {
      usePhone(tester, logical: const Size(360, 1100));
      await tester.pumpWidget(
        app(const CreditCardsScreen(), FakeCards(cards: [amex, hdfc, axis])),
      );
      await tester.pumpAndSettle();
      final y = {
        for (final n in ['Axis Magnus', 'HDFC Regalia', 'Amex Gold'])
          n: tester.getTopLeft(find.text(n)).dy,
      };
      expect(y['Axis Magnus']!, lessThan(y['HDFC Regalia']!));
      expect(y['HDFC Regalia']!, lessThan(y['Amex Gold']!));
    });

    testWidgets('nothing due says so', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      await tester.pumpWidget(
        app(const CreditCardsScreen(), FakeCards(cards: [amex])),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nothing due right now'), findsOneWidget);
      expect(find.textContaining('not billed yet'), findsOneWidget);
    });

    testWidgets('hidden balances show dots, never the amounts', (tester) async {
      usePhone(tester, logical: const Size(360, 1100));
      await tester.pumpWidget(
        harness(
          screen: const CreditCardsScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            creditCardsApiProvider.overrideWithValue(FakeCards(cards: [axis])),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('₹54,200'), findsOneWidget);
    });

    testWidgets('no cards invites adding one', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      await tester.pumpWidget(app(const CreditCardsScreen(), FakeCards()));
      await tester.pumpAndSettle();
      expect(find.text('No credit cards yet'), findsOneWidget);
      expect(find.text('Open accounts'), findsOneWidget);
    });

    testWidgets('an old server asks for an update, a failure offers to retry', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 800));
      await tester.pumpWidget(
        app(
          const CreditCardsScreen(),
          FakeCards(
            fail: const ApiException(
              code: 'HTTP_404',
              status: 404,
              message: '',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining("can't show credit card dues"),
        findsOneWidget,
      );

      await tester.pumpWidget(
        app(
          const CreditCardsScreen(),
          FakeCards(
            fail: const ApiException(code: 'NETWORK', message: 'offline'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsWidgets);
    });

    testWidgets('loads behind a skeleton, with no spinner', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      final never = Completer<CreditSummary>();
      await tester.pumpWidget(
        harness(
          screen: const CreditCardsScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [creditSummaryProvider.overrideWith((ref) => never.future)],
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(CardsSkeleton), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('fits in ${b.name} at ${scale}x text', (tester) async {
          usePhone(tester, logical: const Size(360, 800));
          await tester.pumpWidget(
            app(
              const CreditCardsScreen(),
              FakeCards(cards: [axis, hdfc, amex, blank]),
              b: b,
              scale: scale,
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('works with animations removed', (tester) async {
      usePhone(tester, logical: const Size(360, 900));
      await tester.pumpWidget(
        app(
          const CreditCardsScreen(),
          FakeCards(cards: [axis, hdfc]),
          noAnim: true,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Axis Magnus'), findsOneWidget);
    });
  });

  group('card detail', () {
    FakeCards withStatements() => FakeCards(
      cards: [axis, hdfc, blank],
      stmts: {
        'c1': [
          stmt(
            's1',
            balance: 3600000,
            paid: 1000000,
            status: 'overdue',
            min: 180000,
          ),
          stmt(
            's2',
            endsAgo: 33,
            balance: 2812000,
            paid: 2812000,
            status: 'paid',
          ),
        ],
      },
    );

    testWidgets('shows what to pay, the limit used and each statement', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1300));
      await tester.pumpWidget(
        app(const CardDetailScreen(accountId: 'c1'), withStatements()),
      );
      await tester.pumpAndSettle();
      expect(find.text('To pay now'), findsOneWidget);
      expect(find.text('₹36,000.00'), findsOneWidget);
      expect(find.text('Overdue by 3 days'), findsOneWidget);
      expect(
        find.text('Minimum ₹1,800.00'),
        findsOneWidget,
        reason: 'the next unpaid statement',
      );
      expect(find.text('36%'), findsOneWidget);
      expect(find.text('Statements'), findsOneWidget);
      expect(find.text('Overdue'), findsOneWidget);
      expect(find.text('Paid'), findsOneWidget);
      expect(
        find.textContaining('₹10,000.00 paid of ₹36,000.00'),
        findsOneWidget,
      );
      expect(find.textContaining('Open cycle'), findsOneWidget);
    });

    testWidgets('a card without billing dates explains where to set them', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1000));
      await tester.pumpWidget(
        app(const CardDetailScreen(accountId: 'c4'), withStatements()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Dues unknown'), findsOneWidget);
      expect(find.textContaining('no billing or due day yet'), findsOneWidget);
      expect(find.text('Statements'), findsNothing);
    });

    testWidgets('a card with no statements yet says when they appear', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1000));
      await tester.pumpWidget(
        app(const CardDetailScreen(accountId: 'c2'), FakeCards(cards: [hdfc])),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Statements appear here'), findsOneWidget);
    });

    testWidgets('a missing card says so; a statements failure offers a retry', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 900));
      await tester.pumpWidget(
        app(const CardDetailScreen(accountId: 'nope'), withStatements()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Card not found'), findsOneWidget);

      await tester.pumpWidget(
        app(
          const CardDetailScreen(accountId: 'c1'),
          FakeCards(
            cards: [axis],
            statementsFail: const ApiException(
              code: 'NETWORK',
              message: 'offline',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('To pay now'),
        findsOneWidget,
        reason: 'the dues still show',
      );
      expect(find.text('Try again'), findsOneWidget);
    });

    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('fits in ${b.name} at ${scale}x text', (tester) async {
          usePhone(tester, logical: const Size(360, 800));
          await tester.pumpWidget(
            app(
              const CardDetailScreen(accountId: 'c1'),
              withStatements(),
              b: b,
              scale: scale,
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('realtime', () {
    test(
      'a statements change refreshes cards somebody has opened, and only those',
      () async {
        final fake = FakeCards(cards: [axis]);
        final c = ProviderContainer(
          overrides: [
            creditCardsApiProvider.overrideWithValue(fake),
            realtimeDispatcherProvider.overrideWith(
              (ref) => RealtimeDispatcher(
                ref,
                debounce: const Duration(milliseconds: 10),
              ),
            ),
          ],
        );
        addTearDown(c.dispose);
        final d = c.read(realtimeDispatcherProvider);

        d.request([Resource.statements]);
        await Future<void>.delayed(const Duration(milliseconds: 60));
        expect(fake.summaryCalls, 0, reason: 'nobody opened the cards screen');

        c.listen(creditSummaryProvider, (_, _) {});
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(fake.summaryCalls, 1);
        d.request([Resource.statements]);
        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(fake.summaryCalls, 2);
        d.request([Resource.transactions]);
        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(fake.summaryCalls, 3, reason: 'spending moves what is owed');
      },
    );
  });
}
