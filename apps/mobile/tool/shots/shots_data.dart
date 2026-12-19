// One believable, consistent set of data for every picture in tool/shots: the same accounts, categories, month
// figures, review count (5 = 2 to check + 3 that could not be matched) and plan on every screen, sheet and device.
// Used by audit_shots_test.dart and adaptive_shots_test.dart. Variants: Needs you empty, no accounts, a long ledger.
import 'dart:convert';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:trace_money/core/accounts.dart';
import 'package:trace_money/core/api/models.dart' show Category, MonthlyStats, Settings, SplitPercent, Summary, TransactionPage;
import 'package:trace_money/core/api/overview_api.dart';
import 'package:trace_money/core/api/recurring_api.dart';
import 'package:trace_money/core/api/review_models.dart';
import 'package:trace_money/core/api/trends_api.dart';
import 'package:trace_money/core/api/weekly_review_api.dart';
import 'package:trace_money/core/budgets.dart';
import 'package:trace_money/core/categories.dart';
import 'package:trace_money/core/currencies.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/notifications.dart' show notificationsApiProvider;
import 'package:trace_money/core/plan.dart';
import 'package:trace_money/core/api/plan_api.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/recurring.dart';
import 'package:trace_money/core/spend_trend.dart';
import 'package:trace_money/core/weekly_review.dart';
import 'package:trace_money/features/trends/trends_provider.dart';

import '../../test/budgets_test.dart' as budgets;
import '../../test/credit_cards_test.dart' as cards;
import '../../test/helpers/fake_notifications.dart';
import '../../test/helpers/fixtures.dart';
import '../../test/money_plan_test.dart' as money_plan;
import '../../test/recurring_test.dart' as recurring;
import '../../test/trends_test.dart' as trends;
import '../../test/weekly_review_test.dart' as weekly;

/// Cards: ICICI (acc2) and Axis Magnus (c1) beside the HDFC savings account.
final shotsAccounts = [...accountsFixture, cards.card()];

/// This month so far: needs 38,900 + wants 9,200 + not sorted 1,450 (the plan's own figures), as ₹49,550.
const shotsMonthSpent = 4955000;
const shotsMonthIncome = 8800000;
const shotsReviewCount = 5;

/// What the month sheet and Home's spending card list (they add up to [shotsMonthSpent]).
const shotsByCategory = <({String category, int total})>[
  (category: 'Rent', total: 1500000),
  (category: 'Groceries', total: 1190000),
  (category: 'Bills', total: 1200000),
  (category: 'Food', total: 520000),
  (category: 'Shopping', total: 400000),
  (category: 'Other', total: 145000),
];

Summary shotsSummary() => Summary(
  accounts: shotsAccounts,
  stats: const MonthlyStats(
    income: shotsMonthIncome,
    expense: shotsMonthSpent,
    net: shotsMonthIncome - shotsMonthSpent,
  ),
);

Category _cat(String id, String kind, String name, String icon, String color, int order, [String? bucket]) =>
    Category(id: id, kind: kind, name: name, icon: icon, color: color, sortOrder: order, bucket: bucket);

final shotsCategories = <Category>[
  _cat('cat-food', 'expense', 'Food', 'utensils', 'amber', 0, 'want'),
  _cat('cat-groceries', 'expense', 'Groceries', 'basket', 'green', 1, 'need'),
  _cat('cat-rent', 'expense', 'Rent', 'home', 'indigo', 2, 'need'),
  _cat('cat-bills', 'expense', 'Bills', 'receipt', 'yellow', 3, 'need'),
  _cat('cat-transport', 'expense', 'Transport', 'car', 'blue', 4, 'need'),
  _cat('cat-shopping', 'expense', 'Shopping', 'bag', 'purple', 5, 'want'),
  _cat('cat-fun', 'expense', 'Entertainment', 'film', 'pink', 6, 'want'),
  _cat('cat-health', 'expense', 'Health', 'heart', 'red', 7),
  _cat('cat-salary', 'income', 'Salary', 'briefcase', 'green', 8),
  _cat('cat-refund', 'income', 'Refunds', 'arrow-down', 'teal', 9),
];

