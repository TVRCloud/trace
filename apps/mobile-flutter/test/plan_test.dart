import 'dart:async';

import 'package:trace_money/core/api/bills_api.dart';
import 'package:trace_money/core/bills.dart';
import 'package:trace_money/core/accounts.dart';
import 'package:trace_money/core/api/accounts_api.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/budgets_api.dart';
import 'package:trace_money/core/api/cash_api.dart';
import 'package:trace_money/core/api/credit_cards_api.dart';
import 'package:trace_money/core/api/forecast_api.dart';
import 'package:trace_money/core/forecast.dart';
import 'package:trace_money/core/api/goals_api.dart';
import 'package:trace_money/core/api/notifications_api.dart';
import 'package:trace_money/core/budgets.dart';
import 'package:trace_money/core/cash.dart';
import 'package:trace_money/core/credit_cards.dart';
import 'package:trace_money/core/api/holdings_api.dart';
import 'package:trace_money/core/holdings.dart';
import 'package:trace_money/core/goals.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/notifications.dart';
import 'package:trace_money/core/api/loans_api.dart';
import 'package:trace_money/core/api/net_worth_api.dart';
import 'package:trace_money/core/api/subscriptions_api.dart';
import 'package:trace_money/core/loans.dart';
import 'package:trace_money/core/api/sinking_funds_api.dart';
import 'package:trace_money/core/net_worth.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/sinking_funds.dart';
import 'package:trace_money/core/subscriptions.dart';
import 'package:trace_money/core/api/tax_api.dart';
import 'package:trace_money/core/tax.dart';
import 'package:trace_money/features/plan/plan_figures.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/shared/widgets.dart' show Skeleton;
import 'package:trace_money/core/anomalies.dart';
import 'package:trace_money/core/api/weekly_review_api.dart';
import 'package:trace_money/core/weekly_review.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart' show taxJson;
import 'helpers/harness.dart';
import 'spend_limit_test.dart' show homeWith, limitJson;

Budget budget(String cat, int limit, int spent, {bool active = true}) =>
    Budget.fromJson({
      '_id': cat,
      'category': cat,
      'month': 10,
      'year': 2026,
      'limitAmount': limit,
      'alertAt': 80,
      'rollover': false,
      'isActive': active,
      'spent': spent,
      'effectiveLimit': limit,
    });

SavingsGoal goal(String name, int target, int saved, {bool done = false}) =>
    SavingsGoal(
      id: name,
      name: name,
      targetAmount: target,
      savedAmount: saved,
      isCompleted: done,
      icon: '🎯',
    );

ManagedAccount account(String id, int balance, {bool archived = false}) =>
    ManagedAccount.fromJson({
      '_id': id,
      'name': id,
      'type': 'bank',
      'balance': balance,
      'currency': 'INR',
      if (archived) 'isArchived': true,
    });

final _noCards = CreditSummary.fromJson({
  'totalPayableStatementDue': 0,
  'totalUnbilledUsage': 0,
  'totalCreditExposure': 0,
  'totalAvailableCredit': 0,
  'cards': <Object>[],
});

