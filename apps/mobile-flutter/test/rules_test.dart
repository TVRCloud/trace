import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/rules_api.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/rules.dart';
import 'package:trace_money/features/review/txn_review_sheet.dart';
import 'package:trace_money/features/rules/rule_sheet.dart';
import 'package:trace_money/features/rules/rule_style.dart';
import 'package:trace_money/features/rules/rules_screen.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/shared/widgets.dart' show Skeleton;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

Map<String, Object?> ruleDoc({
  String id = 'r1',
  String value = 'swiggy',
  String field = 'merchant',
  String op = 'contains',
  String? category = 'food',
  String? merchantName,
  String? accountId,
  List<String> tags = const [],
  int priority = 100,
  bool active = true,
}) => {
  'id': id,
  'field': field,
  'op': op,
  'value': value,
  'category': category,
  'merchantName': merchantName,
  'accountId': accountId,
  'tags': tags,
  'priority': priority,
  'isActive': active,
};

/// A small in-memory server for `/api/integrations/rules`, shaped like the
/// real one: rules in run order, 409 for a duplicate, `test` that answers
/// with the first active rule whose value the merchant contains.
class FakeRulesServer {
  FakeRulesServer(List<Map<String, Object?>> rules)
    : rules = [
        for (final r in rules) {...r},
      ];
  final List<Map<String, Object?>> rules;
  final calls = <({String method, String path, Object? body, String? key})>[];
  Object? failWith;

  /// A failure set for a sheet test should hit the save, not the list fetch
  /// the notifier makes first.
  bool failReads = true;
  int failTimes = 0;
  int listCalls = 0;
  var _n = 100;

  Iterable<({String method, String path, Object? body, String? key})> where(
    String method, [
    String? path,
  ]) => calls.where(
    (c) => c.method == method && (path == null || c.path == path),
  );

  Future<Object?> call(
    String method,
    String path, {
    Object? body,
    String? idempotencyKey,
  }) async {
    calls.add((method: method, path: path, body: body, key: idempotencyKey));
    final isTest = path.endsWith('/test');
    if (method != 'GET' && !isTest) {
      expect(
        idempotencyKey,
        isNotNull,
        reason: 'every write carries an idempotency key',
      );
    }
    final f = failWith;
    if (f != null && (failReads || method != 'GET') && (failTimes == 0 || failTimes-- > 0)) {
      if (failTimes == 0) failWith = null;
      throw f;
    }
    final id = path.split('/').length > 4 && !isTest
        ? path.split('/').last
        : null;
    switch (method) {
      case 'GET':
        listCalls++;
        return [
          for (final r in rules) {...r},
        ];
      case 'POST' when isTest:
        final m = ((body! as Map)['merchant'] as String? ?? '').toLowerCase();
        for (final r in rules) {
          if (r['isActive'] == true &&
              m.contains((r['value']! as String).toLowerCase())) {
            return {
              'matched': true,
              'rule': {
                'ruleId': r['id'],
                'category': r['category'],
                'merchantName': r['merchantName'],
                'tags': r['tags'],
              },
            };
          }
        }
        return {'matched': false};
      case 'POST':
        final b = (body! as Map).cast<String, Object?>();
        if (rules.any(
          (r) => r['field'] == b['field'] && r['value'] == b['value'],
        )) {
          throw const ApiException(
            code: 'CONFLICT',
            message: 'A rule like this already exists',
            status: 409,
          );
        }
        final rule =
            ruleDoc(
                id: 'r${_n++}',
                value: b['value']! as String,
                field: b['field']! as String,
              ) //
              ..addAll({
                'op': b['op'],
                'category': b['category'],
                'merchantName': b['merchantName'],
                'tags': b['tags'] ?? <String>[],
              })
              ..addAll({if (b['priority'] != null) 'priority': b['priority']});
        rules.add(rule);
        return {...rule};
      case 'PATCH':
        final r = rules.firstWhere((r) => r['id'] == id);
        final b = (body! as Map).cast<String, Object?>();
        for (final e in b.entries) {
          r[e.key == 'isActive' ? 'isActive' : e.key] = e.value;
        }
        rules.sort(
          (a, b) => (a['priority']! as int).compareTo(b['priority']! as int),
        );
        return {...r};
      default:
        rules.removeWhere((r) => r['id'] == id);
        return {'id': id, 'deleted': true};
    }
  }
}

