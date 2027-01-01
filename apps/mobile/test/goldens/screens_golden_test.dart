// Local-only pictures of the main screens (the before-state for a navigation or layout change). Not run in CI: the
// pictures depend on the machine's font rasteriser.
//
//   flutter test --tags goldens                       compare with the committed PNGs
//   flutter test --tags goldens --update-goldens      redraw them after an intended visual change
//   flutter test --exclude-tags goldens               everything else
//
// Every screen is drawn at 1x and 2x text, light and dark, with real fonts and a fixed clock (Friday 20 Nov 2026) and
// fixed data, so a picture changes only when the screen does. PNGs are in test/goldens/screens/.
@Tags(['goldens'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/accounts.dart' show managedAccountsProvider;
import 'package:trace_money/core/api/models.dart' show TransactionPage;
import 'package:trace_money/core/api/overview_api.dart';
import 'package:trace_money/core/api/plan_api.dart';
import 'package:trace_money/core/api/recurring_api.dart';
import 'package:trace_money/core/api/weekly_review_api.dart';
import 'package:trace_money/core/budgets.dart';
import 'package:trace_money/core/dates.dart' show clockProvider, zonedNowProvider;
import 'package:trace_money/core/notifications.dart' show notificationsApiProvider;
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/offload.dart';
import 'package:trace_money/core/plan.dart';
import 'package:trace_money/core/recurring.dart';
import 'package:trace_money/core/spend_trend.dart';
import 'package:trace_money/core/weekly_review.dart';
import 'package:trace_money/features/accounts/account_sheet.dart';
import 'package:trace_money/features/accounts/accounts_screen.dart';
import 'package:trace_money/features/activity/activity_screen.dart';
import 'package:trace_money/features/activity/ledger_detail_sheet.dart';
import 'package:trace_money/features/budgets/budgets_screen.dart';
import 'package:trace_money/features/credit_cards/credit_cards_screen.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/features/notifications/notification_settings_screen.dart';
import 'package:trace_money/features/notifications/notifications_screen.dart';
import 'package:trace_money/core/native/push_native.dart' show PushPermission;
import 'package:trace_money/core/prefs.dart' show BoolPref;
import 'package:trace_money/core/push.dart';
import '../helpers/fake_push.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/features/recurring/recurring_screen.dart';
import 'package:trace_money/features/review/review_screen.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/features/trends/trends_provider.dart';
import 'package:trace_money/features/trends/trends_screen.dart';
import 'package:trace_money/core/api/trends_api.dart';
import 'package:trace_money/features/weekly_review/weekly_review_screen.dart';
import 'package:trace_money/shared/menu.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../budgets_test.dart' as budgets;
import '../credit_cards_test.dart' as cards;
import '../helpers/fake_native.dart';
import '../helpers/fake_notifications.dart';
import '../helpers/fixtures.dart';
import '../helpers/fonts.dart';
import '../helpers/harness.dart';
import '../ledger_receipt_test.dart' as receipt;
import '../money_plan_test.dart' as money_plan;
import '../recurring_test.dart' as recurring;
import '../trends_test.dart' as trends;
import '../weekly_review_test.dart' as weekly;

/// The clock every picture is drawn at.
final _now = DateTime(2026, 11, 20, 12);

String _ymd(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// `GET /api/overview` for [_now]: [overviewJson] is relative to the real clock, so it is rebuilt on the fixed one.
Map<String, dynamic> _overview() {
  final today = DateTime(_now.year, _now.month, _now.day);
  final monday = today.subtract(Duration(days: today.weekday - DateTime.monday));
  final spends = [0, 42000, 18000, 96000, 0, 31000, 12000, 54000, 8000, 0, 22000, 160000, 47000, 9000, 0, 36000, 71000, 15000, 28000, 40000];
  final monthSpent = spends.fold<int>(0, (a, b) => a + b);
  return {
    // Something unread: the bell on Home shows its dot.
    'hasUnread': true,
    'today': _ymd(today),
    'week': {
      'from': _ymd(monday),
      'spent': 40000 + 71000 + 15000 + 28000,
      'income': 0,
      'previousSpent': 180000,
      'days': [
        for (var i = 0; i < 7; i++)
          {
            'date': _ymd(monday.add(Duration(days: i))),
            'spent': i <= today.weekday - 1 ? spends[today.day - today.weekday + i] : 0,
            'future': monday.add(Duration(days: i)).isAfter(today),
          },
      ],
    },
    'month': {
      'from': _ymd(DateTime(today.year, today.month)),
      'spent': monthSpent,
      'income': 8000000,
      'previousSpent': 900000,
      'usualDay': monthSpent ~/ today.day,
      'days': [for (var d = 1; d <= today.day; d++) {'date': _ymd(DateTime(today.year, today.month, d)), 'spent': spends[d - 1], 'future': false}],
    },
    'byCategory': [
      {'categoryId': 'cat-rent', 'spent': 1500000},
      {'categoryId': 'cat-food', 'spent': 845050},
    ],
    'recent': [
      for (final (i, t) in const [
        ('l1', 'income', 571020, 'Eva Novak'),
        ('l2', 'expense', 12455, 'Multiplex'),
        ('l3', 'expense', 32896, 'Nike Store'),
      ].indexed)
        {
          'id': t.$1,
          'type': t.$2,
          'amount': t.$3,
          'accountId': 'acc1',
          'toAccountId': null,
          'categoryId': t.$2 == 'income' ? 'cat-salary' : 'cat-food',
          'occurredAt': _now.subtract(Duration(minutes: 5 + i * 60)).millisecondsSinceEpoch,
          'localDate': _ymd(today),
          'payee': t.$4,
          'note': null,
          'source': 'manual',
          'reviewStatus': null,
          'createdAt': 0,
          'updatedAt': 0,
        },
    ],
    'budgets': {'count': 2, 'limit': 5000000, 'spent': 1200000},
    'reviewCount': 5,
  };
}

/// The ledger of [ledgerJson] at the fixed clock, paged like the server does.
Future<TransactionPage> _fetch({
  String? cursor,
  required int limit,
  String? type,
  String? accountId,
  String? search,
  String? categoryId,
  DateTime? dateFrom,
  DateTime? dateTo,
}) async {
  final all = ledgerJson(now: _now);
  final start = cursor == null ? 0 : all.indexWhere((m) => m['id'] == cursor) + 1;
  final page = all.skip(start).take(limit).toList();
  return TransactionPage.fromJson({'items': page, 'nextCursor': start + page.length < all.length ? page.last['id'] : null});
}

/// The plan of [money_plan.planJson] in the fixed month.
MoneyPlan _plan() {
  final real = DateTime.now();
  final realMonth = '${real.year}-${real.month.toString().padLeft(2, '0')}';
  return MoneyPlan.fromJson(_withMonth(money_plan.planJson(), realMonth, '2026-11') as Map<String, dynamic>);
}

Object? _withMonth(Object? v, String from, String to) => switch (v) {
  final Map m => <String, dynamic>{for (final e in m.entries) e.key as String: _withMonth(e.value, from, to)},
  final List l => <dynamic>[for (final e in l) _withMonth(e, from, to)],
  final String s => s.replaceAll(from, to),
  _ => v,
};

/// [withPlan] loads the plan for the Plan scene; the other scenes keep the plan failing, as their pictures always
/// showed it.
List<Override> _data({bool withPlan = false}) {
  final spend = SpendTrend.fromOverview(Overview.fromJson(_overview()));
  return [
    zonedNowProvider.overrideWith((ref) => _now),
    spendTrendProvider.overrideWith((ref) async => spend),
    planProvider.overrideWith((ref, month) async => withPlan ? _plan() : throw StateError('no plan in this scene')),
    managedAccountsProvider.overrideWith((ref) async => [...accountsFixture, cards.card()]),
    budgetsProvider.overrideWith(
      (ref, month) async => [
        budgets.budgetOf(budgets.row('1', 'food', limit: 500000, spent: 120000)),
        budgets.budgetOf(budgets.row('2', 'transport', limit: 300000, spent: 260000)),
        budgets.budgetOf(budgets.row('3', 'shopping', limit: 400000, spent: 530000)),
      ],
    ),
    recurringProvider.overrideWith(
      (ref) async => [
        RecurringSeries.fromJson(recurring.seriesJson('r1', nextDue: '2026-11-22', payee: 'Netflix')),
        RecurringSeries.fromJson(recurring.seriesJson('r2', nextDue: '2026-11-27', payee: 'Rent', amount: 1500000, type: 'expense')),
        RecurringSeries.fromJson(recurring.seriesJson('r3', nextDue: '2026-12-01', payee: 'Salary', amount: 8000000, type: 'income', autoPost: true)),
        RecurringSeries.fromJson(recurring.seriesJson('r4', nextDue: '2026-12-05', payee: 'Gym', paused: true)),
      ],
    ),
    trendsProvider.overrideWith((ref, q) async => Trends.fromJson(trends.trendsJson(months: q.months, selected: q.period))),
    weeklyReviewProvider.overrideWith((ref, week) async => WeeklyReview.fromJson(weekly.weeklyJson())),
  ];
}

/// The inbox scene: two unread rows and three read, one more page behind "Load more".
List<Override> _inbox() {
  int ago(Duration d) => _now.subtract(d).millisecondsSinceEpoch;
  return [
    clockProvider.overrideWithValue(() => _now),
    notificationsApiProvider.overrideWithValue(
      FakeNotificationsApi(
        unread: true,
        pages: [
          [
            notificationJson(id: 'n1', title: 'Rent is due tomorrow', createdAt: ago(const Duration(minutes: 40))),
            notificationJson(
              id: 'n2',
              kind: 'budget_near',
              title: 'Food budget at 80%',
              body: '10 days left in November.',
              link: '/plan',
              data: {'spent': 400000, 'limit': 500000},
              createdAt: ago(const Duration(hours: 3)),
            ),
            notificationJson(
              id: 'n3',
              kind: 'budget_over',
              title: 'Shopping budget is used up',
              body: 'Tap to see where it went.',
              link: '/plan',
              data: {'spent': 530000, 'limit': 400000},
              createdAt: ago(const Duration(days: 1)),
              readAt: 1,
            ),
            notificationJson(
              id: 'n4',
              kind: 'review_digest',
              title: '3 payments to check',
              body: "Trace wasn't sure about these.",
              link: '/review',
              data: null,
              createdAt: ago(const Duration(days: 2)),
              readAt: 1,
            ),
            notificationJson(
              id: 'n5',
              kind: 'weekly_recap',
              title: 'Your week in Trace',
              body: 'Spending was 12% lower than the week before.',
              link: '/weekly-review',
              data: {'spent': 456700},
              createdAt: ago(const Duration(days: 5)),
              readAt: 1,
            ),
          ],
          [notificationJson(id: 'n6', createdAt: ago(const Duration(days: 9)), readAt: 1)],
        ],
      ),
    ),
  ];
}

/// Opens [open] over an empty page as soon as it is drawn (a sheet is a route over a screen).
class _OpensSheet extends StatefulWidget {
  const _OpensSheet(this.open);
  final void Function(BuildContext) open;
  @override
  State<_OpensSheet> createState() => _OpensSheetState();
}

class _OpensSheetState extends State<_OpensSheet> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.open(context));
  }

  @override
  Widget build(BuildContext context) => const Scaffold(body: SizedBox.expand());
}