/// Plan with the data sources answered by the given futures.
Widget plan({
  Future<List<Budget>>? budgets,
  Future<List<ManagedAccount>>? accounts,
  Future<List<SavingsGoal>>? goals,
  Future<CreditSummary>? cards,
  Future<List<Loan>>? loans,
  Future<FundsResult>? funds,
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool hidden = false,
  HomeData? home,
  int anomalies = 0,
}) => harness(
  screen: const PlanScreen(),
  home: home,
  brightness: brightness,
  textScale: scale,
  native: FakeNative(),
  extra: [
    budgetsProvider.overrideWith(
      (ref, month) => budgets ?? Future.value(<Budget>[]),
    ),
    managedAccountsProvider.overrideWith(
      (ref) => accounts ?? Future.value(<ManagedAccount>[]),
    ),
    goalsProvider.overrideWith(
      () => _Goals(goals ?? Future.value(<SavingsGoal>[])),
    ),
    notificationsApiProvider.overrideWithValue(_noAlerts),
    creditSummaryProvider.overrideWith(
      (ref) => cards ?? Future.value(_noCards),
    ),
    subscriptionsProvider.overrideWith((ref) => Future.value(<Subscription>[])),
    loansProvider.overrideWith(() => _Loans(loans ?? Future.value(<Loan>[]))),
    sinkingFundsProvider.overrideWith(
      () => _Funds(funds ?? Future.value(_noFunds)),
    ),
    holdingsApiProvider.overrideWithValue(HoldingsApi((m, p, {body, idempotencyKey}) async => {'holdings': <Object>[]})),
    billsProvider.overrideWith((ref) => Future.value(_noBills)),
    forecastApiProvider.overrideWithValue(_noForecast),
    weeklyReviewProvider.overrideWith((ref, week) => Future.value(_noWeek)),
    taxSummaryProvider.overrideWith((ref, fy) => Future.value(_noTax)),
    anomalyOpenCountProvider.overrideWith((ref) => Future.value(anomalies)),
    if (hidden) balanceHiddenProvider.overrideWith(() => _Hidden()),
  ],
);

/// An empty inbox, so the Plan bell has no network to wait on.
final _noAlerts = NotificationsApi(
  (method, path, {body, idempotencyKey}) async => {
    'items': [],
    'total': 0,
    'unreadCount': 0,
  },
);

class _Loans extends LoansNotifier {
  _Loans(this._f);
  final Future<List<Loan>> _f;
  @override
  Future<List<Loan>> build() => _f;
}

class _Funds extends SinkingFundsNotifier {
  _Funds(this._f);
  final Future<FundsResult> _f;
  @override
  Future<FundsResult> build() => _f;
}

const _noFunds = FundsResult(
  funds: [],
  totals: FundTotals(
    count: 0,
    targetAmount: 0,
    savedAmount: 0,
    remaining: 0,
    monthlyNeeded: 0,
  ),
);

class _Goals extends GoalsNotifier {
  _Goals(this._f);
  final Future<List<SavingsGoal>> _f;
  @override
  Future<List<SavingsGoal>> build() => _f;
}

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

const _noBills = BillsResult(bills: [], settings: BillSettings(), days: 14);

/// A week with nothing in it, so the weekly review tile has no network to wait on.
/// A year with nothing counted, so the Tax tile shows its plain subtitle and the tab has no network to wait on.
final _noTax = TaxSummary.fromJson(taxJson(empty: true));

final _noWeek = WeeklyReview.fromJson({
  'week': {'startDate': '2026-10-12', 'endDate': '2026-10-18'},
  'totals': <String, Object?>{},
});