Widget app(
  FakeRulesServer server, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool noAnimations = false,
  Widget screen = const RulesScreen(),
  List<Override> extra = const [],
}) => harness(
  screen: screen,
  brightness: brightness,
  textScale: scale,
  disableAnimations: noAnimations,
  native: FakeNative(),
  extra: [rulesApiProvider.overrideWithValue(RulesApi(server.call)), ...extra],
);

Future<void> closeSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

/// A page with a button that opens the sheet, like the real screen does.
Widget opener(Future<Object?> Function(BuildContext) open) => Builder(
  builder: (context) => Scaffold(
    body: Center(
      child: FilledButton(
        onPressed: () => open(context),
        child: const Text('open'),
      ),
    ),
  ),
);

void main() {
  group('CategoryRule', () {
    test('reads what the server sends', () {
      final r = CategoryRule.fromJson(
        ruleDoc(
          merchantName: 'Swiggy',
          tags: ['food-delivery'],
          accountId: 'a1',
          priority: 20,
          active: false,
        ),
      );
      expect(
        (r.id, r.field, r.op, r.value),
        ('r1', RuleField.merchant, RuleOp.contains, 'swiggy'),
      );
      expect(
        (r.category, r.merchantName, r.accountId),
        ('food', 'Swiggy', 'a1'),
      );
      expect(r.tags, ['food-delivery']);
      expect((r.priority, r.isActive), (20, false));
      expect(r.setsAnything, isTrue);
    });

    test(
      'empty strings and nulls mean "not set"; a bad row is a bad response',
      () {
        final r = CategoryRule.fromJson({
          ...ruleDoc(category: null),
          'merchantName': '  ',
          'tags': null,
        });
        expect((r.category, r.merchantName), (null, null));
      expect(r.tags, isEmpty);
        expect(r.setsAnything, isFalse);
        expect(
          () => CategoryRule.fromJson({
            'id': 'x',
            'field': 'colour',
            'value': 'a',
          }),
          throwsA(isA<ApiException>()),
        );
        expect(
          () => CategoryRule.fromJson({'field': 'merchant', 'value': 'a'}),
          throwsA(isA<ApiException>()),
        );
      },
    );

    test('matches like the server: trimmed, any case, contains or equals', () {
      const contains = CategoryRule(
        id: '1',
        field: RuleField.merchant,
        op: RuleOp.contains,
        value: ' Swiggy ',
      );
      const equals = CategoryRule(
        id: '1',
        field: RuleField.merchant,
        op: RuleOp.equals,
        value: 'swiggy',
      );
      expect(contains.matches('SWIGGY ORDER 4821'), isTrue);
      expect(contains.matches('zomato'), isFalse);
      expect(equals.matches('  Swiggy '), isTrue);
      expect(equals.matches('swiggy order'), isFalse);
      expect(contains.matches('   '), isFalse);
    });

    test('the test result reads a hit and a miss', () {
      final hit = RuleTestResult.fromJson({
        'matched': true,
        'rule': {
          'ruleId': 'r1',
          'category': 'food',
          'merchantName': 'Swiggy',
          'tags': ['a'],
        },
      });
      expect((hit.matched, hit.ruleId, hit.category, hit.merchantName), (true, 'r1', 'food', 'Swiggy'));
      expect(hit.tags, ['a']);
      expect(RuleTestResult.fromJson({'matched': false}).matched, isFalse);
    });

    test('ordinals read naturally', () {
      expect(
        [
          for (final n in [1, 2, 3, 4, 11, 12, 13, 21, 22]) ordinal(n),
        ],
        ['1st', '2nd', '3rd', '4th', '11th', '12th', '13th', '21st', '22nd'],
      );
    });
  });

  group('RulesApi', () {
    test('create sends only what is set, with the key it was given', () async {
      final s = FakeRulesServer([]);
      await RulesApi(s.call).create(
        field: RuleField.upi,
        value: 'shop@okbank',
        op: RuleOp.equals,
        category: 'groceries',
        tags: const ['weekly'],
        idempotencyKey: 'k1',
      );
      final c = s.calls.single;
      expect(
        (c.method, c.path, c.key),
        ('POST', '/api/integrations/rules', 'k1'),
      );
      expect(c.body, {
        'field': 'upi',
        'op': 'equals',
        'value': 'shop@okbank',
        'category': 'groceries',
        'tags': ['weekly'],
      });
    });

    test('update passes a null through to clear a field; delete and test use their paths', () async {
      final s = FakeRulesServer([ruleDoc()]);
      final api = RulesApi(s.call);
      await api.update('r1', {
        'category': null,
        'merchantName': 'Swiggy',
      }, idempotencyKey: 'k');
      expect(s.calls.last.body, {'category': null, 'merchantName': 'Swiggy'});
      expect(s.calls.last.path, '/api/integrations/rules/r1');
      await api.delete('r1', idempotencyKey: 'k2');
      expect(
        (s.calls.last.method, s.calls.last.path),
        ('DELETE', '/api/integrations/rules/r1'),
      );
      final r = await api.test(merchant: '  Swiggy ');
      expect(s.calls.last.body, {'merchant': 'Swiggy'});
      expect(r.matched, isFalse, reason: 'the rule was deleted');
    });

    test('a list that is not a list is a bad response', () async {
      Future<Object?> odd(
        String m,
        String p, {
        Object? body,
        String? idempotencyKey,
      }) async => {'nope': 1};
      await expectLater(RulesApi(odd).list(), throwsA(isA<ApiException>()));
    });
  });

  group('RulesNotifier', () {
    ProviderContainer make(FakeRulesServer s) {
      final c = ProviderContainer(
        overrides: [rulesApiProvider.overrideWithValue(RulesApi(s.call))],
      );
      addTearDown(c.dispose);
      return c;
    }

    test(
      'creating puts the rule in run order and every write has a key',
      () async {
        final s = FakeRulesServer([
          ruleDoc(id: 'a', priority: 10),
          ruleDoc(id: 'b', value: 'uber', priority: 200),
        ]);
        final c = make(s);
        c.listen(rulesProvider, (_, _) {});
        await c.read(rulesProvider.future);
        await c
            .read(rulesProvider.notifier)
            .create(
              field: RuleField.merchant,
              value: 'zomato',
              category: 'food',
              priority: 100,
            );
        expect(
          [for (final r in c.read(rulesProvider).value!) r.id],
          ['a', 'r100', 'b'],
        );
      },
    );

    test(
      'a switch moves at once and rolls back when the server refuses',
      () async {
        final s = FakeRulesServer([ruleDoc()]);
        final c = make(s);
        c.listen(rulesProvider, (_, _) {});
        final rule = (await c.read(rulesProvider.future)).single;
        s.failWith = const ApiException(
          code: 'INTERNAL_ERROR',
          message: '',
          status: 500,
        );
        await expectLater(
          c.read(rulesProvider.notifier).setActive(rule, false),
          throwsA(isA<ApiException>()),
        );
        expect(c.read(rulesProvider).value!.single.isActive, isTrue);
      },
    );

    test(
      'moving a rule renumbers 0, 10, 20 and writes only the ones that changed',
      () async {
        final s = FakeRulesServer([
          ruleDoc(id: 'a', value: 'aaa', priority: 0),
          ruleDoc(id: 'b', value: 'bbb', priority: 10),
          ruleDoc(id: 'c', value: 'ccc', priority: 20),
        ]);
        final c = make(s);
        c.listen(rulesProvider, (_, _) {});
        await c.read(rulesProvider.future);
        await c.read(rulesProvider.notifier).move('c', -1);
        expect(
          [for (final r in c.read(rulesProvider).value!) r.id],
          ['a', 'c', 'b'],
        );
        final writes = s.where('PATCH').toList();
        expect(writes.length, 2, reason: 'a keeps 0; c and b swap 20 and 10');
        expect(
          {
            for (final w in writes)
              w.path.split('/').last: (w.body! as Map)['priority'],
          },
          {'c': 10, 'b': 20},
        );
      },
    );

    test('moving past either end does nothing', () async {
      final s = FakeRulesServer([
        ruleDoc(id: 'a', priority: 0),
        ruleDoc(id: 'b', value: 'b2', priority: 10),
      ]);
      final c = make(s);
      c.listen(rulesProvider, (_, _) {});
      await c.read(rulesProvider.future);
      await c.read(rulesProvider.notifier).move('a', -1);
      await c.read(rulesProvider.notifier).move('b', 1);
      expect(s.where('PATCH'), isEmpty);
    });

    test('deleting removes it from the list', () async {
      final s = FakeRulesServer([
        ruleDoc(id: 'a'),
        ruleDoc(id: 'b', value: 'b2'),
      ]);
      final c = make(s);
      c.listen(rulesProvider, (_, _) {});
      await c.read(rulesProvider.future);
      await c.read(rulesProvider.notifier).delete('a');
      expect([for (final r in c.read(rulesProvider).value!) r.id], ['b']);
    });
  });

  group('Rules screen', () {
    testWidgets(
      'shows each rule in run order with what it sets and where it sits',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1100));
        final s = FakeRulesServer([
          ruleDoc(value: 'swiggy', merchantName: 'Swiggy', priority: 0),
          ruleDoc(
            id: 'r2',
            value: 'shop@okbank',
            field: 'upi',
            category: 'groceries',
            tags: ['weekly'],
            priority: 10,
          ),
          ruleDoc(
            id: 'r3',
            value: 'uber',
            op: 'equals',
            category: 'transport',
            active: false,
            priority: 20,
          ),
        ]);
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        expect(find.text('Rules'), findsOneWidget);
        expect(
          find.text('Your 3 rules, in the order they run'),
          findsOneWidget,
        );
        expect(find.text('Merchant contains "swiggy"'), findsOneWidget);
        expect(find.text('UPI id contains "shop@okbank"'), findsOneWidget);
        expect(find.text('Merchant is "uber"'), findsOneWidget);
        expect(find.text('Swiggy'), findsOneWidget);
        expect(find.text('Groceries'), findsOneWidget);
        expect(find.text('weekly'), findsOneWidget);
        expect(
          [
            for (final n in ['1', '2', '3']) find.text(n).evaluate().length,
          ],
          [1, 1, 1],
        );
        expect(
          find.bySemanticsLabel(
            RegExp(
              'Merchant is "uber", Category Transport. Runs 3rd of 3, switched off',
            ),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('opening the screen asks the server for the rules', (
      tester,
    ) async {
      usePhone(tester);
      final s = FakeRulesServer([ruleDoc()]);
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(s.listCalls, 1);
    });

    testWidgets(
      'no rules shows an invitation, and its button opens the sheet',
      (tester) async {
        usePhone(tester);
        await tester.pumpWidget(app(FakeRulesServer([])));
        await tester.pumpAndSettle();
        expect(find.text('No rules yet'), findsOneWidget);
        expect(find.byKey(const ValueKey('rule-tester')), findsNothing);
        await tester.tap(find.text('Add a rule'));
        await tester.pumpAndSettle();
        expect(find.text('New rule'), findsOneWidget);
      },
    );

    testWidgets('shows the shape of the screen while loading', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(
          screen: const RulesScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            rulesApiProvider.overrideWithValue(
              RulesApi(
                (m, p, {body, idempotencyKey}) => Future<Object?>.delayed(
                  const Duration(seconds: 5),
                  () => <Object?>[],
                ),
              ),
            ),
          ],
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(Skeleton), findsWidgets);
      await tester.pumpAndSettle(const Duration(seconds: 6));
      expect(find.text('No rules yet'), findsOneWidget);
    });

    testWidgets('an older server says to update it, and Try again asks again', (
      tester,
    ) async {
      usePhone(tester);
      final s = FakeRulesServer([ruleDoc()])
        ..failWith = const ApiException(
          code: 'INTERNAL_ERROR',
          message: '',
          status: 404,
        );
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(
        find.textContaining("can't manage rules from the app yet"),
        findsOneWidget,
      );
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Merchant contains "swiggy"'), findsOneWidget);
      expect(s.listCalls, 1);
    });

    testWidgets('another failure shows its message and a retry', (
      tester,
    ) async {
      usePhone(tester);
      final s = FakeRulesServer([ruleDoc()])
        ..failWith = const ApiException(code: 'NETWORK', message: '');
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      expect(find.textContaining("Couldn't reach the server"), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Merchant contains "swiggy"'), findsOneWidget);
    });

    testWidgets(
      'the switch turns a rule off with one write, and says so if the server refuses',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1000));
        final s = FakeRulesServer([ruleDoc()]);
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
        expect(s.where('PATCH').single.body, {'isActive': false});
        expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);

        s.failWith = const ApiException(
          code: 'INTERNAL_ERROR',
          message: '',
          status: 500,
        );
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
        expect(
          find.text('The server had a problem. Try again.'),
          findsOneWidget,
        );
        expect(
          tester.widget<Switch>(find.byType(Switch)).value,
          isFalse,
          reason: 'rolled back to off',
        );
      },
    );

    testWidgets('the tester shows which rule would fire, after a short pause', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1000));
      final s = FakeRulesServer([ruleDoc(merchantName: 'Swiggy')]);
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('rule-tester')),
        'SWIGGY INSTAMART',
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(s.where('POST'), isEmpty, reason: 'waits for the typing to pause');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(s.where('POST').single.body, {'merchant': 'SWIGGY INSTAMART'});
      expect(find.text('Food, named Swiggy'), findsOneWidget);
      expect(
        find.text('From the rule: Merchant contains "swiggy"'),
        findsOneWidget,
      );

      await tester.enterText(find.byKey(const ValueKey('rule-tester')), 'Uber');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(
        find.text('No rule matches. It stays as the bank sent it.'),
        findsOneWidget,
      );

      await tester.enterText(find.byKey(const ValueKey('rule-tester')), '');
      await tester.pumpAndSettle();
      expect(
        find.text('No rule matches. It stays as the bank sent it.'),
        findsNothing,
      );
    });

    testWidgets('a failing test says why and does not crash', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final s = FakeRulesServer([ruleDoc()]);
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      s.failWith = const ApiException(code: 'NETWORK', message: '');
      await tester.enterText(
        find.byKey(const ValueKey('rule-tester')),
        'swiggy',
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.textContaining("Couldn't reach the server"), findsOneWidget);
    });

    testWidgets('a tap on a rule opens it to edit', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      await tester.pumpWidget(app(FakeRulesServer([ruleDoc()])));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Merchant contains "swiggy"'));
      await tester.pumpAndSettle();
      expect(find.text('Edit rule'), findsOneWidget);
    });

    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
          'lists, empty and sheet fit in ${b.name} at ${scale}x text',
          (tester) async {
            usePhone(tester, logical: const Size(360, 1000));
            final s = FakeRulesServer([
              ruleDoc(
                value: 'a very long merchant text that keeps going',
                merchantName: 'A long clean merchant name',
                tags: ['one', 'two', 'three'],
                priority: 0,
              ),
              ruleDoc(
                id: 'r2',
                value: 'uber',
                category: 'transport',
                active: false,
                priority: 10,
              ),
            ]);
            await tester.pumpWidget(app(s, brightness: b, scale: scale));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(
              app(FakeRulesServer([]), brightness: b, scale: scale),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(
              app(
                s,
                brightness: b,
                scale: scale,
                screen: opener(
                  (c) => showRuleSheet(
                    c,
                    rule: CategoryRule.fromJson(s.rules.first),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            await tester.tap(find.text('open'));
            await tester.pumpAndSettle();
            expect(find.text('Edit rule'), findsOneWidget);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }

    testWidgets('with animations removed everything is there at once', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1000));
      await tester.pumpWidget(
        app(FakeRulesServer([ruleDoc()]), noAnimations: true),
      );
      await tester.pumpAndSettle();
      expect(find.text('Merchant contains "swiggy"'), findsOneWidget);
    });
  });

  group('Rule sheet', () {
    Future<void> open(
      WidgetTester tester,
      FakeRulesServer s, {
      CategoryRule? rule,
      List<Override> extra = const [],
    }) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(
        app(
          s,
          screen: opener((c) => showRuleSheet(c, rule: rule)),
          extra: extra,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'a short value or nothing to set is said in words, and nothing is sent',
      (tester) async {
        final s = FakeRulesServer([]);
        await open(tester, s);
        await tester.tap(find.text('Add rule'));
        await tester.pumpAndSettle();
        expect(
          find.text('Type at least 2 letters to match on'),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const ValueKey('rule-value')),
          'swiggy',
        );
        await tester.tap(find.text('Add rule'));
        await tester.pumpAndSettle();
        expect(
          find.text('Pick a category, give a clean name or add a tag'),
          findsOneWidget,
        );
        expect(s.calls.where((c) => c.method != 'GET'), isEmpty);
      },
    );

    testWidgets(
      'a new rule is sent with its field, match type, category, name and tags',
      (tester) async {
        final s = FakeRulesServer([]);
        await open(tester, s);
        await tester.tap(find.text('UPI id'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Is exactly'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('rule-value')),
          'shop@okbank',
        );
        await tester.ensureVisible(find.byKey(const ValueKey('cat-groceries')));
        await tester.tap(find.byKey(const ValueKey('cat-groceries')));
        await tester.enterText(
          find.byKey(const ValueKey('rule-name')),
          'Corner shop',
        );
        await tester.enterText(
          find.byKey(const ValueKey('rule-tags')),
          'weekly, Weekly,  cash ',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add rule'));
        await closeSheet(tester);
        final post = s.where('POST', '/api/integrations/rules').single;
        expect(post.body, {
          'field': 'upi',
          'op': 'equals',
          'value': 'shop@okbank',
          'category': 'groceries',
          'merchantName': 'Corner shop',
          'tags': ['weekly', 'cash'],
        });
        expect(
          find.text('New rule'),
          findsNothing,
          reason: 'the sheet closed after the check',
        );
      },
    );

    testWidgets('the sample says at once whether the rule would match', (
      tester,
    ) async {
      await open(tester, FakeRulesServer([]));
      await tester.enterText(
        find.byKey(const ValueKey('rule-value')),
        'swiggy',
      );
      await tester.enterText(
        find.byKey(const ValueKey('rule-sample')),
        'SWIGGY ORDER 4821',
      );
      await tester.pumpAndSettle();
      expect(find.text('This rule would match that.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('rule-sample')),
        'Zomato',
      );
      await tester.pumpAndSettle();
      expect(find.text('This rule would not match that.'), findsOneWidget);
    });

    testWidgets('a duplicate says so; a retry of the same save keeps its key', (
      tester,
    ) async {
      final s = FakeRulesServer([ruleDoc()])
        ..failReads = false
        ..failWith = const ApiException(
          code: 'INTERNAL_ERROR',
          message: '',
          status: 500,
        );
      await open(tester, s);
      await tester.enterText(
        find.byKey(const ValueKey('rule-value')),
        'zomato',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('cat-food')));
      await tester.tap(find.byKey(const ValueKey('cat-food')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add rule'));
      await tester.pumpAndSettle();
      expect(find.text('The server had a problem. Try again.'), findsOneWidget);
      await tester.tap(find.text('Add rule'));
      await closeSheet(tester);
      final keys = s
          .where('POST', '/api/integrations/rules')
          .map((c) => c.key)
          .toList();
      expect(keys.length, 2);
      expect(keys.first, keys.last, reason: 'one key per distinct save');
    });

    testWidgets('the server\'s 409 is shown', (tester) async {
      final s = FakeRulesServer([ruleDoc()]);
      await open(tester, s);
      await tester.enterText(
        find.byKey(const ValueKey('rule-value')),
        'swiggy',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('cat-food')));
      await tester.tap(find.byKey(const ValueKey('cat-food')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add rule'));
      await tester.pumpAndSettle();
      expect(find.text('A rule like this already exists'), findsOneWidget);
      expect(
        find.text('New rule'),
        findsOneWidget,
        reason: 'the sheet stays open',
      );
    });

    testWidgets(
      'editing sends only what changed, and clearing a category sends null',
      (tester) async {
        final s = FakeRulesServer([ruleDoc(merchantName: 'Swiggy')]);
        await open(tester, s, rule: CategoryRule.fromJson(s.rules.single));
        await tester.enterText(
          find.byKey(const ValueKey('rule-name')),
          'Swiggy Instamart',
        );
        await tester.ensureVisible(find.byKey(const ValueKey('cat-food')));
        await tester.tap(find.byKey(const ValueKey('cat-food')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save rule'));
        await closeSheet(tester);
        expect(s.where('PATCH').single.body, {
          'category': null,
          'merchantName': 'Swiggy Instamart',
        });
      },
    );

    testWidgets(
      'saving an edit with nothing changed closes without a request',
      (tester) async {
        final s = FakeRulesServer([ruleDoc()]);
        await open(tester, s, rule: CategoryRule.fromJson(s.rules.single));
        await tester.tap(find.text('Save rule'));
        await closeSheet(tester);
        expect(s.where('PATCH'), isEmpty);
        expect(find.text('Edit rule'), findsNothing);
      },
    );

    testWidgets('a rule that only sets an account keeps passing validation', (
      tester,
    ) async {
      final s = FakeRulesServer([ruleDoc(category: null, accountId: 'acc1')]);
      await open(tester, s, rule: CategoryRule.fromJson(s.rules.single));
      await tester.enterText(
        find.byKey(const ValueKey('rule-value')),
        'swiggy order',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save rule'));
      await closeSheet(tester);
      expect(s.where('PATCH').single.body, {'value': 'swiggy order'});
    });

    testWidgets(
      'delete asks nothing, then Undo brings the rule back with the same settings',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1400));
        final s = FakeRulesServer([
          ruleDoc(merchantName: 'Swiggy', tags: ['food'], priority: 30),
        ]);
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Merchant contains "swiggy"'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Delete rule'));
        await tester.tap(find.text('Delete rule'));
        await closeSheet(tester);
        expect(s.rules, isEmpty);
        expect(find.text('Rule for "swiggy" deleted'), findsOneWidget);
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(s.rules.length, 1);
        expect(s.where('POST').last.body, containsPair('priority', 30));
        expect(
          s.where('POST').last.body,
          containsPair('merchantName', 'Swiggy'),
        );
      },
    );

    testWidgets(
      'a rule runs earlier or later with the arrows, and the end ones are off',
      (tester) async {
        final s = FakeRulesServer([
          ruleDoc(id: 'a', value: 'aaa', priority: 0),
          ruleDoc(id: 'b', value: 'bbb', priority: 10),
        ]);
        usePhone(tester, logical: const Size(360, 1400));
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Merchant contains "bbb"'));
        await tester.pumpAndSettle();
        expect(find.text('Runs 2nd of 2'), findsOneWidget);
        await tester.ensureVisible(find.byTooltip('Run earlier'));
        await tester.tap(find.byTooltip('Run earlier'));
        await tester.pumpAndSettle();
        expect(find.text('Runs 1st of 2'), findsOneWidget);
        expect(
          tester
              .widget<IconButton>(
                find.widgetWithIcon(IconButton, LucideIcons.arrowUp),
              )
              .onPressed,
          isNull,
        );
        expect([for (final r in s.rules) r['id']], ['b', 'a']);
      },
    );

    testWidgets('swiping away unsaved edits asks first', (tester) async {
      final s = FakeRulesServer([]);
      await open(tester, s);
      await tester.enterText(
        find.byKey(const ValueKey('rule-value')),
        'swiggy',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Discard this rule?'), findsOneWidget);
    });
  });

  group('Settings', () {
    testWidgets('Categorise rules is a row in Sources', (tester) async {
      usePhone(tester, logical: const Size(400, 1800));
      await tester.pumpWidget(
        harness(
          screen: const SettingsScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Categorise rules'), findsOneWidget);
      expect(
        find.text('Same merchant, same category, every time'),
        findsOneWidget,
      );
    });
  });

  group('Review sheet: always do this', () {
    final txn = ReviewInbox.fromJson(inboxJson()).needsReview[1];

    Future<FakeRulesServer> openSheet(
      WidgetTester tester, {
      Object? failRule,
    }) async {
      usePhone(tester, logical: const Size(400, 2200));
      final s = FakeRulesServer([]);
      if (failRule != null) s.failWith = failRule;
      await tester.pumpWidget(
        harness(
          screen: Scaffold(
            body: SafeArea(child: TxnReviewSheet(txn: txn)),
          ),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            rulesApiProvider.overrideWithValue(RulesApi(s.call)),
            reviewApiProvider.overrideWithValue(_Review()),
          ],
        ),
      );
      await tester.pumpAndSettle();
      return s;
    }

    testWidgets('is offered only after the category or the name is fixed', (
      tester,
    ) async {
      await openSheet(tester);
      expect(find.text('Always do this for Swiggy'), findsNothing);
      await tester.enterText(
        find.widgetWithText(TextField, 'food'),
        'groceries',
      );
      await tester.pumpAndSettle();
      expect(find.text('Always do this for Swiggy'), findsOneWidget);
      expect(find.textContaining('it is filed as Groceries'), findsOneWidget);
    });

    testWidgets('left off, saving the correction adds no rule', (tester) async {
      final s = await openSheet(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'food'),
        'groceries',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save correction'));
      await tester.pumpAndSettle();
      expect(s.calls, isEmpty);
    });

    testWidgets('on, saving adds the rule and an Undo that removes it', (
      tester,
    ) async {
      final s = await openSheet(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'food'),
        'Groceries',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save correction'));
      await tester.pumpAndSettle();
      expect(s.where('POST').single.body, {
        'field': 'merchant',
        'op': 'contains',
        'value': 'Swiggy',
        'category': 'groceries',
      });
      expect(find.text('Rule added: Swiggy to Groceries'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(s.where('DELETE').single.path, '/api/integrations/rules/r100');
      expect(s.rules, isEmpty);
    });

    testWidgets('a rule that cannot be added never undoes the correction', (
      tester,
    ) async {
      final s = await openSheet(
        tester,
        failRule: const ApiException(
          code: 'CONFLICT',
          message: '',
          status: 409,
        ),
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'food'),
        'groceries',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save correction'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          "Correction saved. Couldn't add the rule. You already have a rule for Swiggy.",
        ),
        findsOneWidget,
      );
      expect(s.where('POST'), hasLength(1));
    });
  });
}

class _NoAuth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => null;
}

/// Answers every correction as saved.
class _Review extends ReviewApi {
  _Review() : super(auth: _NoAuth());
  @override
  Future<String?> correct(
    String transactionId, {
    required Map<String, Object> changes,
    required String reason,
    String? note,
    String? idempotencyKey,
  }) async => null;
}