/// Loaded settings (the API answers them on a real phone): the Plan sheet and Settings read these.
const shotsSettings = Settings(
  weeklyLimit: 500000,
  monthlyIncome: shotsMonthIncome,
  split: SplitPercent(needs: 50, wants: 30, savings: 20),
  currencyLocked: true,
  updatedAt: 1790404441000,
);

Map<String, dynamic> _json(Object o) => Map<String, dynamic>.from(jsonDecode(jsonEncode(o)) as Map);

Object? shotsPlanJson() {
  final p = money_plan.planJson(waiting: shotsReviewCount);
  // Today's spending agrees with Home's week bars (₹400).
  (p['spent'] as Map)['today'] = 40000;
  p['leftToday'] = (p['perDay'] as int) - 40000;
  return p;
}

Map<String, dynamic> shotsOverview({int reviewCount = shotsReviewCount}) {
  final o = overviewJson(reviewCount: reviewCount, monthSpent: shotsMonthSpent);
  (o['month'] as Map<String, dynamic>)['income'] = shotsMonthIncome;
  o['byCategory'] = [
    for (final (id, spent) in const [
      ('cat-rent', 1500000),
      ('cat-groceries', 1190000),
      ('cat-bills', 1200000),
      ('cat-food', 520000),
      ('cat-shopping', 400000),
    ])
      {'categoryId': id, 'spent': spent},
  ];
  // The summary of the same plan Plan draws, so Home's hero and Plan agree.
  final plan = shotsPlanJson()! as Map<String, dynamic>;
  o['plan'] = {
    'leftToSpend': plan['leftToSpend'],
    'perDay': plan['perDay'],
    'leftToday': plan['leftToday'],
    'daysLeft': (plan['period'] as Map)['daysLeft'],
    'basis': (plan['income'] as Map)['basis'],
    'confidence': plan['confidence'],
    'wants': {'target': 2640000, 'spent': 920000},
  };
  return o;
}

/// The Home bundle. [rows] are the newest transactions (Home lists 5).
HomeData shotsHome({int reviewCount = shotsReviewCount, bool noAccounts = false, bool noTransactions = false}) =>
    HomeData.fromJson({
      'overview': shotsOverview(reviewCount: reviewCount),
      'accounts': noAccounts ? <Object>[] : [for (final a in shotsAccounts) _json(a)],
      'categories': [for (final c in shotsCategories) _json(c)],
      'latest': noTransactions ? <Object>[] : ledgerJson(),
    });

final shotsInbox = Inbox.fromJson(inboxJson());
final shotsEmptyInbox = Inbox.fromJson({'needsReview': <Object>[], 'couldntMatch': <Object>[]});

/// 36 transactions, newest first, for a list that scrolls past the dock.
List<Map<String, dynamic>> longLedgerJson() {
  final base = ledgerJson();
  const payees = ['Swiggy', 'Zomato', 'Uber', 'BigBasket', 'Airtel', 'Amazon', 'Starbucks', 'Apollo Pharmacy'];
  const cats = ['cat-food', 'cat-food', 'cat-transport', 'cat-groceries', 'cat-bills', 'cat-shopping', 'cat-food', 'cat-health'];
  final out = [...base];
  var at = DateTime.fromMillisecondsSinceEpoch(base.last['occurredAt'] as int);
  for (var i = 0; i < 31; i++) {
    at = at.subtract(Duration(hours: 20 + (i % 5) * 7));
    final ymd = '${at.year}-${at.month.toString().padLeft(2, '0')}-${at.day.toString().padLeft(2, '0')}';
    out.add({
      ...base[1],
      'id': 'x$i',
      'amount': 18000 + (i * 7300) % 190000,
      'payee': payees[i % payees.length],
      'categoryId': cats[i % cats.length],
      'occurredAt': at.millisecondsSinceEpoch,
      'localDate': ymd,
      'source': i % 3 == 0 ? 'manual' : 'sms',
    });
  }
  return out;
}