void main() {
  group('Unusual spending tile', () {
    testWidgets('says how many alerts wait', (tester) async {
      usePhone(tester, logical: const Size(360, 3000));
      await tester.pumpWidget(plan(anomalies: 2));
      await tester.pumpAndSettle();
      expect(find.text('Unusual spending'), findsOneWidget);
      expect(find.text('to check'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Unusual spending, 2 to check')),
        findsOneWidget,
      );
    });

    testWidgets('says nothing to check when none wait, and is a ready tool', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 3000));
      await tester.pumpWidget(plan());
      await tester.pumpAndSettle();
      expect(find.text('nothing to check'), findsOneWidget);
      expect(
        planGroups
            .expand((g) => g.entries)
            .firstWhere((e) => e.title == 'Unusual spending')
            .route,
        '/plan/anomalies',
      );
    });
  });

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

    test('the goal on the tile is the unfinished one closest to done', () {
      final g = nearestGoal([
        goal('a', 100, 10),
        goal('b', 100, 80),
        goal('c', 100, 100, done: true),
      ])!;
      expect(g.name, 'b');
      expect(nearestGoal([goal('c', 100, 100, done: true)]), isNull);
    });
  });

  group('Plan tab', () {
    testWidgets('lists every section, each with its route', (tester) async {
      usePhone(tester, logical: const Size(360, 1800));
      await tester.pumpWidget(plan());
      await tester.pumpAndSettle();
      for (final g in planGroups) {
        expect(find.text(g.header), findsOneWidget);
        for (final e in g.entries) {
          expect(find.text(e.title), findsOneWidget, reason: e.title);
        }
      }
      final notReady = planGroups
          .expand((g) => g.entries)
          .where((e) => !e.ready)
          .length;
      expect(
        find.text('Soon'),
        findsNWidgets(notReady),
        reason: 'a tool without a route says Soon',
      );
      String? route(String title) => planGroups
          .expand((g) => g.entries)
          .firstWhere((e) => e.title == title)
          .route;
      expect(route('Accounts'), '/accounts');
      expect(route('Credit cards'), '/plan/credit-cards');
      expect(route('Budgets'), '/plan/budgets');
      expect(route('Goals'), '/plan/goals');
      expect(route('Sinking funds'), '/plan/funds');
      expect(route('Spend limit'), '/plan/spend-limit');
      expect(route('Loans'), '/plan/loans');
      expect(route('Recurring'), '/plan/recurring');
      expect(route('Subscriptions'), '/plan/subscriptions');
      expect(route('Analytics'), '/plan/analytics');
      expect(route('Net worth'), '/plan/net-worth');
    });

    testWidgets('the Sinking funds tile shows what to set aside each month', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1600));
      SinkingFund fund(String id, int target, int saved, int suggested) =>
          SinkingFund.fromJson({
            '_id': id,
            'name': id,
            'targetAmount': target,
            'savedAmount': saved,
            'dueDate': DateTime.now()
                .add(const Duration(days: 180))
                .toUtc()
                .toIso8601String(),
            'remaining': target - saved,
            'percent': saved * 100 ~/ target,
            'monthsLeft': 6,
            'suggestedMonthly': suggested,
            'status': 'on_track',
          });
      final funds = [
        fund('a', 2400000, 1200000, 200000),
        fund('b', 600000, 100000, 50000),
      ];
      await tester.pumpWidget(
        plan(
          funds: Future.value(
            FundsResult(
              funds: funds,
              totals: const FundTotals(
                count: 2,
                targetAmount: 3000000,
                savedAmount: 1300000,
                remaining: 1700000,
                monthlyNeeded: 250000,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sinking funds'), findsOneWidget);
      expect(find.text('a month to set aside'), findsOneWidget);
      expect(find.text('₹2,500'), findsOneWidget);
    });

    testWidgets(
      'the Sinking funds tile keeps its plain line before there are funds',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1600));
        await tester.pumpWidget(plan());
        await tester.pumpAndSettle();
        expect(find.text('Set money aside for yearly costs'), findsOneWidget);
        expect(find.text('a month to set aside'), findsNothing);
      },
    );

    testWidgets('the Spend limit tile shows what is left today', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(plan(home: homeWith(limitJson())));
      await tester.pumpAndSettle();
      expect(find.text('Spend limit'), findsOneWidget);
      expect(find.text('left today'), findsOneWidget);
      expect(find.text('₹600'), findsOneWidget);
    });

    testWidgets('the Spend limit tile says not set before a limit exists', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(plan(home: homeWith(null)));
      await tester.pumpAndSettle();
      expect(find.text('not set'), findsOneWidget);
    });

    testWidgets(
      'the Loans tile shows what you are owed once there are open loans',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1400));
        Loan loan(String id, String dir, int remaining) => Loan.fromJson({
          '_id': id,
          'direction': dir,
          'counterparty': id,
          'principalAmount': 1000000,
          'remainingAmount': remaining,
          'startDate': DateTime(2026, 1, 1).toUtc().toIso8601String(),
          'isSettled': false,
        });
        await tester.pumpWidget(
          plan(
            loans: Future.value([
              loan('a', 'given', 800000),
              loan('b', 'received', 300000),
            ]),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('owed to you'), findsOneWidget);
        expect(
          find.text('₹5,000'),
          findsOneWidget,
          reason: '8,000 owed to you less 3,000 you owe',
        );
      },
    );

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
            goals: Future.value([goal('Trip to Goa', 5000000, 1250000)]),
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
        expect(find.textContaining('Trip to Goa'), findsOneWidget);
        expect(find.text('25%'), findsOneWidget);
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
          accounts: Completer<List<ManagedAccount>>().future,
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(Skeleton), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a failed load falls back to the plain tiles', (tester) async {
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
      expect(find.text('Plan your month'), findsOneWidget);
      expect(find.text('Monthly limits by category'), findsOneWidget);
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
              goals: Future.value([goal('Trip to Goa', 5000000, 1250000)]),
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

    testWidgets('the credit cards tile shows what is due on the cards', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1400));
      final due = CreditSummary.fromJson({
        'totalPayableStatementDue': 3600000,
        'totalUnbilledUsage': 1800000,
        'totalCreditExposure': 5400000,
        'totalAvailableCredit': 9600000,
        'cards': [
          {
            'accountId': 'c1',
            'name': 'Axis Magnus',
            'balance': 5400000,
            'unbilledUsage': 1800000,
            'payableStatementDue': 3600000,
            'creditLimit': 15000000,
            'utilization': 36.0,
            'nextDueDate': DateTime.now().toUtc().toIso8601String(),
            'daysUntilDue': 3,
            'isOverdue': false,
            'status': 'closed',
          },
        ],
      });
      await tester.pumpWidget(plan(cards: Future.value(due)));
      await tester.pumpAndSettle();
      expect(find.text('due on cards'), findsOneWidget);
      expect(find.text('36%'), findsWidgets);
    });

    testWidgets('with animations removed everything is there at once', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(
        harness(
          screen: const PlanScreen(),
          brightness: Brightness.light,
          disableAnimations: true,
          native: FakeNative(),
          extra: [
            budgetsProvider.overrideWith(
              (ref, m) => Future.value([budget('food', 1200000, 1010000)]),
            ),
            managedAccountsProvider.overrideWith(
              (ref) => Future.value(<ManagedAccount>[]),
            ),
            goalsProvider.overrideWith(
              () => _Goals(Future.value(<SavingsGoal>[])),
            ),
            notificationsApiProvider.overrideWithValue(_noAlerts),
            creditSummaryProvider.overrideWith((ref) => Future.value(_noCards)),
            subscriptionsProvider.overrideWith(
              (ref) => Future.value(<Subscription>[]),
            ),
            loansProvider.overrideWith(() => _Loans(Future.value(<Loan>[]))),
            sinkingFundsProvider.overrideWith(
              () => _Funds(Future.value(_noFunds)),
            ),
    holdingsApiProvider.overrideWithValue(HoldingsApi((m, p, {body, idempotencyKey}) async => {'holdings': <Object>[]})),
            billsProvider.overrideWith((ref) => Future.value(_noBills)),
            weeklyReviewProvider.overrideWith(
              (ref, week) => Future.value(_noWeek),
            ),
            taxSummaryProvider.overrideWith((ref, fy) => Future.value(_noTax)),
            anomalyOpenCountProvider.overrideWith((ref) => Future.value(0)),
            cashApiProvider.overrideWithValue(
              CashApi((m, p, {body, idempotencyKey}) async => _noCashDoc),
            ),
            forecastApiProvider.overrideWithValue(_noForecast),
            netWorthApiProvider.overrideWithValue(
              NetWorthApi((m, p, {body, idempotencyKey}) async => _noWorth),
            ),
          ],
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Left to spend in'), findsOneWidget);
    });
  });
}

/// A forecast with no accounts behind it, so the Forecast tile shows its plain subtitle.
final _noForecast = ForecastApi(
  (method, path, {body, idempotencyKey}) async => {
    'points': <Object>[],
    'inputs': {'accounts': 0},
  },
);

/// A server with no cash account yet.
const _noWorth = {'assets': 0, 'liabilities': 0, 'netWorth': 0};

const _noCashDoc = {
  'account': null,
  'lowBalanceAt': 50000,
  'lowBalanceIsDefault': true,
  'isLow': false,
  'last30Days': {'withdrawn': 0, 'withdrawals': 0, 'spent': 0},
  'recentWithdrawals': <Object>[],
};
