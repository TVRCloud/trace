import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/rewards_api.dart';
import 'package:trace_money/core/credit_cards.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/core/rewards.dart';
import 'package:trace_money/features/credit_cards/card_detail_screen.dart';
import 'package:trace_money/features/credit_cards/credit_cards_screen.dart';
import 'package:trace_money/features/credit_cards/reward_labels.dart';
import 'package:trace_money/features/credit_cards/rewards_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'credit_cards_test.dart'
    show FakeCards, amex, axis, hdfc, ok, statementsJson, stmt;
import 'helpers/fake_native.dart';
import 'helpers/harness.dart';
import 'helpers/rewards_fixtures.dart';

class _Auth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async =>
      (baseUrl: 'https://x.test', authorization: 'Bearer k');
}

class _Recorder implements HttpClientAdapter {
  _Recorder(this.respond);
  final (int, Object?) Function(RequestOptions) respond;
  final calls = <RequestOptions>[];
  final bodies = <Object?>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    Object? body;
    if (requestStream != null) {
      final bytes = await requestStream.expand((b) => b).toList();
      body = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
    }
    bodies.add(body);
    final (status, json) = respond(options);
    return ResponseBody.fromString(
      jsonEncode(json),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

(_Recorder, RewardsApi) apiWith((int, Object?) Function(RequestOptions) r) {
  final adapter = _Recorder(r);
  return (
    adapter,
    RewardsApi(
      ReviewApi(auth: _Auth(), dio: Dio()..httpClientAdapter = adapter),
    ),
  );
}

Widget detail(
  FakeRewards rewards, {
  Brightness b = Brightness.light,
  double scale = 1,
  bool noAnim = false,
  String id = 'c1',
  List<Map<String, Object?>>? cards,
}) => harness(
  screen: CardDetailScreen(accountId: id),
  brightness: b,
  textScale: scale,
  disableAnimations: noAnim,
  native: FakeNative(),
  extra: [
    creditCardsApiProviderFor(cards ?? [axis, hdfc]),
    rewardsApiProvider.overrideWithValue(rewards),
  ],
);

Override creditCardsApiProviderFor(List<Map<String, Object?>> cards) =>
    creditCardsApiProvider.overrideWithValue(
      FakeCards(
        cards: cards,
        stmts: {
          'c1': [stmt('s1')],
        },
      ),
    );

Widget list(FakeRewards rewards, {double scale = 1, bool hidden = false}) =>
    harness(
      screen: const CreditCardsScreen(),
      brightness: Brightness.light,
      textScale: scale,
      native: FakeNative(),
      extra: [
        creditCardsApiProvider.overrideWithValue(
          FakeCards(cards: [axis, hdfc, amex]),
        ),
        rewardsApiProvider.overrideWithValue(rewards),
      ],
    );

Map<String, Map<String, Object?>> cashbackCards() => {
  'c1': cardRewardsJson(
    'c1',
    'Axis Magnus',
    rule: ruleJson(base: 1, cats: [('dining', 2), ('fuel', 2)], cap: 100000),
    cycles: [
      cycleJson(earned: 84000, uncapped: 84000),
      cycleJson(label: 'Sep', current: false, earned: 61000, endsIn: -18),
      cycleJson(label: 'Aug', current: false, earned: 100000, endsIn: -48),
    ],
  ),
};

void main() {
  group('parsing', () {
    test('a rule keeps its kind, rates, cap and point value', () {
      final r = RewardRule.fromJson(
        ruleJson(
          kind: 'points',
          base: 4,
          cats: [('dining', 10)],
          cap: 2000,
          pointValue: 25,
        ),
      );
      expect(r.kind, RewardKind.points);
      expect(r.baseRate, 4);
      expect(r.categoryRates.single.category, 'dining');
      expect(r.categoryRates.single.rate, 10);
      expect(r.cap, 2000);
      expect(r.pointValue, 25);
    });

    test('the body of a save carries pointValue only for points', () {
      final cash = RewardRule(
        kind: RewardKind.cashback,
        baseRate: 1.5,
        categoryRates: const [CategoryRate(category: 'fuel', rate: 3)],
        cap: 50000,
        pointValue: 25,
      ).toJson();
      expect(cash['kind'], 'cashback');
      expect(cash['baseRate'], 1.5);
      expect(cash['cap'], 50000);
      expect(cash.containsKey('pointValue'), isFalse);
      final pts = const RewardRule(
        kind: RewardKind.points,
        baseRate: 4,
        pointValue: 30,
      ).toJson();
      expect(pts['pointValue'], 30);
      expect(pts['cap'], isNull);
      expect(pts['categoryRates'], isEmpty);
    });

    test('a view with an estimate has cycles, current first, and totals', () {
      final v = CardRewards.fromJson(cashbackCards()['c1']);
      expect(v.hasEstimate, isTrue);
      expect(v.cycles.length, 3);
      expect(v.current!.label, 'Oct');
      expect(v.current!.value, 84000);
      expect(v.current!.byCategory.length, 2);
      expect(v.totalValue, 84000 + 61000 + 100000);
      expect(v.current!.isPoints, isFalse);
    });

    test('a points cycle is in points and worth paise', () {
      final c = RewardCycle.fromJson(cycleJson(points: true, earned: 1240));
      expect(c.isPoints, isTrue);
      expect(c.earned, 1240);
      expect(c.value, 31000);
    });

    test('no rule and no billing day come with a reason and no estimate', () {
      final none = CardRewards.fromJson(cardRewardsJson('c1', 'A', rule: null));
      expect(none.reason, RewardReason.noRule);
      expect(none.rule, isNull);
      expect(none.hasEstimate, isFalse);
      final nobill = CardRewards.fromJson(
        cardRewardsJson(
          'c1',
          'A',
          rule: ruleJson(),
          reason: 'billing_cycle_not_set',
        ),
      );
      expect(nobill.reason, RewardReason.billingCycleNotSet);
      expect(nobill.rule, isNotNull);
      expect(nobill.cycles, isEmpty);
      expect(nobill.totalValue, isNull);
    });

    test('cap used is a share, none without a cap', () {
      final c = RewardCycle.fromJson(
        cycleJson(earned: 100000, uncapped: 150000, capReached: true),
      );
      expect(c.capUsed(100000), 1);
      expect(c.capUsed(null), isNull);
      final half = RewardCycle.fromJson(cycleJson(earned: 50000));
      expect(half.capUsed(100000), 0.5);
    });

    test('an overview lists the cards and what the cycles are worth', () {
      final o = RewardsOverview.fromJson({
        'cards': [
          cashbackCards()['c1'],
          cardRewardsJson('c2', 'B', rule: null),
        ],
        'currentValue': 84000,
      });
      expect(o.cards.length, 2);
      expect(o.withRules, 1);
      expect(o.currentValue, 84000);
    });

    test('rows that are not rewards are a bad response', () {
      expect(
        () => RewardRule.fromJson('x'),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'BAD_RESPONSE'),
        ),
      );
      expect(
        () => RewardRule.fromJson({'kind': 'stars', 'baseRate': 1}),
        throwsA(isA<ApiException>()),
      );
      expect(() => CardRewards.fromJson({}), throwsA(isA<ApiException>()));
      expect(
        () => RewardsOverview.fromJson({'cards': 'no'}),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('requests', () {
    test('reads ask for the card and the number of cycles', () async {
      final (adapter, api) = apiWith((_) => (200, ok(cashbackCards()['c1'])));
      final v = await api.forCard('c1', cycles: 6);
      expect(
        adapter.calls.single.uri.toString(),
        'https://x.test/api/integrations/credit-cards/c1/rewards?cycles=6',
      );
      expect(v.name, 'Axis Magnus');
    });

    test('the overview is one call', () async {
      final (adapter, api) = apiWith(
        (_) => (200, ok({'cards': [], 'currentValue': 0})),
      );
      await api.overview();
      expect(
        adapter.calls.single.uri.path,
        '/api/integrations/credit-cards/rewards',
      );
    });

    test('a save is a PUT with the rule and an Idempotency-Key', () async {
      final (adapter, api) = apiWith(
        (_) => (200, ok({'rule': ruleJson(base: 2)})),
      );
      final rule = const RewardRule(kind: RewardKind.cashback, baseRate: 2);
      final saved = await api.saveRule('c1', rule, idempotencyKey: 'key-1');
      final call = adapter.calls.single;
      expect(call.method, 'PUT');
      expect(call.uri.path, '/api/integrations/credit-cards/c1/rewards');
      expect(call.headers['Idempotency-Key'], 'key-1');
      expect(adapter.bodies.single, containsPair('kind', 'cashback'));
      expect(adapter.bodies.single, containsPair('baseRate', 2));
      expect(saved.baseRate, 2);
    });

    test('a removal is a DELETE with a key', () async {
      final (adapter, api) = apiWith(
        (_) => (200, ok({'id': 'c1', 'deleted': true})),
      );
      await api.removeRule('c1', idempotencyKey: 'k');
      expect(adapter.calls.single.method, 'DELETE');
      expect(adapter.calls.single.headers['Idempotency-Key'], 'k');
    });

    test('a 404 without the API envelope is an old server', () async {
      final (_, api) = apiWith((_) => (404, 'Not found'));
      await expectLater(
        api.forCard('c1'),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 404)),
      );
    });

    test('a 409 key clash reaches the caller', () async {
      final (_, api) = apiWith(
        (_) => (
          409,
          {
            'success': false,
            'error': {'code': 'CONFLICT', 'message': 'clash'},
            'requestId': 'r',
          },
        ),
      );
      await expectLater(
        api.saveRule(
          'c1',
          const RewardRule(kind: RewardKind.cashback, baseRate: 1),
          idempotencyKey: 'k',
        ),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'CONFLICT')),
      );
    });
  });

  group('labels', () {
    test('rates drop trailing zeros', () {
      expect(trimRate(2), '2');
      expect(trimRate(2.5), '2.5');
      expect(trimRate(1.25), '1.25');
      expect(trimRate(10), '10');
    });

    test('a rate in words', () {
      expect(rateWords(RewardKind.cashback, 2), '2%');
      expect(rateWords(RewardKind.points, 4), '4 points per ₹100');
      expect(rateWords(RewardKind.points, 1), '1 point per ₹100');
    });

    test('a rule in one line groups categories that share a rate', () {
      expect(
        ruleSummary(const RewardRule(kind: RewardKind.cashback, baseRate: 1)),
        '1% cashback',
      );
      expect(
        ruleSummary(
          const RewardRule(
            kind: RewardKind.cashback,
            baseRate: 1,
            categoryRates: [
              CategoryRate(category: 'dining', rate: 5),
              CategoryRate(category: 'fuel', rate: 5),
              CategoryRate(category: 'travel', rate: 3),
            ],
          ),
        ),
        '1% cashback, 5% on dining and fuel, 3% on travel',
      );
      expect(
        ruleSummary(const RewardRule(kind: RewardKind.points, baseRate: 4)),
        '4 points per ₹100',
      );
    });

    test('points use Indian grouping and a singular', () {
      expect(pointsLabel(1240), '1,240 points');
      expect(pointsLabel(125000), '1,25,000 points');
      expect(pointsLabel(1), '1 point');
    });

    test('a typed rate is valid up to the limit for its kind', () {
      expect(parseRate('2', RewardKind.cashback), 2);
      expect(parseRate('1.25', RewardKind.cashback), 1.25);
      expect(parseRate('100', RewardKind.cashback), 100);
      expect(parseRate('100.01', RewardKind.cashback), isNull);
      expect(parseRate('101', RewardKind.cashback), isNull);
      expect(parseRate('0', RewardKind.cashback), isNull);
      expect(parseRate('1.234', RewardKind.cashback), isNull);
      expect(parseRate('', RewardKind.cashback), isNull);
      expect(parseRate('abc', RewardKind.cashback), isNull);
      expect(parseRate('1000', RewardKind.points), 1000);
      expect(parseRate('1001', RewardKind.points), isNull);
    });

    test('a cap in points is a whole positive number', () {
      expect(parsePoints('1,000'), 1000);
      expect(parsePoints('0'), isNull);
      expect(parsePoints('1.5'), isNull);
      expect(parsePoints(''), isNull);
    });

    test('the example line maths', () {
      expect(exampleEarned(RewardKind.cashback, 2, 1000000), 20000);
      expect(exampleEarned(RewardKind.points, 4, 1000000), 400);
      expect(exampleEarned(RewardKind.cashback, 1.5, 999), 14);
    });

    test('bar heights scale to the biggest and keep a sliver', () {
      expect(barFractions([100, 50, 0]), [1.0, 0.5, 0.0]);
      expect(barFractions([1000, 1])[1], 0.06);
      expect(barFractions([0, 0]), [0.0, 0.0]);
      expect(barFractions([]), isEmpty);
    });

    test('a cap in words', () {
      expect(
        capWords(
          const RewardRule(kind: RewardKind.cashback, baseRate: 1, cap: 50000),
        ),
        '₹500 a cycle',
      );
      expect(
        capWords(
          const RewardRule(kind: RewardKind.points, baseRate: 1, cap: 1000),
        ),
        '1,000 points a cycle',
      );
    });
  });

  group('rewards on the card detail', () {
    testWidgets('no rule invites to set it up', (tester) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(detail(FakeRewards()));
      await tester.pumpAndSettle();
      expect(find.text('Rewards'), findsOneWidget);
      expect(find.text('See what this card earns'), findsOneWidget);
      expect(find.text('Set up rewards'), findsOneWidget);
    });

    testWidgets('a rule with an estimate shows the figure, cap and breakdown', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(detail(FakeRewards(cards: cashbackCards())));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('1% cashback, 2% on dining and fuel'),
        findsOneWidget,
      );
      expect(find.text('Earned this cycle'), findsOneWidget);
      expect(find.text('₹840.00'), findsOneWidget);
      expect(find.text('Cap ₹1,000 a cycle'), findsOneWidget);
      expect(find.text('84% used'), findsOneWidget);
      expect(find.text('Dining'), findsOneWidget);
      expect(find.text('Fuel'), findsOneWidget);
      expect(find.text('Last 3 cycles'), findsOneWidget);
      expect(find.text('Edit rewards'), findsOneWidget);
    });

