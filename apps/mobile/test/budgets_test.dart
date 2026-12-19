import 'package:trace_money/shared/sheet_kit.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/budgets_api.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/budgets.dart';
import 'package:trace_money/features/budgets/budget_look.dart';
import 'package:trace_money/features/budgets/budget_sheet.dart';
import 'package:trace_money/shared/haptics.dart';
import 'package:trace_money/shared/motion.dart';
import 'package:trace_money/features/budgets/budgets_screen.dart';
import 'package:trace_money/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

const _ids = {
  'food': 'cat-food',
  'groceries': 'c-groc',
  'fuel': 'c-fuel',
  'transport': 'c-trans',
  'shopping': 'c-shop',
  'rent': 'c-rent',
  'gym': 'cat-groceries',
};

/// A budget as `GET /api/budgets` returns it.
Map<String, dynamic> row(
  String id,
  String category, {
  int limit = 500000,
  int spent = 0,
  int alertAt = 80,
  bool active = true,
  int carried = 0,
}) => {
  'id': id,
  'categoryId': _ids[category] ?? 'c-$category',
  'month': '2026-10',
  'amount': limit,
  'alertPercent': alertAt,
  'rollover': carried > 0,
  'active': active,
  'carried': carried,
  'limit': limit + carried,
  'spent': spent,
};

/// The budget as the screens see it: the category name is looked up from the categories list.
Budget budgetOf(Map<String, dynamic> r) =>
    Budget.fromJson(r, names: {for (final e in _ids.entries) e.value: e.key});

class _Auth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async =>
      (baseUrl: 'https://x.test', authorization: 'session=k');
}

