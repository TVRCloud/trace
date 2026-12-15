import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/accounts.dart';
import 'package:trace_money/core/accounts_trend.dart';
import 'package:trace_money/core/api/budgets_api.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/plan_api.dart';
import 'package:trace_money/core/budgets.dart';
import 'package:trace_money/core/categories.dart';
import 'package:trace_money/core/dates.dart';
import 'package:trace_money/core/plan.dart';
import 'package:trace_money/core/recurring.dart';
import 'package:trace_money/core/api/recurring_api.dart' show RecurringSeries;
import 'package:trace_money/features/accounts/accounts_screen.dart';
import 'package:trace_money/features/budgets/budgets_screen.dart';
import 'package:trace_money/features/credit_cards/card_detail_screen.dart';
import 'package:trace_money/features/credit_cards/credit_cards_screen.dart';
import 'package:trace_money/features/plan/breakdown_sheet.dart';
import 'package:trace_money/features/plan/plan_screen.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/fonts.dart';
import 'helpers/harness.dart';
import 'helpers/no_shift.dart';

/// The money screens load without moving anything below their loading regions (`docs/guidelines/states.md`,
/// section 2): each test backs the providers with completers, resolves them one at a time and checks the keyed slots
/// at the first frame, at 350 ms (skeleton shown) and once resolved.

/// A fixed day in the middle of a month, so the plan page is "this month" and the month-end card is not asked.
final _midMonth = DateTime(2026, 12, 10, 10);

/// The first week of a month: the month-end card asks about November.
final _earlyMonth = DateTime(2026, 12, 3, 10);

Account _card(String id, String name, int balance, {int? limit = 15000000}) => Account(
  id: id,
  name: name,
  type: 'credit_card',
  balance: balance,
  card: CardDetails(network: 'visa', lastFour: '4242', creditLimit: limit, billDay: 5, dueDay: 25),
);

final _accounts = [
  const Account(id: 'a1', name: 'HDFC Current', type: 'bank', balance: 12345600),
  const Account(id: 'a2', name: 'Savings', type: 'savings', balance: 5000000),
  _card('c1', 'ICICI Credit Card', -450000),
];

final _twoCards = [_card('c1', 'ICICI Credit Card', -450000), _card('c2', 'Axis Card', -120000, limit: 20000000)];

NetWorthTrend _trend() => NetWorthTrend(
  dates: [for (var i = 0; i < 6; i++) DateTime(2026, 11, 10 + i * 5)],
  values: [100, 120, 90, 150, 170, 180].map((v) => v * 100000).toList(),
);

Map<String, dynamic> planJsonForDbg(DateTime n) => _planJson(n);
Map<String, dynamic> _planJson(DateTime now, {int? left = 1153000}) {
  final ym = '${now.year}-${now.month.toString().padLeft(2, '0')}';
  return {
    'month': ym,
    'period': {'start': '$ym-01', 'end': '$ym-28', 'today': '$ym-10', 'daysLeft': 18, 'partialFrom': null},
    'income': {'plan': 8800000, 'basis': 'set', 'cameIn': 8800000, 'average': 8640000},
    'savings': {'target': 1760000, 'saved': 1200000, 'scheduled': 0, 'setAside': 1760000},
    'spent': {'needs': 3890000, 'wants': 920000, 'savings': 500000, 'unsorted': 0, 'today': 38000},
    'bills': {'total': 0, 'items': <Object?>[]},
    'keptForBudgets': {'total': 0, 'items': <Object?>[]},
    'leftToSpend': left,
    'overBy': null,
    'perDay': 99250,
    'leftToday': 61250,
    'split': {
      'percent': {'needs': 50, 'wants': 30, 'savings': 20},
      'needs': {'target': 4400000, 'spent': 3890000, 'inBudgets': 0, 'billsDue': 0},
      'wants': {'target': 2640000, 'spent': 920000, 'inBudgets': 0, 'billsDue': 0, 'paceSpent': 1703200, 'ahead': null},
      'savings': {'target': 1760000, 'saved': 1200000, 'reached': false},
    },
    'cards': <Object?>[],
    'confidence': {'level': 'good', 'reasons': <String>[], 'waitingCount': 0, 'waitingAmount': 0, 'unsorted': 0},
    'budgets': {'month': ym, 'budgets': <Object?>[]},
  };
}

