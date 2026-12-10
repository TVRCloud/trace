import 'dart:async';

import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/budgets_api.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/budgets.dart';
import 'package:trace_money/core/credit_cards.dart';
import 'package:trace_money/core/api/recurring_api.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/recurring.dart';
import 'package:trace_money/features/plan/plan_figures.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/shared/skeleton.dart' show SkeletonBox;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

Budget budget(String cat, int limit, int spent, {bool active = true}) =>
    Budget.fromJson({
      'id': cat,
      'categoryId': cat,
      'month': '2026-10',
      'amount': limit,
      'alertPercent': 80,
      'rollover': false,
      'active': active,
      'spent': spent,
      'limit': limit,
    });

Account account(String id, int balance, {bool archived = false}) => Account(
  id: id,
  name: id,
  type: 'bank',
  balance: balance,
  archivedAt: archived ? 1700000000000 : null,
);

const _noCards = CreditSummary([]);

/// Plan with the data sources answered by the given futures.
Widget plan({
  Future<List<Budget>>? budgets,
  Future<List<Account>>? accounts,
  Future<CreditSummary>? cards,
  Future<List<RecurringSeries>>? recurring,
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool hidden = false,
  bool disableAnimations = false,
}) => harness(
  screen: const PlanScreen(),
  brightness: brightness,
  textScale: scale,
  disableAnimations: disableAnimations,
  native: FakeNative(),
  extra: [
    budgetsProvider.overrideWith(
      (ref, month) => budgets ?? Future.value(<Budget>[]),
    ),
    accountsProvider.overrideWith(
      (ref) => accounts ?? Future.value(<Account>[]),
    ),
    creditSummaryProvider.overrideWith(
      (ref) => cards ?? Future.value(_noCards),
    ),
    recurringProvider.overrideWith(
      (ref) => recurring ?? Future.value(<RecurringSeries>[]),
    ),
    if (hidden) balanceHiddenProvider.overrideWith(() => _Hidden()),
  ],
);

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