/// Records every request and answers from [respond].
class _Recorder implements HttpClientAdapter {
  _Recorder(this.respond);
  final (int, Object?) Function(RequestOptions) respond;
  final List<RequestOptions> calls = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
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

(_Recorder, BudgetsApi) api((int, Object?) Function(RequestOptions) respond) {
  final adapter = _Recorder(respond);
  final dio = Dio()..httpClientAdapter = adapter;
  return (adapter, BudgetsApi(ReviewApi(auth: _Auth(), dio: dio)));
}

Object? ok(Object? data) => data;

void main() {
  group('Budget', () {
    test('level follows the alert percentage and the limit', () {
      Budget b(int spent, {int alertAt = 80, bool active = true}) => budgetOf(
        row('1', 'food', spent: spent, alertAt: alertAt, active: active),
      );
      expect(b(100000).level, BudgetLevel.ok);
      expect(
        b(400000).level,
        BudgetLevel.near,
        reason: '80% reaches the alert',
      );
      expect(
        b(500000).level,
        BudgetLevel.near,
        reason: 'exactly at the limit is not over yet',
      );
      expect(b(500001).level, BudgetLevel.over);
      expect(b(900000, active: false).level, BudgetLevel.paused);
      expect(b(250000).percent, 50);
      expect(b(600000).left, -100000);
    });

    test('rollover raises the limit through carried', () {
      final b = budgetOf(
        row('1', 'food', limit: 500000, spent: 600000, carried: 200000),
      );
      expect(b.limit, 700000);
      expect(b.carried, 200000);
      expect(b.level, BudgetLevel.near);
    });

    test('the category name comes from the id', () {
      expect(budgetOf(row('1', 'food')).category, 'food');
      expect(
        Budget.fromJson(row('1', 'food')).category,
        '',
        reason: 'unknown id: no name',
      );
    });

    test('a row that is not a budget is a bad response', () {
      expect(
        () => Budget.fromJson({'categoryId': 'x'}),
        throwsA(isA<ApiException>()),
      );
      expect(() => Budget.fromJson('nope'), throwsA(isA<ApiException>()));
    });

    test('isOldServer is a plain 404, not the API\'s own NOT_FOUND', () {
      expect(
        isOldServer(
          const ApiException(code: 'BAD_RESPONSE', message: '', status: 404),
        ),
        isTrue,
      );
      expect(
        isOldServer(
          const ApiException(code: 'NOT_FOUND', message: '', status: 404),
        ),
        isFalse,
      );
      expect(
        isOldServer(const ApiException(code: 'NETWORK', message: '')),
        isFalse,
      );
    });
  });

  group('BudgetsApi', () {
    Object? serve(RequestOptions o) {
      if (o.uri.path == '/api/categories') {
        return categoriesJson();
      }
      return {
        'month': '2026-10',
        'budgets': [row('1', 'food', spent: 1000)],
      };
    }

    test('lists a month and names the categories', () async {
      final (rec, a) = api((o) => (200, serve(o)));
      final list = await a.list(year: 2026, month: 10);
      expect(list.single.category, 'Food');
      expect(
        rec.calls.map((c) => c.uri.toString()),
        contains('https://x.test/api/budgets?month=2026-10'),
      );
      expect(rec.calls.first.headers['Cookie'], 'session=k');
    });

    test('create, update and delete send the right bodies', () async {
      final (rec, a) = api(
        (o) => (
          o.method == 'DELETE' ? 200 : 201,
          o.method == 'DELETE' ? {'id': '1'} : row('1', 'food'),
        ),
      );
      await a.create(
        id: 'b1',
        categoryId: 'cat-food',
        year: 2026,
        month: 10,
        amount: 500000,
        alertPercent: 90,
      );
      await a.update('1', amount: 600000, active: false);
      await a.delete('1');
      expect(rec.calls.map((c) => c.method), ['POST', 'PATCH', 'DELETE']);
      expect(rec.calls[0].uri.path, '/api/budgets');
      expect(rec.calls[0].data, {
        'id': 'b1',
        'categoryId': 'cat-food',
        'month': '2026-10',
        'amount': 500000,
        'alertPercent': 90,
        'rollover': false,
        'active': true,
      });
      expect(rec.calls[1].uri.path, '/api/budgets/1');
      expect(rec.calls[1].data, {
        'amount': 600000,
        'active': false,
      }, reason: 'only what changed');
    });

    test(
      'restore creates the budget again with its id and settings (Undo)',
      () async {
        final (rec, a) = api(
          (_) => (
            200,
            row('1', 'food', limit: 700000, alertAt: 70, active: false),
          ),
        );
        await a.restore(
          budgetOf(row('1', 'food', limit: 700000, alertAt: 70, active: false)),
        );
        expect(rec.calls.single.method, 'POST');
        expect(rec.calls.single.data, containsPair('id', '1'));
        expect(rec.calls.single.data, containsPair('amount', 700000));
        expect(rec.calls.single.data, containsPair('active', false));
        expect(rec.calls.single.data, containsPair('month', '2026-10'));
      },
    );

    test('Trace errors keep their code', () async {
      final (_, a) = api(
        (_) => (
          409,
          {
            'code': 'CONFLICT',
            'message':
                'There is already a budget for this category this month.',
          },
        ),
      );
      await expectLater(
        a.create(categoryId: 'cat-food', year: 2026, month: 10, amount: 1),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'CONFLICT')),
      );
    });
  });

  group('screen', () {
    Widget screen(
      Brightness brightness,
      double scale,
      List<Budget> budgets, {
      Object? error,
      Future<List<Budget>> Function()? slow,
    }) {
      return harness(
        screen: const BudgetsScreen(),
        brightness: brightness,
        textScale: scale,
        native: FakeNative(),
        extra: [
          budgetsProvider.overrideWith((ref, month) async {
            if (error != null) throw error;
            if (slow != null) return slow();
            return budgets;
          }),
        ],
      );
    }

    final sample = [
      budgetOf(row('1', 'food', limit: 500000, spent: 120000)),
      budgetOf(row('2', 'transport', limit: 300000, spent: 260000)),
      budgetOf(row('3', 'shopping', limit: 400000, spent: 530000)),
      budgetOf(row('4', 'rent', limit: 1500000, spent: 0, active: false)),
    ];

    testWidgets('an overspend under ₹0.50 keeps its paise; left adds up from the figures shown', (tester) async {
      usePhone(tester, logical: const Size(360, 1400));
      final tiny = [
        budgetOf(row('1', 'food', limit: 500000, spent: 500040)),
        budgetOf(row('2', 'transport', limit: 500000, spent: 120040)),
      ];
      await tester.pumpWidget(screen(Brightness.light, 1, tiny));
      await tester.pumpAndSettle();
      expect(find.text('Over by ₹0.40'), findsOneWidget, reason: 'never "Over by ₹0"');
      expect(find.text('₹3,800 left'), findsOneWidget, reason: 'shown limit 5,000 minus shown spent 1,200');
      expect(find.text('₹1,200 of ₹5,000'), findsOneWidget);
    });

    testWidgets('shows spent, left and a status for each budget, worst first', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(screen(Brightness.light, 1, sample));
      await tester.pumpAndSettle();
      expect(find.text('Food'), findsOneWidget);
      expect(
        find.text('Over by ₹1,300'),
        findsWidgets,
        reason: 'shopping is over: tile and pill',
      );
      expect(
        find.text('86% used'),
        findsOneWidget,
        reason: 'transport is near its limit',
      );
      expect(find.text('Paused'), findsOneWidget);
      final order = [
        for (final n in ['Shopping', 'Transport', 'Food', 'Rent'])
          tester.getTopLeft(find.text(n)).dy,
      ];
      expect(order, [...order]..sort(), reason: 'over, near, ok, then paused');
      expect(find.text('Left this month'), findsOneWidget);
    });

    testWidgets('an empty month invites a first budget', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(screen(Brightness.light, 1, const []));
      await tester.pumpAndSettle();
      expect(find.textContaining('No budgets for'), findsOneWidget);
      expect(find.text('Add a budget'), findsOneWidget);
    });

    testWidgets('an old server gets a plain "update the server" message', (
      tester,
    ) async {
      usePhone(tester);
      await tester.pumpWidget(
        screen(
          Brightness.light,
          1,
          const [],
          error: const ApiException(
            code: 'BAD_RESPONSE',
            message: '',
            status: 404,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Update the server'), findsOneWidget);
    });

    testWidgets('a failed load says why and offers Retry', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        screen(
          Brightness.light,
          1,
          const [],
          error: const ApiException(code: 'NETWORK', message: ''),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text("Couldn't load your budgets"), findsOneWidget);
      expect(find.textContaining('Check your connection'), findsOneWidget);
    });

    testWidgets('the month picker moves a month at a time', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(screen(Brightness.light, 1, sample));
      await tester.pumpAndSettle();
      final now = DateTime.now();
      expect(
        find.text(monthTitle(DateTime(now.year, now.month))),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(
        find.text(monthTitle(DateTime(now.year, now.month - 1))),
        findsOneWidget,
      );
    });

    testWidgets(
      'a sideways swipe pages to the next month, a short one settles back',
      (tester) async {
        usePhone(tester);
        await tester.pumpWidget(screen(Brightness.light, 1, sample));
        await tester.pumpAndSettle();
        final now = DateTime.now();
        await tester.fling(
          find.text('Left this month'),
          const Offset(-40, 0),
          100,
        );
        await tester.pumpAndSettle();
        expect(
          find.text(monthTitle(DateTime(now.year, now.month))),
          findsOneWidget,
          reason: 'too short to commit',
        );
        await tester.fling(
          find.text('Left this month'),
          const Offset(-300, 0),
          1500,
        );
        await tester.pumpAndSettle();
        expect(
          find.text(monthTitle(DateTime(now.year, now.month + 1))),
          findsOneWidget,
        );
        await tester.fling(
          find.text('Left this month'),
          const Offset(300, 0),
          1500,
        );
        await tester.pumpAndSettle();
        expect(
          find.text(monthTitle(DateTime(now.year, now.month))),
          findsOneWidget,
        );
      },
    );

    testWidgets('the month changes at once when animations are removed', (
      tester,
    ) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(
          screen: const BudgetsScreen(),
          brightness: Brightness.light,
          disableAnimations: true,
          native: FakeNative(),
          extra: [budgetsProvider.overrideWith((ref, month) async => sample)],
        ),
      );
      await tester.pumpAndSettle();
      final now = DateTime.now();
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
      expect(
        find.text(monthTitle(DateTime(now.year, now.month + 1))),
        findsOneWidget,
      );
    });

    testWidgets(
      'an over-limit budget buzzes once, a month within limits does not',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1400));
        final played = <String>[];
        Haptics.onPlay = played.add;
        addTearDown(() => Haptics.onPlay = null);
        await tester.pumpWidget(
          screen(Brightness.light, 1, [
            budgetOf(row('1', 'food', limit: 100000, spent: 50000)),
          ]),
        );
        await tester.pumpAndSettle();
        expect(played.where((k) => k == 'heavy'), isEmpty);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          screen(Brightness.dark, 1, [
            budgetOf(row('1', 'food', limit: 100000, spent: 150000)),
            budgetOf(row('2', 'rent', limit: 100000, spent: 120000)),
          ]),
        );
        await tester.pumpAndSettle();
        expect(
          played.where((k) => k == 'heavy'),
          hasLength(1),
          reason: 'only the first over-limit tile warns',
        );
      },
    );

    testWidgets(
      'the hero says what is left and a daily pace in the current month',
      (tester) async {
        usePhone(tester);
        await tester.pumpWidget(
          screen(Brightness.light, 1, [
            budgetOf(row('1', 'food', limit: 3000000, spent: 0)),
          ]),
        );
        await tester.pumpAndSettle();
        expect(find.text('₹30,000'), findsWidgets);
        expect(find.text('Left this month'), findsOneWidget);
        expect(find.textContaining('a day for'), findsOneWidget);
        await tester.tap(find.byTooltip('Previous month'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('a day for'),
          findsNothing,
          reason: 'no pace for a past month',
        );
      },
    );

    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('fits at ${scale}x text in ${brightness.name}', (
          tester,
        ) async {
          usePhone(tester);
          await tester.pumpWidget(screen(brightness, scale, sample));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, -2000),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('sheet', () {
    Future<void> open(
      WidgetTester tester, {
      Budget? budget,
      Set<String> taken = const {},
      double scale = 1,
      Brightness brightness = Brightness.light,
    }) async {
      usePhone(tester, logical: const Size(360, 900));
      await tester.pumpWidget(
        harness(
          screen: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showBudgetSheet(
                    context,
                    month: DateTime(2026, 10),
                    budget: budget,
                    taken: taken,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
          brightness: brightness,
          textScale: scale,
          native: FakeNative(),
          extra: [],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('2x: Carry over is reachable above the pinned button', (tester) async {
      await open(tester, scale: 2);
      final f = find.text('Carry over what is left');
      await tester.scrollUntilVisible(f, 80, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      expect(f.hitTestable(), findsOneWidget);
      expect(tester.getRect(f).bottom, lessThanOrEqualTo(tester.getTopLeft(find.byType(ProgressButton)).dy));
    });

    testWidgets('2x: the Add button does not move as the helper line changes or clears', (tester) async {
      await open(tester, taken: {'food'}, scale: 2);
      double top() => tester.getTopLeft(find.byType(ProgressButton)).dy;
      final first = top();
      expect(find.text('Choose a category to add it.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cat-Groceries')));
      await tester.pumpAndSettle();
      expect(find.text('Enter a limit to add it.'), findsOneWidget);
      expect(top(), first, reason: 'a different line');
      await tester.enterText(find.byKey(const ValueKey('budget-limit')), '5000');
      await tester.pumpAndSettle();
      expect(find.text('Enter a limit to add it.'), findsNothing);
      expect(top(), first, reason: 'the line clears');
    });

    testWidgets(
      'a new budget disables Add until it has a category and a limit, and says what is missing',
      (tester) async {
        await open(tester, taken: {'food'});
        FilledButton button() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add budget'));
        expect(button().onPressed, isNull);
        expect(find.text('Choose a category to add it.'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('cat-Groceries')));
        await tester.pumpAndSettle();
        expect(button().onPressed, isNull);
        expect(find.text('Enter a limit to add it.'), findsOneWidget);

        await tester.enterText(find.byKey(const ValueKey('budget-limit')), '0');
        await tester.pump();
        expect(button().onPressed, isNull, reason: 'a limit of 0 is not a limit');

        await tester.enterText(find.byKey(const ValueKey('budget-limit')), '5000');
        await tester.pump();
        expect(button().onPressed, isNotNull);
        expect(find.text('Enter a limit to add it.'), findsNothing);
      },
    );

    testWidgets(
      'categories already budgeted are not offered, and there is no free text',
      (tester) async {
        await open(tester, taken: {'food'});
        expect(find.byKey(const ValueKey('cat-Food')), findsNothing);
        expect(find.byKey(const ValueKey('cat-Groceries')), findsOneWidget);
        expect(find.widgetWithText(TextField, 'Category'), findsNothing);
      },
    );

    testWidgets('editing shows the category as fixed and offers delete', (
      tester,
    ) async {
      final b = budgetOf(row('1', 'food', limit: 500000, spent: 1000));
      await open(tester, budget: b);
      expect(find.text('Edit Food'), findsOneWidget);
      expect(find.text('The category cannot change'), findsOneWidget);
      expect(find.text('Delete budget'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      final limit = tester.widget<TextField>(
        find.byKey(const ValueKey('budget-limit')),
      );
      // The field groups the figure it opens with (audit H20).
      expect(limit.controller!.text, '5,000');
    });

    Future<_Recorder> openWithApi(
      WidgetTester tester, {
      Budget? budget,
      Set<String> taken = const {},
      (int, Object?) Function(RequestOptions)? respond,
    }) async {
      final (rec, a) = api(respond ?? (_) => (200, row('9', 'food')));
      usePhone(tester, logical: const Size(360, 900));
      await tester.pumpWidget(
        harness(
          screen: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showBudgetSheet(
                    context,
                    month: DateTime(2026, 10),
                    budget: budget,
                    taken: taken,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [budgetsApiProvider.overrideWithValue(a)],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return rec;
    }

    testWidgets(
      'the alert ring and its words follow the limit and the slider',
      (tester) async {
        await open(tester);
        expect(find.text('Warn me at 80% of the limit'), findsOneWidget);
        expect(find.textContaining('You get a nudge'), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey('budget-limit')),
          '12000',
        );
        await tester.pump();
        expect(find.text('That is ₹9,600.00 of ₹12,000.00.'), findsOneWidget);
        final slider = tester.widget<Slider>(find.byType(Slider));
        slider.onChanged!(50);
        await tester.pump();
        expect(find.text('Warn me at 50% of the limit'), findsOneWidget);
        expect(find.text('That is ₹6,000.00 of ₹12,000.00.'), findsOneWidget);
      },
    );

    testWidgets('choosing a category moves focus to the amount', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('cat-Rent')));
      await tester.pump();
      expect(find.text('Rent'), findsWidgets);
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('budget-limit')),
      );
      expect(field.focusNode!.hasFocus, isTrue);
    });

    testWidgets(
      'a saved budget shows a check on the button before the sheet closes',
      (tester) async {
        final rec = await openWithApi(
          tester,
          budget: budgetOf(row('1', 'food')),
        );
        await tester.tap(find.text('Save'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Saved'), findsOneWidget);
        expect(
          find.text('Edit Food'),
          findsOneWidget,
          reason: 'still open while the check shows',
        );
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();
        expect(find.text('Edit Food'), findsNothing);
        expect(rec.calls.single.method, 'PATCH');
      },
    );

    testWidgets(
      'delete goes through at once and Undo adds the budget back with the same id',
      (tester) async {
        final rec = await openWithApi(
          tester,
          budget: budgetOf(
            row('1', 'food', limit: 700000, alertAt: 70, active: false),
          ),
          respond: (o) => o.method == 'DELETE'
              ? (200, {'id': '1'})
              : (
                  200,
                  row('1', 'food', limit: 700000, alertAt: 70, active: false),
                ),
        );
        await tester.tap(find.text('Delete budget'));
        await tester.pumpAndSettle();
        expect(rec.calls.map((c) => c.method), ['DELETE']);
        expect(find.text('Food budget deleted'), findsOneWidget);
        expect(
          find.text('Edit Food'),
          findsNothing,
          reason: 'no confirmation step, the sheet closes',
        );
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(rec.calls.map((c) => c.method), [
          'DELETE',
          'POST',
        ], reason: 'one create restores it, paused state included');
        expect(rec.calls.last.data, containsPair('id', '1'));
        expect(rec.calls.last.data, containsPair('amount', 700000));
        expect(rec.calls.last.data, containsPair('alertPercent', 70));
        expect(rec.calls.last.data, containsPair('active', false));
      },
    );

    testWidgets('a failed delete keeps the sheet and says why', (tester) async {
      await openWithApi(
        tester,
        budget: budgetOf(row('1', 'food')),
        respond: (_) => (500, null),
      );
      await tester.tap(find.text('Delete budget'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Food'), findsOneWidget);
      expect(find.text('Food budget deleted'), findsNothing);
      expect(find.byIcon(LucideIcons.circleAlert), findsOneWidget);
    });

    testWidgets(
      'saving sends the rupees as paise and the category id, then closes the sheet',
      (tester) async {
        final (rec, a) = api(
          (_) => (201, row('9', 'groceries', limit: 250050)),
        );
        usePhone(tester, logical: const Size(360, 900));
        await tester.pumpWidget(
          harness(
            screen: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () =>
                      showBudgetSheet(context, month: DateTime(2026, 10)),
                  child: const Text('open'),
                ),
              ),
            ),
            brightness: Brightness.light,
            native: FakeNative(),
            extra: [budgetsApiProvider.overrideWithValue(a)],
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('cat-Groceries')));
        await tester.enterText(
          find.byKey(const ValueKey('budget-limit')),
          '2,500.50',
        );
        await tester.pump();
        await tester.tap(find.text('Add budget'));
        // Not pumpAndSettle: it would run past the beat the check holds for. One switch of the button (Motion.base)
        // is short of that beat (420 ms).
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(Motion.base);
        // The check shows on the button for a beat before the sheet closes.
        expect(find.text('Saved'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();
        expect(rec.calls.single.method, 'POST');
        expect(
          rec.calls.single.data,
          containsPair('categoryId', 'cat-groceries'),
        );
        expect(rec.calls.single.data, containsPair('amount', 250050));
        expect(rec.calls.single.data, containsPair('month', '2026-10'));
        expect(
          rec.calls.single.data['id'],
          matches(RegExp(r'^[0-9a-f-]{36}$')),
          reason: 'the app makes the id',
        );
        expect(find.text('New budget'), findsNothing, reason: 'sheet closed');
      },
    );

    testWidgets(
      'a conflict says so, keeps the form, and a retry sends the same id',
      (tester) async {
        final (rec, a) = api(
          (_) => (
            409,
            {
              'code': 'CONFLICT',
              'message':
                  'There is already a budget for this category this month.',
            },
          ),
        );
        usePhone(tester, logical: const Size(360, 900));
        await tester.pumpWidget(
          harness(
            screen: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () =>
                      showBudgetSheet(context, month: DateTime(2026, 10)),
                  child: const Text('open'),
                ),
              ),
            ),
            brightness: Brightness.light,
            native: FakeNative(),
            extra: [budgetsApiProvider.overrideWithValue(a)],
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('cat-Groceries')));
        await tester.enterText(
          find.byKey(const ValueKey('budget-limit')),
          '6000',
        );
        await tester.pump();
        await tester.tap(find.text('Add budget'));
        await tester.pumpAndSettle();
        expect(find.textContaining('already a budget'), findsOneWidget);
        expect(
          find.text('New budget'),
          findsOneWidget,
          reason: 'the form stays',
        );
        await tester.tap(find.text('Add budget'));
        await tester.pumpAndSettle();
        expect(
          rec.calls.map((c) => c.data['id']).toSet(),
          hasLength(1),
          reason: 'the same save retried is the same budget',
        );
      },
    );

    for (final brightness in Brightness.values) {
      testWidgets('fits at 2x text in ${brightness.name}', (tester) async {
        await open(
          tester,
          budget: budgetOf(row('1', 'food')),
          scale: 2,
          brightness: brightness,
        );
        expect(tester.takeException(), isNull);
        await open(tester, scale: 2, brightness: brightness);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('look', () {
    test('the month level follows the total', () {
      expect(monthLevel(0, 0), BudgetLevel.ok);
      expect(monthLevel(1000, 700), BudgetLevel.ok);
      expect(monthLevel(1000, 800), BudgetLevel.near);
      expect(monthLevel(1000, 1001), BudgetLevel.over);
    });

    test('days left counts today and only exists for the current month', () {
      expect(daysLeftIn(DateTime(2026, 10), DateTime(2026, 10, 24)), 8);
      expect(daysLeftIn(DateTime(2026, 10), DateTime(2026, 10, 31)), 1);
      expect(daysLeftIn(DateTime(2026, 9), DateTime(2026, 10, 24)), isNull);
      expect(daysLeftIn(DateTime(2027, 10), DateTime(2026, 10, 24)), isNull);
    });
  });

  group('colour', () {
    // The bar is a graphic (3:1 against its track); the status words use
    // the pill tones whose text pairs are checked in contrast_test.dart.
    double lum(Color c) => c.computeLuminance();
    double ratio(Color a, Color b) {
      final la = lum(a), lb = lum(b);
      final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
      return (hi + 0.05) / (lo + 0.05);
    }

    for (final (name, colors) in [
      ('light', AppColors.light),
      ('dark', AppColors.dark),
    ]) {
      test('past-month bars in Trends are 3:1 against the card in $name', () {
        expect(ratio(colors.heroBar, colors.card), greaterThanOrEqualTo(3.0));
      });

      test('Wants violet is 3:1 against the card in $name', () {
        expect(ratio(colors.want, colors.card), greaterThanOrEqualTo(3.0));
      });

      testWidgets('a budget that is fine is ink, never the income green ($name)', (tester) async {
        late Color ok;
        late AppColors seen;
        await tester.pumpWidget(
          harness(
            screen: Builder(
              builder: (context) {
                ok = budgetColor(context, BudgetLevel.ok);
                seen = context.colors;
                return const SizedBox();
              },
            ),
            brightness: name == 'light' ? Brightness.light : Brightness.dark,
            native: FakeNative(),
          ),
        );
        expect(ok, seen.ink);
        expect(ok, isNot(seen.income));
      });

      test('over and near text stays readable in $name', () {
        expect(
          ratio(colors.expense, colors.card),
          greaterThanOrEqualTo(4.5),
          reason: '"Over by" text on the card',
        );
        expect(
          ratio(colors.onWarningSurface, colors.warningSurface),
          greaterThanOrEqualTo(4.5),
          reason: 'warn pill',
        );
      });
    }
  });
}