/// The notification settings screen with push in one state: [scene] ends in off, on, blocked or unavailable.
List<Override> _pushScene(String scene) {
  final state = scene.split('_').last;
  return [
    notificationsApiProvider.overrideWithValue(FakeNotificationsApi(updatedAt: 1000)),
    pushNativeProvider.overrideWithValue(
      FakePushNative(
        available: state != 'unavailable',
        permission: switch (state) {
          'blocked' => PushPermission.denied,
          'off' => PushPermission.notAsked,
          _ => PushPermission.granted,
        },
      ),
    ),
    pushEnabledProvider.overrideWith(() => BoolPref('golden.push', state == 'on')),
  ];
}

void main() {
  setUpAll(() async {
    offloadToIsolate = false;
    await loadRealFonts();
  });

  final scenes = <String, Widget>{
    'home': const HomeScreen(),
    'transactions': const ActivityScreen(),
    'plan': const PlanScreen(),
    'accounts': const AccountsScreen(asTab: true),
    'review': const ReviewScreen(),
    'notifications': const NotificationsScreen(),
    'profile': const SettingsScreen(),
    // Settings > Notifications with phone notifications in each state.
    'notification_settings_off': const NotificationSettingsScreen(),
    'notification_settings_on': const NotificationSettingsScreen(),
    'notification_settings_blocked': const NotificationSettingsScreen(),
    'notification_settings_unavailable': const NotificationSettingsScreen(),
    'budgets': const BudgetsScreen(),
    'recurring': const RecurringScreen(),
    'credit_cards': const CreditCardsScreen(),
    'weekly_review': const WeeklyReviewScreen(),
    'trends': const TrendsScreen(),
    'transaction_sheet': _OpensSheet((c) => showLedgerDetail(c, receipt.txn())),
    'account_sheet': _OpensSheet((c) => showAccountSheet(c, account: accountsFixture.first)),
    // The ••• menu open, with a note and a disabled destructive item that says why.
    'receipt_menu': _OpensSheet(
      (c) => showAppMenu(
        c,
        anchor: Rect.fromLTWH(390 - 64, 56, 48, 48),
        items: [
          AppMenuItem(icon: LucideIcons.pencil, label: 'Edit all details', onTap: () {}),
          AppMenuItem(icon: LucideIcons.copy, label: 'Copy reference 0190abcd', onTap: () {}),
          const AppMenuNote('Changed 2 days ago'),
          const AppMenuItem(icon: LucideIcons.trash2, label: 'Delete', destructive: true, enabled: false, reason: "You're offline. Delete waits for a connection."),
        ],
      ),
    ),
  };

  for (final MapEntry(key: scene, value: screen) in scenes.entries) {
    for (final (brightness, scale) in variants) {
      final name = '${scene}_${brightness.name}_${scale.toInt()}x';
      testWidgets(name, (tester) async {
        tester.view.devicePixelRatio = 1;
        final long = scene.startsWith('notification_settings');
        tester.view.physicalSize = Size(390, long ? (scale > 1 ? 3400 : 1700) : (scale > 1 ? 1700 : 1000));
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          harness(
            screen: screen,
            brightness: brightness,
            textScale: scale,
            disableAnimations: true,
            native: FakeNative(),
            fetcher: _fetch,
            home: HomeData.fromJson({
              'overview': _overview(),
              'accounts': accountsApiJson()['accounts'],
              'categories': categoriesJson()['categories'],
            }),
            extra: [
              ..._data(withPlan: scene == 'plan'),
              // Home's Finish setup row is only shown once the settings are known.
              if (scene == 'home') loadedSettings(),
              if (scene == 'notifications') ..._inbox(),
              if (scene.startsWith('notification_settings')) ..._pushScene(scene),
            ],
          ),
        );
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 500));
        }
        expect(tester.takeException(), isNull);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('screens/$name.png'));
      });
    }
  }
}