Budget _budget(String id, String cat, int limit, int spent) => Budget.fromJson({
  'id': id,
  'categoryId': 'cat-$cat',
  'month': '2026-12',
  'amount': limit,
  'alertPercent': 80,
  'rollover': false,
  'active': true,
  'carried': 0,
  'limit': limit,
  'spent': spent,
}, names: {'cat-$cat': cat});

void main() {
  // The real fonts, so lines wrap as they do on the phone (the test font is far wider).
  setUpAll(loadRealFonts);

  for (final scale in [1.0, 2.0]) {
    group('at ${scale}x text', () {
      testWidgets('Accounts: hero, lists, wallet and detail stay put as accounts then the trend arrive', (t) async {
        usePhone(t, logical: const Size(360, 5000));
        final accounts = Completer<List<Account>>();
        final trend = Completer<NetWorthTrend>();
        try {
          await expectNoShift(
            t,
            textScale: scale,
            build: () => harness(
              screen: const AccountsScreen(),
              brightness: Brightness.light,
              textScale: scale,
              native: FakeNative(),
              extra: [
                managedAccountsProvider.overrideWith((ref) => accounts.future),
                accountsTrendProvider.overrideWith((ref) => trend.future),
              ],
            ),
            keys: const [accountsOwnKey, accountsCardsKey, accountsWalletHeaderKey, accountsDetailGapKey],
            resolve: () async {
              accounts.complete(_accounts);
              await t.pump();
              // The trend answers a beat later: its line and range switch fill room that was already held.
              await t.pump(const Duration(milliseconds: 400));
              trend.complete(_trend());
            },
          );
        } on TestFailure catch (e) {
          fail(e.message ?? '$e');
        }
      });

      testWidgets('Credit cards: the cards land under the hero where the skeleton had them', (t) async {
        usePhone(t, logical: const Size(360, 5000));
        final accounts = Completer<List<Account>>();
        await expectNoShift(
          t,
          textScale: scale,
          build: () => harness(
            screen: const CreditCardsScreen(),
            brightness: Brightness.light,
            textScale: scale,
            native: FakeNative(),
            extra: [managedAccountsProvider.overrideWith((ref) => accounts.future)],
          ),
          keys: const [cardsHeroGapKey, cardsSecondTileKey],
          resolve: () async => accounts.complete(_twoCards),
        );
      });

      testWidgets('Card detail: the dues slab and the Edit button land where the skeleton had them', (t) async {
        usePhone(t, logical: const Size(360, 5000));
        final accounts = Completer<List<Account>>();
        await expectNoShift(
          t,
          textScale: scale,
          build: () => harness(
            screen: const CardDetailScreen(accountId: 'c1'),
            brightness: Brightness.light,
            textScale: scale,
            native: FakeNative(),
            extra: [managedAccountsProvider.overrideWith((ref) => accounts.future)],
          ),
          keys: const [cardDetailDuesKey, cardDetailEditKey],
          resolve: () async => accounts.complete(_twoCards),
        );
      });

      for (final early in [false, true]) {
        testWidgets(
          'Plan ${early ? 'in the first week (month-end card asked)' : 'mid month'}: split and tools stay put as the plan, '
          'last month, budgets and bills arrive',
          (t) async {
            usePhone(t, logical: const Size(360, 5000));
            final now = early ? _earlyMonth : _midMonth;
            final plan = Completer<MoneyPlan?>();
            final lastMonth = Completer<MoneyPlan?>();
            final budgets = Completer<List<Budget>>();
            final bills = Completer<List<RecurringSeries>>();
            final thisMonth = DateTime(now.year, now.month);
            await expectNoShift(
              t,
              textScale: scale,
              build: () => harness(
                screen: const PlanScreen(),
                brightness: Brightness.light,
                textScale: scale,
                native: FakeNative(),
                extra: [
                  zonedNowProvider.overrideWith((ref) => now),
                  planProvider.overrideWith((ref, month) => month == thisMonth ? plan.future : lastMonth.future),
                  budgetsProvider.overrideWith((ref, month) => budgets.future),
                  recurringProvider.overrideWith((ref) => bills.future),
                ],
              ),
              keys: const [planSplitGapKey, planToolsHeaderKey, planEndKey],
              resolve: () async {
                plan.complete(MoneyPlan.fromJson(_planJson(now)));
                await t.pump();
                await t.pump(const Duration(milliseconds: 100));
                lastMonth.complete(MoneyPlan.fromJson(_planJson(DateTime(now.year, now.month - 1))));
                await t.pump();
                await t.pump(const Duration(milliseconds: 100));
                budgets.complete([_budget('b1', 'food', 600000, 390000)]);
                await t.pump();
                await t.pump(const Duration(milliseconds: 100));
                bills.complete(<RecurringSeries>[]);
              },
            );
          },
        );
      }

      testWidgets('Plan: a month change keeps the month bar and the page (dimmed) until the month arrives', (t) async {
        usePhone(t, logical: const Size(360, 5000));
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final prev = Completer<MoneyPlan?>();
        await t.pumpWidget(
          harness(
            screen: const PlanScreen(),
            brightness: Brightness.light,
            textScale: scale,
            native: FakeNative(),
            extra: [
              zonedNowProvider.overrideWith((ref) => _midMonth),
              planProvider.overrideWith(
                (ref, month) => month.month == 12
                    ? Future.value(MoneyPlan.fromJson(_planJson(_midMonth)))
                    : prev.future,
              ),
              budgetsProvider.overrideWith((ref, month) async => [_budget('b1', 'food', 600000, 390000)]),
              recurringProvider.overrideWith((ref) async => <RecurringSeries>[]),
            ],
          ),
        );
        await t.pump(const Duration(seconds: 2));
        await t.pump(const Duration(seconds: 2));
        final probe = ShiftProbe(t, const [planSplitGapKey, planToolsHeaderKey, planEndKey])..record('loaded');
        await t.tap(find.byTooltip('Previous month'));
        await t.pump();
        probe.record('next month loading');
        expect(find.byTooltip('Previous month'), findsOneWidget, reason: 'the month bar stays');
        expect(find.text('November 2026'), findsOneWidget);
        await t.pump(const Duration(seconds: 1));
        probe.record('still loading');
        probe.expectStable();
        // The new month's own page may differ (a past month has no per-day line): that is content, not loading.
        prev.complete(MoneyPlan.fromJson(_planJson(DateTime(2026, 11, 10))));
        await t.pump();
        expect(find.byTooltip('Previous month'), findsOneWidget);
      });

      testWidgets('Budgets: the hero and the list stay put as budgets, the plan and categories arrive', (t) async {
        usePhone(t, logical: const Size(360, 5000));
        final budgets = Completer<List<Budget>>();
        final plan = Completer<MoneyPlan?>();
        final cats = Completer<List<Category>>();
        await expectNoShift(
          t,
          textScale: scale,
          build: () => harness(
            screen: const BudgetsScreen(),
            brightness: Brightness.light,
            textScale: scale,
            native: FakeNative(),
            extra: [
              zonedNowProvider.overrideWith((ref) => _midMonth),
              budgetsMonthProvider.overrideWith(_Dec.new),
              budgetsProvider.overrideWith((ref, month) => budgets.future),
              planProvider.overrideWith((ref, month) => plan.future),
              categoriesProvider.overrideWith((ref) => cats.future),
            ],
          ),
          keys: const [budgetsHeroKey, budgetsHeroGapKey],
          resolve: () async {
            budgets.complete([_budget('b1', 'food', 600000, 390000), _budget('b2', 'rent', 1500000, 100000)]);
            await t.pump();
            await t.pump(const Duration(milliseconds: 100));
            plan.complete(MoneyPlan.fromJson(_planJson(_midMonth)));
            await t.pump();
            await t.pump(const Duration(milliseconds: 100));
            cats.complete(categoriesFixture);
          },
        );
      });

      testWidgets('Budgets: a month change keeps the old month, dimmed, until the new one arrives', (t) async {
        usePhone(t, logical: const Size(360, 5000));
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final next = Completer<List<Budget>>();
        await t.pumpWidget(
          harness(
            screen: const BudgetsScreen(),
            brightness: Brightness.light,
            textScale: scale,
            native: FakeNative(),
            extra: [
              zonedNowProvider.overrideWith((ref) => _midMonth),
              budgetsMonthProvider.overrideWith(_Dec.new),
              budgetsProvider.overrideWith(
                (ref, month) => month.month == 12
                    ? Future.value([_budget('b1', 'food', 600000, 390000)])
                    : next.future,
              ),
              planProvider.overrideWith((ref, month) async => null),
            ],
          ),
        );
        await t.pump(const Duration(seconds: 2));
        await t.pump(const Duration(seconds: 2));
        final probe = ShiftProbe(t, const [budgetsHeroKey, budgetsHeroGapKey])..record('loaded');
        final container = ProviderScope.containerOf(t.element(find.byType(BudgetsScreen)));
        container.read(budgetsMonthProvider.notifier).shift(-1);
        await t.pump();
        probe.record('next month loading');
        await t.pump(const Duration(seconds: 1));
        probe.record('still loading');
        expect(find.text('Food'), findsOneWidget, reason: 'the old month stays on screen');
        probe.expectStable();
        next.complete([_budget('b1', 'food', 600000, 100000)]);
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        expect(find.text('Food'), findsOneWidget);
      });
    });
  }

  testWidgets('Accounts: a refresh keeps the layout where it was', (t) async {
    usePhone(t, logical: const Size(360, 5000));
    var round = 0;
    final second = Completer<List<Account>>();
    await t.pumpWidget(
      harness(
        screen: const AccountsScreen(),
        brightness: Brightness.light,
        native: FakeNative(),
        extra: [
          managedAccountsProvider.overrideWith((ref) => round++ == 0 ? Future.value(_accounts) : second.future),
          accountsTrendProvider.overrideWith((ref) async => _trend()),
        ],
      ),
    );
    await t.pump(const Duration(seconds: 2));
    await t.pump(const Duration(seconds: 2));
    final probe = ShiftProbe(t, const [accountsOwnKey, accountsCardsKey, accountsWalletHeaderKey, accountsDetailGapKey])
      ..record('loaded');
    ProviderScope.containerOf(t.element(find.byType(AccountsScreen))).invalidate(managedAccountsProvider);
    await t.pump();
    probe.record('refreshing');
    await t.pump(const Duration(seconds: 1));
    probe.record('still refreshing');
    second.complete(_accounts);
    await t.pump(const Duration(seconds: 1));
    probe.record('refreshed');
    probe.expectStable();
  });

  testWidgets('Breakdown sheet: the receipt waits for the categories and lands once', (t) async {
    usePhone(t, logical: const Size(360, 5000));
    final plan = Completer<MoneyPlan?>();
    final cats = Completer<List<Category>>();
    await t.pumpWidget(
      harness(
        screen: Scaffold(body: PlanBreakdownSheet(month: DateTime(2026, 12))),
        brightness: Brightness.light,
        native: FakeNative(),
        extra: [
          planProvider.overrideWith((ref, month) => plan.future),
          categoriesProvider.overrideWith((ref) => cats.future),
        ],
      ),
    );
    await t.pump(const Duration(milliseconds: 400));
    plan.complete(MoneyPlan.fromJson(_planJson(_midMonth)));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Change take-home pay'), findsNothing, reason: 'still the skeleton while the categories load');
    cats.complete(categoriesFixture);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Change take-home pay'), findsOneWidget);
  });
}

class _Dec extends BudgetsMonth {
  @override
  DateTime build() => DateTime(2026, 12);
}
