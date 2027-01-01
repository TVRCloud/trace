import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/overview_api.dart';
import 'package:trace_money/core/api/plan_api.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/weekly_review_api.dart';
import 'package:trace_money/core/categories.dart';
import 'package:trace_money/core/currencies.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/offline/save_runner.dart';
import 'package:trace_money/core/plan.dart';
import 'package:trace_money/core/plan_text.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/budgets.dart';
import 'package:trace_money/core/api/budgets_api.dart';
import 'package:trace_money/features/budgets/budgets_screen.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/features/plan/month_end_card.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/features/plan/plan_setup_sheet.dart';
import 'package:flutter/rendering.dart' show SemanticsNode;

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

String _ym(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

/// `GET /api/plan` as ADR 0036 and `packages/shared/src/money-plan-schemas.ts` give it (research 3.5's example).
Map<String, dynamic> planJson({
  int? left = 1153000,
  bool split = true,
  String basis = 'set',
  String level = 'rough',
  int waiting = 4,
  int? perDay = 99250,
  List<String> reasons = const ['waiting', 'unsorted'],
  int? ahead,
  bool reached = false,
  List<Map<String, Object?>> budgets = const [],
}) {
  final now = DateTime.now();
  return {
    'month': _ym(now),
    'period': {'start': '${_ym(now)}-01', 'end': '${_ym(now)}-28', 'today': '${_ym(now)}-20', 'daysLeft': 12, 'partialFrom': null},
    'income': {'plan': basis == 'set' ? 8800000 : null, 'basis': basis, 'cameIn': 8800000, 'average': 8640000},
    'savings': {'target': 1760000, 'saved': 1200000, 'scheduled': 0, 'setAside': 1760000},
    'spent': {'needs': 3890000, 'wants': 920000, 'savings': 500000, 'unsorted': 145000, 'today': 38000},
    'bills': {
      'total': 432000,
      'items': [
        {'seriesId': 's1', 'payee': 'Netflix', 'amount': 64900, 'date': '2026-12-15', 'categoryId': 'cat-food', 'bucket': 'want'},
        {'seriesId': 's2', 'payee': 'Airtel', 'amount': 99900, 'date': '2026-12-20', 'categoryId': null, 'bucket': null},
        {'seriesId': 's3', 'payee': null, 'amount': 267200, 'date': '2026-12-22', 'categoryId': 'cat-rent', 'bucket': 'need'},
      ],
    },
    'keptForBudgets': {
      'total': 500000,
      'items': [
        {'categoryId': 'cat-groceries', 'amount': 190000},
        {'categoryId': 'cat-rent', 'amount': 310000},
      ],
    },
    'leftToSpend': left,
    'overBy': left != null && left < 0 ? -left : null,
    'perDay': perDay,
    'leftToday': perDay == null ? null : perDay - 38000,
    'split': split
        ? {
            'percent': {'needs': 50, 'wants': 30, 'savings': 20},
            'needs': {'target': 4400000, 'spent': 3890000, 'inBudgets': 4000000, 'billsDue': 0},
            'wants': {'target': 2640000, 'spent': 920000, 'inBudgets': 2800000, 'billsDue': 64900, 'paceSpent': 1703200, 'ahead': ahead},
            'savings': {'target': 1760000, 'saved': 1200000, 'reached': reached},
          }
        : null,
    'cards': [
      {'creditLineId': 'l1', 'name': 'HDFC', 'owed': 2260100, 'dueDate': '2027-01-05'},
    ],
    'confidence': {'level': level, 'reasons': reasons, 'waitingCount': waiting, 'waitingAmount': 345000, 'unsorted': 145000},
    'budgets': {'month': _ym(now), 'budgets': budgets},
  };
}

Map<String, Object?> budgetJson(String cat, int limit, int spent) => {
  'id': 'b-$cat',
  'categoryId': cat,
  'month': _ym(DateTime.now()),
  'amount': limit,
  'alertPercent': 80,
  'rollover': false,
  'active': true,
  'spent': spent,
  'limit': limit,
};

/// The fixture categories with buckets (Food a want, Groceries and Rent needs).
final _bucketed = [
  for (final c in categoriesFixture)
    c.copyWith(bucket: switch (c.id) {
      'cat-food' => 'want',
      'cat-groceries' || 'cat-rent' => 'need',
      _ => null,
    }),
];

/// No money figure anywhere on screen: no "₹" followed by a digit in any text, and no "N rupees" in any spoken
/// label (Hide balance).
void expectNoFigures(WidgetTester tester) {
  final shown = RegExp(r'₹\s?\d');
  for (final w in tester.widgetList<Text>(find.byType(Text))) {
    final text = w.data ?? w.textSpan?.toPlainText() ?? '';
    expect(shown.hasMatch(text), isFalse, reason: 'shown: $text');
  }
  for (final w in tester.widgetList<RichText>(find.byType(RichText))) {
    final text = w.text.toPlainText();
    expect(shown.hasMatch(text), isFalse, reason: 'shown: $text');
  }
  final spoken = RegExp(r'₹\s?\d|\d rupee');
  void visit(SemanticsNode n) {
    expect(spoken.hasMatch(n.label), isFalse, reason: 'spoken: ${n.label}');
    expect(spoken.hasMatch(n.value), isFalse, reason: 'spoken value: ${n.value}');
    n.visitChildren((c) {
      visit(c);
      return true;
    });
  }

  final root = tester.binding.rootPipelineOwner.semanticsOwner?.rootSemanticsNode;
  if (root != null) visit(root);
}

/// The sheet's vertical list (a text field has its own, horizontal, scrollable).
Finder _pageScroll() =>
    find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;

Override categoriesProviderOverride(List<Category> list) => categoriesProvider.overrideWith((ref) async => list);

Widget harnessHome(HomeData data) =>
    harness(screen: const HomeScreen(), brightness: Brightness.light, disableAnimations: true, home: data);

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

class _Settings extends SettingsController {
  _Settings(this.initial);
  final Settings initial;
  @override
  Future<Settings?> build() async => initial;
}

class _Adapter implements HttpClientAdapter {
  final seen = <({String method, String path, Object? body})>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    Object? body;
    if (requestStream != null) {
      final bytes = await requestStream.expand((b) => b).toList();
      body = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
    }
    seen.add((method: options.method, path: options.uri.path, body: body));
    final Object answer = switch (options.uri.path) {
      '/api/settings' => {'baseCurrency': 'INR', 'timezone': 'Asia/Kolkata', 'weekStartsOn': 1, 'monthlyIncome': 8800000},
      '/api/categories/buckets' => {'ok': true},
      _ => {'id': 'x', 'name': 'x', 'type': 'savings'},
    };
    return ResponseBody.fromString(jsonEncode(answer), 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

Widget _plan({
  Map<String, dynamic>? json,
  Object? error,
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool hidden = false,
}) => harness(
  screen: const PlanScreen(),
  brightness: brightness,
  textScale: scale,
  disableAnimations: true,
  native: FakeNative(),
  extra: [
    planProvider.overrideWith((ref, month) async {
      if (error != null) throw error;
      return json == null ? null : MoneyPlan.fromJson(json);
    }),
    categoriesProviderOverride(_bucketed),
    if (hidden) balanceHiddenProvider.overrideWith(_Hidden.new),
  ],
);

void main() {
  group('models', () {
    test('GET /api/plan reads every part, and nulls as nothing', () {
      final p = MoneyPlan.fromJson(planJson(budgets: [budgetJson('cat-food', 600000, 390000)]));
      expect(p.leftToSpend, 1153000);
      expect(p.basis, PlanBasis.set);
      expect(p.spent, 3890000 + 920000 + 145000);
      expect(p.split!.label, '50/30/20');
      expect(p.split!.savings.spent, 1200000);
      expect(p.split!.wants.paceSpent, 1703200);
      expect(p.bills.length, 3);
      expect(p.bills[2].payee, '');
      expect(p.cards.single.owed, 2260100);
      expect(p.confidence.rough, isTrue);
      expect(p.budgets.single.limit, 600000);
      final none = MoneyPlan.fromJson(planJson(left: null, split: false, basis: 'none', perDay: null));
      expect(none.hasFigure, isFalse);
      expect(none.split, isNull);
      expect(none.summary, isNull);
    });

    test('Overview plan is optional: an older server sends none', () {
      expect(Overview.fromJson(overviewJson()).plan, isNull);
      final o = Overview.fromJson({
        ...overviewJson(),
        'plan': {
          'leftToSpend': 1153000,
          'overBy': null,
          'perDay': 99000,
          'leftToday': 61000,
          'daysLeft': 12,
          'basis': 'average',
          'confidence': {'level': 'good', 'reasons': [], 'waitingCount': 0, 'waitingAmount': 0, 'unsorted': 0},
          'wants': {'target': 2640000, 'spent': 920000},
          'usesDailyLimit': true,
        },
      });
      expect(o.plan!.spentToday, 38000);
      expect(o.plan!.basis, PlanBasis.average);
      expect(o.plan!.usesDailyLimit, isTrue);
      expect(o.plan!.wants!.target, 2640000);
    });

    test('settings, categories, accounts and the weekly review carry the new fields', () {
      final s = Settings.fromJson({'monthlyIncome': 8800000, 'split': {'needs': 60, 'wants': 20, 'savings': 20}});
      expect(s.monthlyIncome, 8800000);
      expect(splitLabel(s.split!), '60/20/20');
      expect(Settings.fromJson(const {}).split, isNull);
      expect(Category.fromJson({'id': 'c', 'kind': 'expense', 'name': 'Rent', 'bucket': 'need'}).bucket, 'need');
      expect(Account.fromJson({'id': 'a', 'name': 'PPF', 'type': 'investment', 'countsAsSavings': true}).countsAsSavings, isTrue);
      expect(Account.fromJson({'id': 'a', 'name': 'PPF', 'type': 'investment'}).countsAsSavings, isFalse);
      final w = WeeklyReview.fromJson({
        'from': '2026-12-07',
        'to': '2026-12-13',
        'split': {'needs': 320000, 'wants': 190000, 'wantsShare': 22, 'planWants': 30},
      });
      expect((w.split!.wantsShare, w.split!.wantsPlan), (22, 30));
      expect(WeeklyReview.fromJson({'from': 'a', 'to': 'b'}).split, isNull);
    });

    test('PUT /api/categories/buckets sends the items and the defaults to add', () async {
      final a = _Adapter();
      final api = PlanApi(ReviewApi(auth: FixedAuth('https://x', 'c'), dio: Dio()..httpClientAdapter = a));
      await api.putBuckets([(id: 'c1', bucket: Bucket.want), (id: 'c2', bucket: null)], addDefaults: ['emi']);
      expect(a.seen.single.method, 'PUT');
      expect(a.seen.single.body, {
        'items': [
          {'id': 'c1', 'bucket': 'want'},
          {'id': 'c2', 'bucket': null},
        ],
        'addDefaults': ['emi'],
      });
    });
  });

  group('words (same as the web)', () {
    test('left, per day, over plan', () {
      expect(leftCaption(1153000, null), 'Left to spend this month');
      expect(leftCaption(-230000, '2026-11'), 'more than planned in November');
      expect(perDayText(99250, 12), 'About ₹993 a day for 12 days');
      expect(perDayText(99000, 1), 'About ₹990 for today, the last day of the month');
      expect(perDayText(null, 12), isNull);
      expect(overPlanText(230000, 6), '₹2,300 more than planned this month. Next month starts in 6 days.');
      expect(nextMonthText(1), 'Next month starts tomorrow.');
    });

    test("confidence: the server's reasons, most useful first, in the web's words", () {
      PlanConfidence c(List<String> reasons, {int count = 0, int amount = 0, int unsorted = 0}) =>
          PlanConfidence(rough: true, reasons: reasons, waitingCount: count, waitingAmount: amount, unsorted: unsorted);
      final all = c(['average', 'unsorted', 'waiting'], count: 4, amount: 345000, unsorted: 145000);
      expect(confidenceLine(all)!.text, "Not counted yet: 4 payments (₹3,450) waiting in Review");
      expect(confidenceLine(all)!.to, ConfidenceTarget.review);
      expect(confidenceLine(c(['waiting'], count: 1))!.text, "Not counted yet: 1 payment waiting in Review");
      expect(confidenceLine(c(['unsorted', 'average'], unsorted: 145000))!.text,
          "₹1,450 isn't sorted into needs, wants or savings");
      expect(confidenceLine(c(['unsorted'], unsorted: 145000))!.to, ConfidenceTarget.categories);
      expect(confidenceLine(c(['average']))!.text, 'Based on your average income. Set your take-home pay for a firmer figure');
      expect(confidenceLine(c(['noIncome']))!.text, 'From your budgets only. Add your take-home pay for the full picture');
      expect(confidenceLine(c(['partial']), partialFrom: '2026-12-18')!.text, 'Counted since you started on 18 Dec');
      expect(confidenceLine(c(['partial']))!.text, "This is your first month, so part of it isn't counted");
      expect(confidenceLine(c(const []))!.text, "Some of this month's money isn't counted yet");
      // Counts alone never make a reason: the server decides.
      expect(confidenceLine(c(const [], count: 3))!.text, "Some of this month's money isn't counted yet");
      expect(confidenceLine(const PlanConfidence(reasons: ['waiting'], waitingCount: 4)), isNull);
    });

    test('split lines', () {
      expect(wantsLine(target: 2640000, spent: 920000), 'Wants: ₹17,200 left of ₹26,400');
      expect(wantsLine(target: 2640000, spent: 2760000), 'Wants: ₹1,200 more than the ₹26,400 planned');
      expect(wantsPaceText(ahead: null), 'Wants are on pace.');
      expect(wantsPaceText(ahead: 270000), 'Wants are ₹2,700 ahead of pace.');
      expect(savingsText(target: 1760000, saved: 1200000), '₹5,600 still to save.');
      expect(savingsText(target: 1760000, saved: 1760000), 'Savings target reached.');
      expect(savingsText(target: 1760000, saved: 1200000, reached: true), 'Savings target reached.');
      expect(overTargetText('wants', inBudgets: 2800000, target: 2640000, percent: 30),
          'Budgets in wants add up to ₹28,000, ₹1,600 more than your 30%.');
      expect(overTargetText('needs', inBudgets: 100, target: 200, percent: 50), isNull);
      expect(weeklySplitText(needs: 320000, wants: 190000, wantsShare: 22, wantsPlan: 30),
          'This week: ₹3,200 on needs, ₹1,900 on wants. Wants are at 22% of take-home this month (plan 30%).');
      expect(monthEndText('2026-11', 620000), 'November ended with ₹6,200 left. Did you move it to savings?');
    });

    test('custom split and presets', () {
      expect(parseCustomSplit('50', '30', '20').split, const SplitPercent(needs: 50, wants: 30, savings: 20));
      expect(parseCustomSplit('50', '30', '').error, 'Enter a percent for needs, wants and savings.');
      expect(parseCustomSplit('50', '3.5', '20').error, 'Use whole percents, like 50.');
      expect(parseCustomSplit('150', '0', '0').error, 'Each part can be at most 100%.');
      expect(parseCustomSplit('50', '30', '30').error, 'These add up to 110%. Make them add up to 100%.');
      expect(splitChoiceOf(null), 'off');
      expect(splitChoiceOf(const SplitPercent(needs: 70, wants: 20, savings: 10)), '70/20/10');
      expect(splitChoiceOf(const SplitPercent(needs: 40, wants: 40, savings: 20)), 'custom');
      final a = splitAmounts(8800000, const SplitPercent(needs: 50, wants: 30, savings: 20));
      expect((a.needs, a.wants, a.savings), (4400000, 2640000, 1760000));
      final odd = splitAmounts(1001, const SplitPercent(needs: 33, wants: 33, savings: 34));
      expect(odd.needs + odd.wants + odd.savings, 1001);
    });

    test('month-end card asks only in the first week, once', () {
      expect(monthEndToAsk('2026-12-03', null), '2026-11');
      expect(monthEndToAsk('2027-01-07', null), '2026-12');
      expect(monthEndToAsk('2026-12-08', null), isNull);
      expect(monthEndToAsk('2026-12-03', '2026-11'), isNull);
    });

    test('buckets, changes, savings candidates, missing defaults', () {
      final groups = categoriesByBucket(_bucketed);
      expect([for (final g in groups) g.bucket], [Bucket.need, Bucket.want, Bucket.savings, null]);
      expect([for (final c in groups[0].items) c.id], ['cat-groceries', 'cat-rent']);
      expect(groups[3].items, isEmpty, reason: 'income categories are never listed');
      expect(bucketChanges({'a': Bucket.need, 'b': null}, {'a': Bucket.need, 'b': Bucket.want}), [(id: 'b', bucket: Bucket.want)]);
      final accounts = [
        const Account(id: '1', name: 'PPF', type: 'investment'),
        const Account(id: '2', name: 'Salary', type: 'savings'),
        const Account(id: '3', name: 'HDFC', type: 'bank'),
        const Account(id: '4', name: 'Wallet', type: 'wallet', countsAsSavings: true),
        const Account(id: '5', name: 'Card', type: 'credit_card', countsAsSavings: true),
        const Account(id: '6', name: 'Old', type: 'savings', archivedAt: 1),
      ];
      expect([for (final a in savingsCandidates(accounts)) a.id], ['1', '2', '4']);
      expect([for (final d in missingPlanDefaults(_bucketed)) d.key], ['investments', 'emi']);
      expect(missingPlanDefaults([..._bucketed, const Category(id: 'e', kind: 'expense', name: 'emi')]).length, 1);
    });

    test('the breakdown adds up line by line', () {
      final p = MoneyPlan.fromJson(planJson());
      final lines = breakdownLines(p, (id) => id == 'cat-rent' ? 'Rent' : (id == 'cat-groceries' ? 'Groceries' : 'Other'));
      expect([for (final l in lines) l.key], ['income', 'savings', 'spent', 'bills', 'kept', 'left']);
      expect(lines[0].label, 'Take-home pay (set by you)');
      expect(lines[0].detail, 'Received so far: ₹88,000');
      expect(lines[1].detail, 'Saved ₹12,000, ₹5,600 to go');
      expect(lines[2].detail, 'Needs ₹38,900, wants ₹9,200, not sorted ₹1,450');
      expect(lines[3].detail, 'Netflix 15 Dec, Airtel 20 Dec, +1');
      expect(lines[4].detail, 'Groceries ₹1,900, Rent ₹3,100');
      expect(lines.last.label, 'Left to spend');
      expect(cardDueLines(p.cards), ['HDFC ₹22,601 on 5 Jan']);
      // Budgets only (the web's `leftInBudgets`): the budgets' left, less bills outside budgeted categories.
      final budgetsOnly = breakdownLines(
        MoneyPlan.fromJson(
          planJson(basis: 'budgets', split: false, left: 135100, budgets: [budgetJson('cat-rent', 300000, 90000)]),
        ),
        (_) => '',
      );
      expect([for (final l in budgetsOnly) l.key], ['income', 'bills', 'left']);
      expect(budgetsOnly.first.label, 'Left in your budgets');
      expect(budgetsOnly.first.amount, 210000);
      expect((budgetsOnly[1].label, budgetsOnly[1].amount), ('Bills due outside your budgets', 74900));
      expect(budgetsOnly[1].detail, 'Netflix 15 Dec, Airtel 20 Dec');
      // Over plan: the server's overBy is the last line.
      final over = breakdownLines(MoneyPlan.fromJson(planJson(left: -400000, perDay: null)), (_) => '');
      expect((over.last.label, over.last.amount), ('More than planned', 400000));
    });
  });

  group('Budgets screen', () {
    Widget budgetsScreen({
      required bool split,
      Future<List<Category>> Function()? cats,
      List<Budget>? budgets,
    }) => harness(
      screen: const BudgetsScreen(),
      brightness: Brightness.light,
      disableAnimations: true,
      native: FakeNative(),
      extra: [
        planProvider.overrideWith((ref, month) async => MoneyPlan.fromJson(planJson(split: split))),
        categoriesProvider.overrideWith((ref) => cats == null ? Future.value(_bucketed) : cats()),
        budgetsProvider.overrideWith(
          (ref, month) async =>
              budgets ??
              [
                Budget.fromJson(budgetJson('cat-food', 600000, 390000), names: {'cat-food': 'Food'}),
                Budget.fromJson(budgetJson('cat-groceries', 800000, 610000), names: {'cat-groceries': 'Groceries'}),
              ],
        ),
      ],
    );

    testWidgets('waits for the categories, then shows the list once, grouped', (tester) async {
      usePhone(tester, logical: const Size(390, 2400));
      final gate = Completer<List<Category>>();
      await tester.pumpWidget(budgetsScreen(split: true, cats: () => gate.future));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      // Never a flat list that regroups later: nothing of the list shows until the grouping is known.
      expect(find.text('Food'), findsNothing);
      expect(find.text('Not sorted'), findsNothing);
      expect(find.text('Needs'), findsNothing);
      gate.complete(_bucketed);
      await tester.pumpAndSettle();
      expect(find.text('Needs'), findsOneWidget);
      expect(find.text('Wants'), findsOneWidget);
      expect(find.text('Not sorted'), findsNothing);
    });

    testWidgets('stays flat when categories fail to load', (tester) async {
      usePhone(tester, logical: const Size(390, 2400));
      await tester.pumpWidget(budgetsScreen(split: true, cats: () async => throw Exception('down')));
      await tester.pumpAndSettle();
      expect(find.text('Food'), findsOneWidget);
      expect(find.text('Groceries'), findsOneWidget);
      expect(find.text('Not sorted'), findsNothing);
      expect(find.text('Needs'), findsNothing);
    });

    testWidgets('Not sorted has a caption that counts its budgets', (tester) async {
      usePhone(tester, logical: const Size(390, 2400));
      await tester.pumpWidget(
        budgetsScreen(
          split: true,
          budgets: [Budget.fromJson(budgetJson('cat-misc', 500000, 120000), names: {'cat-misc': 'Misc'})],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Not sorted'), findsOneWidget);
      // The hero already says spent of planned: the group's caption counts its budgets instead (audit H14).
      expect(find.text('1 budget'), findsOneWidget);
      expect(find.text('₹1,200 spent of ₹5,000'), findsOneWidget);
    });

    testWidgets('groups by bucket when the split is on', (tester) async {
      usePhone(tester, logical: const Size(390, 2400));
      await tester.pumpWidget(budgetsScreen(split: true));
      await tester.pumpAndSettle();
      expect(find.text('Needs'), findsOneWidget);
      expect(find.text('Wants'), findsOneWidget);
      expect(find.textContaining('spent'), findsWidgets);
      // Needs come before wants whatever the percent.
      expect(
        tester.getTopLeft(find.text('Needs')).dy < tester.getTopLeft(find.text('Wants')).dy,
        isTrue,
      );
    });

    testWidgets('is one worst-first list when the split is off', (tester) async {
      usePhone(tester, logical: const Size(390, 2400));
      await tester.pumpWidget(budgetsScreen(split: false));
      await tester.pumpAndSettle();
      expect(find.text('Needs'), findsNothing);
      expect(find.text('Wants'), findsNothing);
    });
  });

  group('Plan screen', () {
    testWidgets('Left to spend leads, then the split, then one Budgets tile', (tester) async {
      usePhone(tester, logical: const Size(390, 2400));
      await tester.pumpWidget(
        _plan(json: planJson(budgets: [budgetJson('cat-groceries', 800000, 610000), budgetJson('cat-food', 600000, 390000)])),
      );
      await tester.pumpAndSettle();
      expect(find.text('Left to spend this month'), findsOneWidget);
      expect(find.text('₹11,530'), findsOneWidget);
      expect(find.text('About ₹993 a day for 12 days'), findsOneWidget);
      expect(find.textContaining('Not counted yet: 4 payments'), findsOneWidget);
      expect(find.text('How this is worked out'), findsOneWidget);
      expect(find.text('Needs, wants, savings'), findsOneWidget);
      // One link in the split card (audit H14, C3): no sliders icon saying the same, Edit budgets is the tile below.
      expect(find.text('Change split'), findsOneWidget);
      expect(find.byTooltip('Change split'), findsNothing);
      expect(find.text('Edit budgets'), findsNothing);
      expect(find.text('₹38,900 of ₹44,000'), findsOneWidget);
      expect(find.text('Not sorted ₹1,450'), findsOneWidget);
      expect(find.text('Wants are on pace. ₹5,600 still to save.'), findsOneWidget);
      expect(find.text('Budgets in wants add up to ₹28,000, ₹1,600 more than your 30%.'), findsOneWidget);
      // One budgets list: Plan shows a summary tile (no per-budget rows) that opens the Budgets screen.
      expect(find.text('Budgets'), findsOneWidget);
      expect(find.text('₹6,100 of ₹8,000'), findsNothing);
      // The tools stay under it.
      expect(find.text('Bills'), findsOneWidget);
      expect(find.text('Weekly recap'), findsOneWidget);
      // The hero opens the breakdown.
      await tester.tap(find.text('₹11,530'));
      await tester.pumpAndSettle();
      expect(find.text('Take-home pay (set by you)'), findsOneWidget);
      expect(find.textContaining('Kept for needs budgets'), findsOneWidget);
      expect(find.textContaining('Card bills due: HDFC ₹22,601 on 5 Jan'), findsOneWidget);
    });

    testWidgets('over plan reads "more than planned", with no per-day line', (tester) async {
      usePhone(tester, logical: const Size(390, 1600));
      await tester.pumpWidget(_plan(json: planJson(left: -230000, perDay: null, level: 'good')));
      await tester.pumpAndSettle();
      expect(find.text('₹2,300'), findsOneWidget);
      expect(find.text('more than planned this month'), findsOneWidget);
      expect(find.text('Next month starts in 12 days.'), findsOneWidget);
      expect(find.textContaining('a day for'), findsNothing);
    });

    testWidgets('the split off is one row', (tester) async {
      usePhone(tester, logical: const Size(390, 1600));
      await tester.pumpWidget(_plan(json: planJson(split: false)));
      await tester.pumpAndSettle();
      expect(find.text('Split your pay into needs, wants and savings'), findsOneWidget);
    });

    testWidgets('no figure is the invitation into the setup', (tester) async {
      usePhone(tester, logical: const Size(390, 1600));
      await tester.pumpWidget(_plan(json: planJson(left: null, split: false, basis: 'none', perDay: null)));
      await tester.pumpAndSettle();
      expect(find.text("Add your take-home pay to see what's left to spend."), findsOneWidget);
      expect(find.text("See what's left to spend"), findsOneWidget);
    });

    testWidgets('a past month before the first payment says so, with nothing to set up', (tester) async {
      usePhone(tester, logical: const Size(390, 1600));
      final json = planJson(left: null, split: false, basis: 'none', perDay: null)
        ..['spent'] = {'needs': 0, 'wants': 0, 'savings': 0, 'unsorted': 0, 'today': 0}
        ..['savings'] = {'target': 0, 'saved': 0}
        ..['income'] = {'plan': 0, 'basis': 'none', 'cameIn': 0};
      await tester.pumpWidget(_plan(json: json));
      await tester.pumpAndSettle();
      // This month with no figure is still the invitation.
      expect(find.text("See what's left to spend"), findsOneWidget);
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      final now = DateTime.now();
      final last = DateFormat('MMMM y').format(DateTime(now.year, now.month - 1));
      expect(find.text('Nothing recorded in $last'), findsOneWidget);
      expect(find.text('Trace counts from your first payment.'), findsOneWidget);
      expect(find.text("See what's left to spend"), findsNothing);
      expect(find.byType(MonthEndCard), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a past month with money but no figure keeps the invitation', (tester) async {
      usePhone(tester, logical: const Size(390, 1600));
      await tester.pumpWidget(_plan(json: planJson(left: null, split: false, basis: 'none', perDay: null)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Nothing recorded in'), findsNothing);
      expect(find.text("See what's left to spend"), findsOneWidget);
    });

    testWidgets('an older server keeps the budgets hero', (tester) async {
      usePhone(tester, logical: const Size(390, 1600));
      await tester.pumpWidget(_plan());
      await tester.pumpAndSettle();
      expect(find.text('How this is worked out'), findsNothing);
    });

    testWidgets('a failed plan says so with Retry', (tester) async {
      usePhone(tester, logical: const Size(390, 1600));
      await tester.pumpWidget(_plan(error: Exception('boom')));
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsWidgets);
    });

    testWidgets('Hide balance masks every figure', (tester) async {
      usePhone(tester, logical: const Size(390, 2400));
      await tester.pumpWidget(_plan(json: planJson(budgets: [budgetJson('cat-food', 600000, 390000)]), hidden: true));
      await tester.pumpAndSettle();
      expect(find.textContaining('11,530'), findsNothing);
      expect(find.textContaining('38,900'), findsNothing);
      expect(find.textContaining('3,900'), findsNothing);
      expect(find.textContaining('••••'), findsWidgets);
    });

    for (final (b, s) in variants) {
      testWidgets('lays out in ${b.name} at ${s}x text', (tester) async {
        usePhone(tester, logical: const Size(360, 3200));
        await tester.pumpWidget(
          _plan(json: planJson(budgets: [budgetJson('cat-food', 600000, 390000)]), brightness: b, scale: s),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Needs, wants, savings'), findsOneWidget);
      });
    }
  });

  group('Home hero', () {
    testWidgets('Home leads with Left to spend today once a plan exists', (tester) async {
      usePhone(tester, logical: const Size(390, 3000));
      final home = homeJson();
      (home['overview'] as Map)['plan'] = {
        'leftToSpend': 1153000,
        'perDay': 99000,
        'leftToday': 61000,
        'daysLeft': 12,
        'basis': 'set',
        'confidence': {'level': 'good', 'reasons': [], 'waitingCount': 0, 'waitingAmount': 0, 'unsorted': 0},
        'wants': null,
        'usesDailyLimit': false,
      };
      await tester.pumpWidget(harnessHome(HomeData.fromJson(home)));
      await tester.pumpAndSettle();
      expect(find.text('Left to spend today'), findsOneWidget);
      expect(find.textContaining('₹11,530 left this month', findRichText: true), findsOneWidget);
      expect(find.textContaining('This week', findRichText: true), findsOneWidget);
      expect(find.text('Plan your month'), findsNothing);
      expect(find.text('Spend limit'), findsNothing);
    });
  });

  group('Hide balance shows no figure', () {
    testWidgets('Plan: hero, split card, budgets, then the breakdown', (tester) async {
      usePhone(tester, logical: const Size(390, 2400));
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _plan(
          json: planJson(budgets: [budgetJson('cat-food', 600000, 390000)], reasons: ['unsorted', 'waiting'], ahead: 270000),
          hidden: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Not counted yet: 4 payments'), findsOneWidget);
      expect(find.textContaining('ahead of pace'), findsOneWidget);
      expect(find.textContaining('Budgets in wants add up to'), findsOneWidget);
      expectNoFigures(tester);
      await tester.tap(find.text('How this is worked out'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Card bills due'), findsOneWidget);
      expect(find.textContaining('Saved'), findsWidgets);
      expectNoFigures(tester);
      semantics.dispose();
    });
  });

  group('golden cases (packages/shared/src/money-plan-golden.json)', () {
    // The server's own expected answers, read as the app reads them: the app shows these fields and never works
    // them out itself.
    final golden = jsonDecode(File('../../packages/shared/src/money-plan-golden.json').readAsStringSync()) as Map;
    for (final c in (golden['cases'] as List).cast<Map>()) {
      test(c['name'] as String, () {
        final e = Map<String, dynamic>.from(c['expected'] as Map);
        final p = MoneyPlan.fromJson({'month': (c['input'] as Map)['month'], ...e});
        if (e.containsKey('leftToSpend')) expect(p.leftToSpend, e['leftToSpend']);
        if (e.containsKey('overBy')) {
          expect(p.overBy, e['overBy']);
          expect(p.over, (e['overBy'] ?? 0) > 0);
        }
        if (e.containsKey('perDay')) expect(p.perDay, e['perDay']);
        if (e.containsKey('leftToday')) expect(p.leftToday, e['leftToday']);
        if (e['income'] case final Map i when i['basis'] != null) expect(p.basis.name, i['basis']);
        if (e['confidence'] case final Map conf) {
          expect(p.confidence.rough, conf['level'] == 'rough');
          if (conf['reasons'] case final List r) expect(p.confidence.reasons, r);
          expect(confidenceLine(p.confidence, partialFrom: p.partialFrom) == null, conf['level'] == 'good');
        }
        if (e['split'] case final Map sp) {
          if (sp['wants'] case final Map w when w.containsKey('ahead')) {
            expect(p.split!.wants.ahead, w['ahead']);
            expect(wantsPaceText(ahead: p.split!.wants.ahead),
                w['ahead'] == null ? 'Wants are on pace.' : startsWith('Wants are ₹'));
          }
          if (sp['savings'] case final Map sv when sv.containsKey('reached')) {
            expect(p.split!.savings.reached, sv['reached']);
            if (sv['reached'] == true) {
              expect(savingsText(target: p.split!.savings.target, saved: p.split!.savings.spent, reached: true),
                  'Savings target reached.');
            }
          }
        }
        if (p.over) expect(breakdownLines(p, (_) => '').last.amount, e['overBy']);
      });
    }
  });

  group('Plan your month', () {
    Future<_Adapter> open(
      WidgetTester tester, {
      Settings settings = const Settings(),
      double scale = 1,
      Brightness b = Brightness.light,
      bool hidden = false,
      bool withPlan = false,
    }) async {
      final a = _Adapter();
      final api = ReviewApi(auth: FixedAuth('https://x', 'c'), dio: Dio()..httpClientAdapter = a);
      await tester.pumpWidget(
        harness(
          brightness: b,
          textScale: scale,
          disableAnimations: true,
          screen: Builder(
            builder: (context) => Scaffold(
              body: Center(child: TextButton(onPressed: () => showPlanSetup(context), child: const Text('open'))),
            ),
          ),
          extra: [
            reviewApiProvider.overrideWithValue(api),
            settingsProvider.overrideWith(() => _Settings(settings)),
            categoriesProviderOverride(_bucketed),
            accountsProvider.overrideWith(
              (ref) async => const [
                Account(id: 'ppf', name: 'PPF', type: 'investment', countsAsSavings: true),
                Account(id: 'sal', name: 'Salary account', type: 'savings'),
              ],
            ),
            saveRunnerProvider.overrideWithValue(SaveRunner(delays: const [], sleep: (_) async {})),
            if (hidden) balanceHiddenProvider.overrideWith(_Hidden.new),
            if (withPlan) planProvider.overrideWith((ref, month) async => MoneyPlan.fromJson(planJson())),
          ],
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return a;
    }

    testWidgets('saves take-home pay, the split, buckets, defaults and savings accounts in one go', (tester) async {
      usePhone(tester, logical: const Size(390, 900));
      final a = await open(tester);
      expect(find.text('Plan your month'), findsOneWidget);
      expect(find.text("Don't split"), findsOneWidget);
      await tester.enterText(find.byKey(const Key('takeHome')), '88000');
      await tester.tap(find.text('50/30/20'));
      await tester.pumpAndSettle();
      expect(find.text('₹44,000'), findsOneWidget);
      // Categories, pushed inside the sheet.
      await tester.scrollUntilVisible(find.byKey(const Key('checkCategories')), 200, scrollable: _pageScroll());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('checkCategories')));
      await tester.pumpAndSettle();
      expect(find.text('Add Investments and EMI'), findsOneWidget);
      await tester.scrollUntilVisible(find.bySemanticsLabel('Food, Need'), 200, scrollable: _pageScroll());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Food, Need'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      // Accounts.
      await tester.scrollUntilVisible(find.byKey(const Key('savingsAccounts')), 200, scrollable: _pageScroll());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('savingsAccounts')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('saving-sal')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('startPlanning')));
      await tester.pumpAndSettle(const Duration(seconds: 1));
      final writes = [for (final s in a.seen) '${s.method} ${s.path}'];
      expect(writes, ['PATCH /api/settings', 'PUT /api/categories/buckets', 'PATCH /api/accounts/sal']);
      expect(a.seen[0].body, {
        'monthlyIncome': 8800000,
        'split': {'needs': 50, 'wants': 30, 'savings': 20},
      });
      expect(a.seen[1].body, {
        'items': [
          {'id': 'cat-food', 'bucket': 'need'},
        ],
        'addDefaults': ['investments', 'emi'],
      });
      expect(a.seen[2].body, {'countsAsSavings': true});
      expect(find.text('Plan started'), findsOneWidget);
    });

    testWidgets('Hide balance: no figure in the sheet, and the saved take-home pay is kept', (tester) async {
      usePhone(tester, logical: const Size(390, 1400));
      final semantics = tester.ensureSemantics();
      final a = await open(
        tester,
        hidden: true,
        withPlan: true,
        settings: const Settings(monthlyIncome: 8800000, split: SplitPercent(needs: 50, wants: 30, savings: 20)),
      );
      expect(find.textContaining('Your last 3 months averaged'), findsOneWidget);
      expect(find.textContaining('Needs'), findsWidgets);
      expectNoFigures(tester);
      semantics.dispose();
      // Saving without touching the field keeps the saved figure (nothing sent for it).
      await tester.tap(find.byKey(const Key('startPlanning')));
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(a.seen.where((w) => w.path == '/api/settings'), isEmpty);
    });

    testWidgets('a custom split must add up to 100', (tester) async {
      usePhone(tester, logical: const Size(390, 900));
      final a = await open(tester, settings: const Settings(monthlyIncome: 8800000));
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('custom-savings')), '30');
      await tester.pumpAndSettle();
      expect(find.text('These add up to 110%. Make them add up to 100%.'), findsWidgets);
      await tester.tap(find.byKey(const Key('startPlanning')));
      await tester.pumpAndSettle();
      expect(a.seen, isEmpty);
    });

    testWidgets('My own daily amount lives here, as a row that shows the saved amount', (tester) async {
      usePhone(tester, logical: const Size(390, 1400));
      await open(tester, settings: const Settings(monthlyIncome: 8800000, dailyLimit: 125000));
      await tester.scrollUntilVisible(find.text('My own daily amount'), 200, scrollable: find.byType(Scrollable).last);
      expect(find.text('My own daily amount'), findsOneWidget);
      expect(find.byKey(const Key('dailyLimit')), findsOneWidget);
      expect(find.text('₹1,250'), findsOneWidget);
    });

    for (final (b, s) in variants) {
      testWidgets('lays out in ${b.name} at ${s}x text', (tester) async {
        usePhone(tester);
        await open(tester, b: b, scale: s);
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(find.byKey(const Key('checkCategories')), 200, scrollable: _pageScroll());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('checkCategories')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