void main() {
  group('figures', () {
    test(
      'budget totals count active budgets only and cap the ring at full',
      () {
        final t = BudgetTotals.of([
          budget('food', 1000, 600),
          budget('fun', 1000, 1400),
          budget('old', 5000, 0, active: false),
        ])!;
        expect((t.planned, t.spent, t.left), (2000, 2000, 0));
        final over = BudgetTotals.of([budget('food', 1000, 1500)])!;
        expect(over.over, isTrue);
        expect(over.used, 1.0);
        expect(over.percent, 150);
        expect(
          BudgetTotals.of([budget('old', 5000, 0, active: false)]),
          isNull,
        );
        expect(BudgetTotals.of(const []), isNull);
      },
    );

    test('account totals skip archived accounts', () {
      final t = AccountTotals.of([
        account('a', 1000),
        account('b', -300),
        account('c', 9999, archived: true),
      ])!;
      expect((t.total, t.count), (700, 2));
      expect(AccountTotals.of([account('c', 1, archived: true)]), isNull);
    });
  });

  group('Plan tab', () {
    testWidgets(
      'lists the four tiles, each with its route, and no Soon rows',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1800));
        await tester.pumpWidget(plan());
        await tester.pumpAndSettle();
        final entries = planGroups.expand((g) => g.entries).toList();
        expect(entries.map((e) => e.title), [
          'Accounts',
          'Budgets',
          'Credit cards',
          'Bills and recurring',
        ]);
        for (final e in entries) {
          expect(find.text(e.title), findsOneWidget, reason: e.title);
          expect(e.ready, isTrue);
        }
        expect(find.text('Soon'), findsNothing);
        String? route(String title) =>
            entries.firstWhere((e) => e.title == title).route;
        expect(route('Accounts'), '/accounts');
        expect(route('Credit cards'), '/plan/credit-cards');
        expect(route('Budgets'), '/plan/budgets');
        expect(route('Bills and recurring'), '/plan/recurring');
      },
    );

    testWidgets('the Bills and recurring tile shows how many are due now', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1800));
      final today = DateTime.now();
      String d(int add) {
        final x = DateTime(today.year, today.month, today.day + add);
        return '${x.year}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';
      }

      RecurringSeries s(String id, String next) => RecurringSeries.fromJson({
        'id': id,
        'type': 'expense',
        'amount': 1000,
        'accountId': 'a',
        'every': 1,
        'unit': 'month',
        'startDate': '2026-01-01',
        'nextDue': next,
      });
      await tester.pumpWidget(
        plan(recurring: Future.value([s('a', d(-1)), s('b', d(0)), s('c', d(5))])),
      );
      await tester.pumpAndSettle();
      expect(find.text('due now'), findsOneWidget);
      expect(find.text('2'), findsWidgets);
    });

    testWidgets(
      'leads with what is left to spend, and the tiles carry live figures',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1400));
        await tester.pumpWidget(
          plan(
            budgets: Future.value([
              budget('food', 1200000, 1010000),
              budget('fun', 400000, 90000),
            ]),
            accounts: Future.value([
              account('a', 12450000),
              account('b', 320000),
              account('x', 1, archived: true),
            ]),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Left to spend in'), findsOneWidget);
        expect(
          find.text('₹5,000'),
          findsNWidgets(2),
          reason: 'hero and the Budgets tile',
        );
        expect(find.text('68%'), findsNWidgets(2));
        expect(
          find.text('₹1,27,700'),
          findsOneWidget,
          reason: 'accounts total without the archived one',
        );
        expect(find.text('2 accounts'), findsOneWidget);
      },
    );

    testWidgets('over budget is said in words, not only in colour', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(
        plan(budgets: Future.value([budget('food', 1200000, 1500000)])),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Over budget in'), findsOneWidget);
      expect(find.text('over budget'), findsOneWidget);
      expect(find.text('₹3,000'), findsNWidgets(2));
    });

    testWidgets('hidden balances show dots, never the figure', (tester) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(
        plan(
          budgets: Future.value([budget('food', 1200000, 1010000)]),
          accounts: Future.value([account('a', 12450000)]),
          hidden: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('₹1,24,500'), findsNothing);
      expect(find.text('₹1,900'), findsNothing);
      expect(find.text('••••'), findsWidgets);
    });

    testWidgets('with nothing set up the hero invites a budget', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(plan());
      await tester.pumpAndSettle();
      expect(find.text('Plan your month'), findsOneWidget);
      expect(
        find.text('Banks, cards, cash and wallets'),
        findsOneWidget,
        reason: 'tiles fall back to their subtitle',
      );
    });

    testWidgets('while loading, placeholders stand in and nothing throws', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1400));
      final never = Completer<List<Budget>>();
      await tester.pumpWidget(
        plan(
          budgets: never.future,
          accounts: Completer<List<Account>>().future,
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(SkeletonBox), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a failed load says so with Retry, never the invite', (tester) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(
        plan(
          budgets: Future.delayed(
            Duration.zero,
            () => throw const ApiException(code: 'X', message: 'm'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Plan your month'), findsNothing);
      expect(find.text("Couldn't load your budgets"), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      // The Budgets tile says it failed; the other tiles keep their plain subtitle.
      expect(find.text("Couldn't load"), findsOneWidget);
    });

    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('fits at ${scale}x text in ${brightness.name}', (
          tester,
        ) async {
          usePhone(tester);
          await tester.pumpWidget(
            plan(
              budgets: Future.value([budget('food', 1200000, 1010000)]),
              accounts: Future.value([account('a', 12450000)]),
              brightness: brightness,
              scale: scale,
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Accounts'), findsOneWidget);
        });
      }
    }

    testWidgets('the credit cards tile shows what is owed on the cards', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1400));
      final due = CreditSummary([
        CardSummary(
          account: const Account(
            id: 'c1',
            name: 'Axis Magnus',
            type: 'credit_card',
            balance: -5400000,
            card: CardDetails(creditLimit: 15000000, billDay: 5, dueDay: 25),
          ),
          today: DateTime(2026, 11, 20),
        ),
      ]);
      await tester.pumpWidget(plan(cards: Future.value(due)));
      await tester.pumpAndSettle();
      expect(find.text('owed on cards'), findsOneWidget);
      expect(find.text('36%'), findsWidgets);
    });

    testWidgets('with animations removed everything is there at once', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(
        plan(
          budgets: Future.value([budget('food', 1200000, 1010000)]),
          disableAnimations: true,
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Left to spend in'), findsOneWidget);
    });
  });
}