Future<TransactionPage> longFetch({
  String? cursor,
  required int limit,
  String? type,
  String? accountId,
  String? search,
  String? categoryId,
  DateTime? dateFrom,
  DateTime? dateTo,
}) async {
  final all = longLedgerJson().where((m) => type == null || m['type'] == type).toList();
  final start = cursor == null ? 0 : all.indexWhere((m) => m['id'] == cursor) + 1;
  final page = all.skip(start).take(limit).toList();
  final more = start + page.length < all.length;
  return TransactionPage.fromJson({'items': page, 'nextCursor': more ? page.last['id'] : null});
}

class _FixedSettings extends SettingsController {
  @override
  Future<Settings?> build() async => shotsSettings;
}

/// Overrides every route, sheet and tablet picture shares (they come after the harness defaults and win).
List<Override> shotsData() {
  final spend = SpendTrend.fromOverview(Overview.fromJson(shotsOverview()));
  return [
    settingsProvider.overrideWith(_FixedSettings.new),
    categoriesProvider.overrideWith((ref) async => shotsCategories),
    accountsProvider.overrideWith((ref) async => shotsAccounts),
    spendTrendProvider.overrideWith((ref) async => spend),
    planProvider.overrideWith((ref, month) async => MoneyPlan.fromJson(shotsPlanJson())),
    managedAccountsProvider.overrideWith((ref) async => shotsAccounts),
    budgetsProvider.overrideWith(
      (ref, month) async => [
        budgets.budgetOf(budgets.row('1', 'food', limit: 500000, spent: 120000)),
        budgets.budgetOf(budgets.row('2', 'transport', limit: 300000, spent: 260000)),
        budgets.budgetOf(budgets.row('3', 'shopping', limit: 400000, spent: 530000)),
      ],
    ),
    recurringProvider.overrideWith(
      (ref) async => [
        RecurringSeries.fromJson(recurring.seriesJson('r1', nextDue: recurring.day(1), payee: 'Netflix')),
        RecurringSeries.fromJson(recurring.seriesJson('r2', nextDue: recurring.day(6), payee: 'Rent', amount: 1500000)),
        RecurringSeries.fromJson(
          recurring.seriesJson('r3', nextDue: recurring.day(12), payee: 'Salary', amount: 8000000, type: 'income', autoPost: true),
        ),
        RecurringSeries.fromJson(recurring.seriesJson('r4', nextDue: recurring.day(20), payee: 'Gym', paused: true)),
      ],
    ),
    trendsProvider.overrideWith((ref, q) async => Trends.fromJson(trends.trendsJson(months: q.months, selected: q.period))),
    weeklyReviewProvider.overrideWith((ref, week) async => WeeklyReview.fromJson(weekly.weeklyJson())),
    notificationsApiProvider.overrideWithValue(
      FakeNotificationsApi(
        unread: true,
        pages: [
          [
            notificationJson(id: 'n1', title: 'Rent is due tomorrow'),
            notificationJson(id: 'n2', kind: 'budget_near', title: 'Food budget at 80%', body: '10 days left.', link: '/plan', data: {'spent': 400000, 'limit': 500000}),
            notificationJson(id: 'n3', kind: 'review_digest', title: '$shotsReviewCount payments to check', body: "Trace wasn't sure about these.", link: '/review', data: null, readAt: 1),
          ],
        ],
      ),
    ),
  ];
}

/// Overrides with the last one for each provider kept (a container refuses two for the same provider), so a picture
/// can start from the harness defaults and replace some of them.
// ignore: invalid_use_of_visible_for_testing_member, tooling that lives in tool/, not test/
List<Override> shotsMerge(List<Override> all) => {for (final o in all) o.origin: o}.values.toList();