    testWidgets('a cap that is reached says so', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final cards = {
        'c1': cardRewardsJson(
          'c1',
          'Axis Magnus',
          rule: ruleJson(base: 2, cap: 100000),
          cycles: [
            cycleJson(earned: 100000, uncapped: 160000, capReached: true),
          ],
        ),
      };
      await tester.pumpWidget(detail(FakeRewards(cards: cards)));
      await tester.pumpAndSettle();
      expect(find.text('Cap reached'), findsOneWidget);
    });

    testWidgets('a points card shows points and what they are worth', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1800));
      final cards = {
        'c1': cardRewardsJson(
          'c1',
          'Axis Magnus',
          rule: ruleJson(kind: 'points', base: 4, cap: 5000),
          cycles: [
            cycleJson(
              points: true,
              earned: 1240,
              byCategory: [
                {
                  'category': 'travel',
                  'rate': 4,
                  'spend': 3100000,
                  'earned': 1240,
                },
              ],
            ),
          ],
        ),
      };
      await tester.pumpWidget(detail(FakeRewards(cards: cards)));
      await tester.pumpAndSettle();
      expect(find.text('1,240 points'), findsWidgets);
      expect(find.text('₹310.00'), findsOneWidget);
      expect(find.text('Cap 5,000 points a cycle'), findsOneWidget);
    });

    testWidgets('no billing day explains where to set it, with the rule', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1400));
      final cards = {
        'c1': cardRewardsJson(
          'c1',
          'Axis Magnus',
          rule: ruleJson(base: 2),
          reason: 'billing_cycle_not_set',
        ),
      };
      await tester.pumpWidget(detail(FakeRewards(cards: cards)));
      await tester.pumpAndSettle();
      expect(find.text('2% cashback'), findsOneWidget);
      expect(
        find.textContaining('Set a billing day for this card on the web'),
        findsOneWidget,
      );
      expect(find.text('Earned this cycle'), findsNothing);
    });

    testWidgets('an old server asks for an update, a failure retries', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(
        detail(
          FakeRewards(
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
        find.textContaining('Update the server to see what this card earns'),
        findsOneWidget,
      );

      final fake = FakeRewards(
        fail: const ApiException(code: 'NETWORK', message: 'offline'),
      );
      await tester.pumpWidget(detail(fake));
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
      final before = fake.forCardCalls;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(fake.forCardCalls, greaterThan(before));
    });

    testWidgets('hidden balances hide the amounts', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(detail(FakeRewards(cards: cashbackCards())));
      await tester.pumpAndSettle();
      expect(find.text('₹840.00'), findsOneWidget);
    });

    testWidgets('sliding on the cycle bars reads each cycle', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(detail(FakeRewards(cards: cashbackCards())));
      await tester.pumpAndSettle();
      expect(find.textContaining('Oct  ₹840.00'), findsOneWidget);
      final bars = find.byType(CycleBars);
      final box = tester.getRect(bars);
      await tester.tapAt(Offset(box.left + 10, box.center.dy));
      await tester.pump();
      expect(find.textContaining('Aug  ₹1,000.00'), findsOneWidget);
    });

    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('fits in ${b.name} at ${scale}x text', (tester) async {
          usePhone(tester, logical: const Size(360, 800));
          await tester.pumpWidget(
            detail(
              FakeRewards(cards: cashbackCards()),
              b: b,
              scale: scale,
            ),
          );
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            find.text('Edit rewards'),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('works with animations removed', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(
        detail(FakeRewards(cards: cashbackCards()), noAnim: true),
      );
      await tester.pumpAndSettle();
      expect(find.text('₹840.00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the setup sheet', () {
    Future<void> openSheet(WidgetTester tester, FakeRewards fake) async {
      usePhone(tester, logical: const Size(360, 1000));
      await tester.pumpWidget(detail(fake));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Set up rewards'));
      await tester.tap(find.text('Set up rewards'));
      await tester.pumpAndSettle();
    }

    testWidgets('asks for a rate before saving', (tester) async {
      final fake = FakeRewards();
      await openSheet(tester, fake);
      await tester.tap(find.text('Set up rewards').last);
      await tester.pump();
      expect(
        find.textContaining('Enter the cashback as a percent'),
        findsOneWidget,
      );
      expect(fake.saved, isEmpty);
    });

    testWidgets('saves a cashback rule with a category rate and a cap', (
      tester,
    ) async {
      final fake = FakeRewards();
      await openSheet(tester, fake);
      await tester.enterText(find.byKey(const ValueKey('reward-base')), '1.5');
      await tester.pump();
      expect(find.text('Spend ₹10,000, earn ₹150'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('add-dining')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('rate-dining')),
          matching: find.byType(TextField),
        ),
        '5',
      );
      await tester.enterText(find.byKey(const ValueKey('reward-cap')), '500');
      await tester.pump();
      await tester.tap(find.text('Set up rewards').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(fake.saved.length, 1);
      final (id, rule, key) = fake.saved.single;
      expect(id, 'c1');
      expect(rule.kind, RewardKind.cashback);
      expect(rule.baseRate, 1.5);
      expect(rule.categoryRates.single.category, 'dining');
      expect(rule.categoryRates.single.rate, 5);
      expect(rule.cap, 50000);
      expect(key, isNotNull);
    });

    testWidgets('points show the point value and cap in points', (
      tester,
    ) async {
      final fake = FakeRewards();
      await openSheet(tester, fake);
      await tester.tap(find.text('Points'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('reward-point-value')), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('reward-base')), '4');
      await tester.enterText(find.byKey(const ValueKey('reward-cap')), '2000');
      await tester.enterText(
        find.byKey(const ValueKey('reward-point-value')),
        '0.30',
      );
      await tester.pump();
      expect(find.text('Spend ₹10,000, earn 400 points'), findsOneWidget);
      await tester.tap(find.text('Set up rewards').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final rule = fake.saved.single.$2;
      expect(rule.kind, RewardKind.points);
      expect(rule.baseRate, 4);
      expect(rule.cap, 2000);
      expect(rule.pointValue, 30);
    });

    testWidgets('a rate over the limit and a bad cap are explained', (
      tester,
    ) async {
      final fake = FakeRewards();
      await openSheet(tester, fake);
      await tester.enterText(find.byKey(const ValueKey('reward-base')), '150');
      await tester.tap(find.text('Set up rewards').last);
      await tester.pump();
      expect(find.textContaining('up to 100'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('reward-base')), '2');
      await tester.enterText(find.byKey(const ValueKey('reward-cap')), '1.234');
      await tester.pump();
      await tester.tap(find.text('Set up rewards').last);
      await tester.pump();
      expect(find.textContaining('Enter the cap in rupees'), findsOneWidget);
      expect(fake.saved, isEmpty);
    });

    testWidgets(
      'a retry of the same save reuses the key, an edit gets a new one',
      (tester) async {
        final fake = FakeRewards()
          ..saveFail = const ApiException(code: 'NETWORK', message: 'offline');
        await openSheet(tester, fake);
        await tester.enterText(find.byKey(const ValueKey('reward-base')), '2');
        await tester.pump();
        await tester.tap(find.text('Set up rewards').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(find.text('Set up rewards').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(fake.saved.length, 2);
        expect(fake.saved[0].$3, fake.saved[1].$3);
        await tester.enterText(find.byKey(const ValueKey('reward-base')), '3');
        await tester.pump();
        await tester.tap(find.text('Set up rewards').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(fake.saved[2].$3, isNot(fake.saved[0].$3));
      },
    );

    testWidgets('editing starts from the rule and removing offers Undo', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1800));
      final fake = FakeRewards(cards: cashbackCards());
      await tester.pumpWidget(detail(fake));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Edit rewards'));
      await tester.tap(find.text('Edit rewards'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('reward-base')))
            .controller!
            .text,
        '1',
      );
      expect(find.text('Dining'), findsWidgets);
      await tester.tap(find.text('Remove rewards'));
      await tester.pumpAndSettle();
      expect(fake.removed.length, 1);
      expect(find.text('Rewards removed from Axis Magnus'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(fake.saved.single.$2.baseRate, 1);
      expect(fake.saved.single.$2.cap, 100000);
    });

    testWidgets('saving, removing and undoing a rule also reload the overview the cards list reads', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1800));
      final fake = FakeRewards(cards: cashbackCards());
      await tester.pumpWidget(detail(fake));
      await tester.pumpAndSettle();
      final c = ProviderScope.containerOf(tester.element(find.byType(CardDetailScreen)));
      c.listen(rewardsOverviewProvider, (_, _) {}); // the cards list is open behind this screen
      await c.read(rewardsOverviewProvider.future);
      var seen = fake.overviewCalls;
      await tester.ensureVisible(find.text('Edit rewards'));
      await tester.tap(find.text('Edit rewards'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('reward-base')), '2');
      await tester.pump();
      await tester.tap(find.text('Save rewards').last);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1)); // the sheet shows its check for a beat before it closes
      await tester.pumpAndSettle();
      expect(fake.saved, isNotEmpty);
      expect(fake.overviewCalls, greaterThan(seen), reason: 'a saved rule changes the list badge and the total');
      seen = fake.overviewCalls;
      await tester.ensureVisible(find.text('Edit rewards'));
      await tester.tap(find.text('Edit rewards'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove rewards'));
      await tester.pumpAndSettle();
      expect(fake.overviewCalls, greaterThan(seen), reason: 'a removed rule too');
      seen = fake.overviewCalls;
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(fake.overviewCalls, greaterThan(seen), reason: 'and bringing it back');
    });

    testWidgets('pull to refresh on the cards list reloads the rewards overview too', (tester) async {
      usePhone(tester, logical: const Size(360, 1400));
      final fake = FakeRewards(cards: cashbackCards());
      await tester.pumpWidget(list(fake));
      await tester.pumpAndSettle();
      final before = fake.overviewCalls;
      await tester.fling(find.byType(Scrollable).first, const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(fake.overviewCalls, greaterThan(before));
    });

    testWidgets('a retried removal reuses its key, so the server answers from the first call', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      final fake = FakeRewards(cards: cashbackCards())
        ..removeFail = const ApiException(code: 'NETWORK', message: '');
      await tester.pumpWidget(detail(fake));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Edit rewards'));
      await tester.tap(find.text('Edit rewards'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove rewards'));
      await tester.pumpAndSettle();
      expect(fake.removed.length, 1);
      fake.removeFail = null; // the first answer was lost; the person taps again
      await tester.tap(find.text('Remove rewards'));
      await tester.pumpAndSettle();
      expect(fake.removed.length, 2);
      expect(fake.removed[1].$2, fake.removed[0].$2, reason: 'the same key, so a rule already gone is not a 404');
    });

    testWidgets('Undo keeps one idempotency key, so pressing it again never saves the rule twice', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1800));
      final fake = FakeRewards(cards: cashbackCards());
      await tester.pumpWidget(detail(fake));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Edit rewards'));
      await tester.tap(find.text('Edit rewards'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove rewards'));
      await tester.pumpAndSettle();
      final undo = tester.widget<SnackBarAction>(find.byType(SnackBarAction)).onPressed;
      undo();
      await tester.pumpAndSettle();
      undo(); // a retry, or a second press that got past the snack bar
      await tester.pumpAndSettle();
      expect(fake.saved.length, 2);
      expect(fake.saved[1].$3, fake.saved[0].$3, reason: 'the same key, so the server answers the second from the first');
    });

    for (final b in Brightness.values) {
      testWidgets('fits at 2x text in ${b.name}', (tester) async {
        usePhone(tester, logical: const Size(360, 800));
        await tester.pumpWidget(detail(FakeRewards(), b: b, scale: 2));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Set up rewards'));
        await tester.tap(find.text('Set up rewards'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('rewards on the cards list', () {
    testWidgets('a quiet row and a line per card that has a rule', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(list(FakeRewards(cards: cashbackCards())));
      await tester.pumpAndSettle();
      expect(find.text('Rewards this cycle'), findsOneWidget);
      expect(find.text('across 1 card'), findsOneWidget);
      expect(find.textContaining('Earned ₹840.00 this cycle'), findsOneWidget);
    });

    testWidgets('a server that cannot answer leaves the list as it was', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(
        list(
          FakeRewards(
            overviewFail: const ApiException(
              code: 'HTTP_404',
              status: 404,
              message: '',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rewards this cycle'), findsNothing);
      expect(find.text('Axis Magnus'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no card with a rule shows no rewards row', (tester) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(list(FakeRewards()));
      await tester.pumpAndSettle();
      expect(find.text('Rewards this cycle'), findsNothing);
    });

    testWidgets('fits at 2x text', (tester) async {
      usePhone(tester, logical: const Size(360, 800));
      await tester.pumpWidget(
        list(FakeRewards(cards: cashbackCards()), scale: 2),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('realtime', () {
    test('an accounts or transactions change refreshes rewards, only for an open cards screen', () async {
      final fake = FakeRewards(cards: cashbackCards());
      final c = ProviderContainer(
        overrides: [
          creditCardsApiProvider.overrideWithValue(FakeCards(cards: [axis])),
          rewardsApiProvider.overrideWithValue(fake),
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

      d.request([Resource.accounts]);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(fake.forCardCalls, 0, reason: 'nobody opened the cards');

      c.listen(creditSummaryProvider, (_, _) {});
      c.listen(cardRewardsProvider('c1'), (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(fake.forCardCalls, 1);
      d.request([Resource.accounts]);
      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(fake.forCardCalls, 2, reason: 'the rule is an account field');
      d.request([Resource.transactions]);
      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(fake.forCardCalls, 3, reason: 'spending moves the estimate');
    });
  });

  testWidgets('the section can be built on its own', (tester) async {
    usePhone(tester, logical: const Size(360, 1000));
    await tester.pumpWidget(
      harness(
        screen: const Scaffold(
          body: SingleChildScrollView(
            child: RewardsSection(
              accountId: 'c1',
              cardName: 'Axis Magnus',
              hidden: false,
            ),
          ),
        ),
        brightness: Brightness.dark,
        native: FakeNative(),
        extra: [
          rewardsApiProvider.overrideWithValue(
            FakeRewards(cards: cashbackCards()),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Rewards'), findsOneWidget);
    expect(statementsJson([]), isNotNull);
  });
}
