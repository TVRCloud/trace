// Pictures of EVERY route (full scrolling page) and every sheet, dialog and menu reachable in the app, for a design
// audit: light 1x, dark 1x and light at 200% text (routes also get dark 2x is not drawn: see _routeVariants). Not part
// of `flutter test` (it lives in tool/, run by hand).
//
//   FLUTTER_ROOT=$(dirname $(dirname $(which flutter))) flutter test tool/shots/audit_shots_test.dart --update-goldens
//
// Pictures land in build/shots/audit/ (git-ignored):
//   route_<path with / as _>_<light|dark>_<1|2>x.png   a tall 390 x 2400 (4800 at 2x text) page, the whole screen
//   sheet_<name>_<light|dark>_<1|2>x.png               390 x 1000, bottom anchored
// Every picture is its own test and catches its own failure; a summary of failures and of rendering problems
// (overflow, exceptions) is printed at the end.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trace_money/app.dart';
import 'package:trace_money/core/accounts.dart';
import 'package:trace_money/core/api/models.dart' show Category;
import 'package:trace_money/core/api/plan_api.dart';
import 'package:trace_money/core/api/recurring_api.dart';
import 'package:trace_money/core/api/review_models.dart';
import 'package:trace_money/core/api/trends_api.dart';
import 'package:trace_money/core/api/weekly_review_api.dart';
import 'package:trace_money/core/budgets.dart';
import 'package:trace_money/core/notifications.dart' show notificationsApiProvider;
import 'package:trace_money/core/offload.dart';
import 'package:trace_money/core/plan.dart';
import 'package:trace_money/core/platform_capabilities.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/recurring.dart';
import 'package:trace_money/core/update.dart';
import 'package:trace_money/core/update_models.dart';
import 'package:trace_money/core/weekly_review.dart';
import 'package:trace_money/features/accounts/account_order_sheet.dart';
import 'package:trace_money/features/accounts/account_sheet.dart';
import 'package:trace_money/features/accounts/institution_picker.dart';
import 'package:trace_money/features/activity/add_transaction_flow.dart';
import 'package:trace_money/features/activity/filter_sheet.dart';
import 'package:trace_money/features/activity/ledger_detail_sheet.dart';
import 'package:trace_money/features/auth/reauth_sheet.dart';
import 'package:trace_money/features/budgets/budget_sheet.dart';
import 'package:trace_money/features/home/finish_setup_sheet.dart';
import 'package:trace_money/features/home/month_sheet.dart';
import 'package:trace_money/features/plan/breakdown_sheet.dart';
import 'package:trace_money/features/plan/plan_setup_sheet.dart';
import 'package:trace_money/features/recurring/recurring_sheet.dart';
import 'package:trace_money/features/review/capture_resolve_sheet.dart';
import 'package:trace_money/features/review/txn_review_sheet.dart';
import 'package:trace_money/features/settings/categories_screen.dart';
import 'package:trace_money/features/settings/delete_account_sheet.dart';
import 'package:trace_money/features/settings/spend_limit_sheet.dart';
import 'package:trace_money/features/update/update_sheet.dart';
import 'package:trace_money/features/trends/trends_provider.dart';
import 'package:trace_money/router.dart';
import 'package:trace_money/shared/account_picker.dart';
import 'package:trace_money/shared/dialogs.dart';
import 'package:trace_money/shared/menu.dart';
import 'package:trace_money/shared/screen_error.dart';
import 'package:trace_money/shared/sheets.dart';
import 'package:trace_money/core/api/models.dart' show Summary;
import 'package:trace_money/core/api/overview_api.dart';
import 'package:trace_money/core/spend_trend.dart';

import '../../test/budgets_test.dart' as budgets;
import '../../test/credit_cards_test.dart' as cards;
import '../../test/helpers/fake_native.dart';
import '../../test/helpers/fake_notifications.dart';
import '../../test/helpers/fixtures.dart';
import '../../test/helpers/fonts.dart';
import '../../test/helpers/harness.dart';
import '../../test/ledger_receipt_test.dart' as receipt;
import '../../test/money_plan_test.dart' as money_plan;
import '../../test/recurring_test.dart' as recurring;
import '../../test/trends_test.dart' as trends;
import '../../test/weekly_review_test.dart' as weekly;

const _out = '../../build/shots/audit';

/// Failures (a picture that threw) and problems (a picture was drawn but a layout exception was raised).
final _failures = <String>[];
final _problems = <String>[];

// ---------------------------------------------------------------------------------------------------------------------
// Data shared by routes and sheets.

List<Override> _data() {
  final spend = SpendTrend.fromOverview(Overview.fromJson(overviewJson()));
  return [
    spendTrendProvider.overrideWith((ref) async => spend),
    planProvider.overrideWith((ref, month) async => MoneyPlan.fromJson(_planJson())),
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
            notificationJson(id: 'n3', kind: 'review_digest', title: '3 payments to check', body: "Trace wasn't sure about these.", link: '/review', data: null, readAt: 1),
          ],
        ],
      ),
    ),
  ];
}

Object? _planJson() {
  return money_plan.planJson();
}

// ---------------------------------------------------------------------------------------------------------------------
// Routes.

class _Route {
  const _Route(this.path, {this.pushed = false, this.signedIn = true, this.seenTour = true});
  final String path;
  final bool pushed;
  final bool signedIn;
  final bool seenTour;

  String get file => path.replaceAll('/', '_');
}

const _routes = <_Route>[
  _Route('/welcome', signedIn: false, seenTour: false),
  _Route('/sign-in', signedIn: false),
  _Route('/sign-up', signedIn: false),
  _Route('/home'),
  _Route('/activity'),
  _Route('/plan'),
  _Route('/accounts'),
  _Route('/review', pushed: true),
  _Route('/weekly-review', pushed: true),
  _Route('/plan/budgets', pushed: true),
  _Route('/plan/recurring', pushed: true),
  _Route('/plan/trends', pushed: true),
  _Route('/accounts/cards', pushed: true),
  _Route('/accounts/cards/acc2', pushed: true),
  _Route('/notifications', pushed: true),
  _Route('/settings', pushed: true),
  _Route('/settings/rationale/sms', pushed: true),
  _Route('/settings/rationale/notification', pushed: true),
  _Route('/settings/notifications', pushed: true),
  _Route('/settings/bank-messages', pushed: true),
  _Route('/settings/bank-apps', pushed: true),
  _Route('/settings/senders', pushed: true),
  _Route('/settings/categories', pushed: true),
  _Route('/settings/battery', pushed: true),
  _Route('/settings/check', pushed: true),
  _Route('/settings/unmatched', pushed: true),
  _Route('/design-system', pushed: true),
];

Widget _app(_Route r) => ProviderScope(
  overrides: [
    ...defaultOverrides(
      FakeNative(connected: r.signedIn),
      defaultTrend: false,
      defaultPlan: false,
      defaultRecurring: false,
      defaultNotifications: false,
    ),
    sessionProvider.overrideWith(() => Session(r.signedIn)),
    onboardingDoneProvider.overrideWith(() => OnboardingDone(r.seenTour)),
    ..._data(),
    platformCapabilitiesProvider.overrideWithValue(const PlatformCapabilities()),
  ],
  retry: (_, _) => null,
  child: const TraceApp(),
);

GoRouter _router(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider);

// ---------------------------------------------------------------------------------------------------------------------
// Sheets, dialogs and menus. Each opens the way the app opens it, over an empty page, as soon as it is drawn.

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

class _FixedUpdate extends AppUpdate {
  _FixedUpdate(this.initial);
  final UpdateState initial;
  @override
  UpdateState build() => initial;
}

final _inbox = Inbox.fromJson(inboxJson());
final _release = AppRelease(
  version: '1.1.0',
  build: 99,
  url: 'https://github.com/TVRCloud/trace/releases/download/v1.1.0/trace-1.1.0-99.apk',
  headline: 'Faster Home and smoother sheets',
  highlights: const ['Home opens instantly', 'Sheets slide with the keyboard', 'New dark mode polish'],
  moreCount: 4,
  sizeBytes: 25 * 1024 * 1024,
  sha256: 'abc',
);

class _Sheet {
  const _Sheet(this.name, this.open, {this.extra = const []});
  final String name;
  final void Function(BuildContext) open;
  final List<Override> extra;
}

Future<void> _noSave(int? paise) async {}

final _sheets = <_Sheet>[
  _Sheet('add_spent', (c) => showAddTransaction(c)),
  _Sheet('add_received', (c) => showAddTransaction(c, kind: 'income')),
  _Sheet('add_moved', (c) => showAddTransaction(c, kind: 'transfer')),
  _Sheet('add_edit', (c) => showEditTransaction(c, receipt.txn())),
  _Sheet('receipt_spent', (c) => showLedgerDetail(c, receipt.txn())),
  _Sheet('receipt_received', (c) => showLedgerDetail(c, receipt.txn(type: 'income', payee: 'Eva Novak', note: 'December pay'))),
  _Sheet('receipt_moved', (c) => showLedgerDetail(c, receipt.txn(type: 'transfer', toAccountId: 'acc2', payee: null))),
  _Sheet(
    'receipt_menu',
    (c) => showAppMenu(
      c,
      anchor: const Rect.fromLTWH(390 - 64, 56, 48, 48),
      items: [
        AppMenuItem(icon: LucideIcons.pencil, label: 'Edit all details', onTap: () {}),
        AppMenuItem(icon: LucideIcons.copy, label: 'Copy reference 0190abcd', onTap: () {}),
        const AppMenuNote('Changed 2 days ago'),
        const AppMenuItem(icon: LucideIcons.trash2, label: 'Delete', destructive: true, enabled: false, reason: "You're offline. Delete waits for a connection."),
      ],
    ),
  ),
  _Sheet(
    'notifications_menu',
    (c) => showAppMenu(
      c,
      anchor: const Rect.fromLTWH(390 - 64, 56, 48, 48),
      items: [AppMenuItem(icon: LucideIcons.trash2, label: 'Delete', destructive: true, onTap: () {})],
    ),
  ),
  _Sheet('txn_review', (c) => showAppSheet<ReviewSheetResult>(c, guardDiscard: true, builder: (_) => TxnReviewSheet(item: _inbox.needsReview[1]))),
  _Sheet('capture_resolve', (c) => showAppSheet<ResolveSheetResult>(c, builder: (_) => CaptureResolveSheet(capture: _inbox.couldntMatch[0]))),
  _Sheet('capture_resolve_2', (c) => showAppSheet<ResolveSheetResult>(c, builder: (_) => CaptureResolveSheet(capture: _inbox.couldntMatch[2]))),
  _Sheet('filter', (c) => showActivityFilterSheet(c, const ActivityFilter())),
  _Sheet('filter_dates', (c) => showActivityFilterSheet(c, const ActivityFilter(), section: FilterSection.dates)),
  _Sheet('filter_categories', (c) => showActivityFilterSheet(c, const ActivityFilter(), section: FilterSection.categories)),
  _Sheet('account_new', (c) => showAccountSheet(c)),
  _Sheet('account_edit', (c) => showAccountSheet(c, account: accountsFixture.first)),
  _Sheet('account_edit_card', (c) => showAccountSheet(c, account: cards.card())),
  _Sheet('account_order', (c) => showAccountOrderSheet(c, accountsFixture)),
  _Sheet('institution_picker', (c) => showInstitutionPicker(c, selectedId: null)),
  _Sheet('account_picker', (c) => showAccountPicker(c, accounts: accountsFixture, selectedId: accountsFixture.first.id, allowAll: true)),
  _Sheet('budget_new', (c) => showBudgetSheet(c, month: DateTime(2026, 11))),
  _Sheet('budget_edit', (c) => showBudgetSheet(c, month: DateTime(2026, 11), budget: budgets.budgetOf(budgets.row('1', 'food', limit: 500000, spent: 120000)))),
  _Sheet('recurring_new', (c) => showRecurringSheet(c)),
  _Sheet('recurring_edit', (c) => showRecurringSheet(c, series: RecurringSeries.fromJson(recurring.seriesJson('r1', nextDue: recurring.day(3))))),
  _Sheet('plan_setup', (c) => showPlanSetup(c)),
  _Sheet('plan_breakdown', (c) => showPlanBreakdown(c)),
  _Sheet(
    'month',
    (c) => showMonthSheet(
      c,
      summary: Summary(accounts: [...accountsFixture, cards.card()]),
      byCategory: const [(category: 'Rent', total: 1500000), (category: 'Food', total: 845050), (category: 'Shopping', total: 329000)],
      hidden: false,
    ),
  ),
  _Sheet('finish_setup', (c) => showFinishSetup(c)),
  _Sheet('spend_limit', (c) => showSpendLimitSheet(c, title: 'Weekly limit', hint: 'Spending per week', current: 500000, save: _noSave)),
  _Sheet('spend_limit_empty', (c) => showSpendLimitSheet(c, title: 'My own daily amount', hint: 'Spending per day', current: null, save: _noSave)),
  _Sheet('delete_account', (c) => showDeleteAccountSheet(c, delete: (_) async {})),
  _Sheet('reauth', (c) => showReauthSheet(c, notFresh: false)),
  _Sheet('reauth_not_fresh', (c) => showReauthSheet(c, notFresh: true)),
  _Sheet(
    'update',
    (c) => showUpdateSheet(c),
    extra: [appUpdateProvider.overrideWith(() => _FixedUpdate(UpdateState(phase: UpdatePhase.available, release: _release)))],
  ),
  _Sheet(
    'update_downloading',
    (c) => showUpdateSheet(c),
    extra: [appUpdateProvider.overrideWith(() => _FixedUpdate(UpdateState(phase: UpdatePhase.downloading, release: _release, progress: 0.4)))],
  ),
  _Sheet('category_new', (c) => showCategorySheet(c)),
  _Sheet(
    'category_edit',
    (c) => showCategorySheet(c, category: Category(id: 'cat-food', kind: 'expense', name: 'Food', icon: 'utensils', color: 'orange', bucket: 'need')),
  ),
  // Confirm dialogs.
  _Sheet(
    'dialog_sign_out',
    (c) => confirmDestructive(
      c,
      title: 'Sign out of Trace?',
      body:
          'Capture turns off and you are signed out on this phone. Anything not yet sent is deleted from the phone. '
          'Your data stays safe in your account.',
      action: 'Sign out',
    ),
  ),
  _Sheet(
    'dialog_discard',
    (c) => confirmDestructive(c, title: 'Discard changes?', body: 'Your changes to this entry will be lost.', action: 'Discard'),
  ),
  _Sheet('dialog_delete_txn', (c) => confirmDestructive(c, title: 'Delete this transaction?', body: 'You can undo this right after.', action: 'Delete')),
  _Sheet(
    'dialog_push_explain',
    (c) => showAppDialog<bool>(
      context: c,
      builder: (ctx) => AlertDialog.adaptive(
        title: const Text('Turn on phone notifications?'),
        content: const Text(
          'Trace will tell you about bills due, budgets and payments to review, even when the app is closed. '
          'Android asks you to allow notifications next. Amounts stay out of them unless you turn on Show amounts.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Not now')),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Continue')),
        ],
      ),
    ),
  ),
  _Sheet(
    'dialog_send_saves',
    (c) => showAppDialog<bool>(
      context: c,
      builder: (ctx) => AlertDialog(
        title: const Text('Send 2 waiting saves to this account?'),
        content: const Text("Trace can't tell whose they are. If they aren't yours, don't send them."),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text("Don't send")),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Send')),
        ],
      ),
    ),
  ),
];

// ---------------------------------------------------------------------------------------------------------------------

void _record(String name, Object e) {
  _failures.add('$name: ${e.toString().split('\n').first}');
}

void main() {
  setUpAll(() async {
    offloadToIsolate = false;
    await loadRealFonts();
    Directory('build/shots/audit').createSync(recursive: true);
  });
  // ignore: invalid_use_of_visible_for_testing_member, tooling test lives in tool/, not test/
  setUp(() => SharedPreferences.setMockInitialValues({}));

  tearDownAll(() {
    final b = StringBuffer('\n=== audit shots summary ===\n');
    b.writeln('failed pictures: ${_failures.length}');
    for (final f in _failures) {
      b.writeln('  FAIL $f');
    }
    b.writeln('pictures with a layout exception: ${_problems.length}');
    for (final p in _problems) {
      b.writeln('  PROBLEM $p');
    }
    // ignore: avoid_print
    print(b);
  });

  // Routes: light 1x, dark 1x, light 2x.
  const routeVariants = [(Brightness.light, 1.0), (Brightness.dark, 1.0), (Brightness.light, 2.0)];
  for (final r in _routes) {
    for (final (b, scale) in routeVariants) {
      final name = 'route_${r.file}_${b.name}_${scale.toInt()}x';
      testWidgets(name, (tester) async {
        try {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(390, scale > 1 ? 4800 : 2400);
          addTearDown(tester.view.reset);
          tester.platformDispatcher.platformBrightnessTestValue = b;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearAllTestValues);
          await tester.pumpWidget(_app(r));
          // The tour loops an animation forever: let it play for a moment instead of settling.
          Future<void> settle() => r.seenTour
              ? tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 10))
              : tester.pump(const Duration(seconds: 1));
          await settle();
          if (r.pushed) {
            _router(tester).push(r.path);
          } else {
            _router(tester).go(r.path);
          }
          await settle();
          final e = tester.takeException();
          if (e != null) _problems.add('$name: ${e.toString().split('\n').first}');
          if (find.byType(NotFoundScreen).evaluate().isNotEmpty) _problems.add('$name: shows NotFoundScreen');
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('$_out/$name.png'));
        } catch (e) {
          _record(name, e);
        }
      });
    }
  }

  // Sheets: light 1x, dark 1x, light 2x.
  for (final s in _sheets) {
    for (final (b, scale) in routeVariants) {
      final name = 'sheet_${s.name}_${b.name}_${scale.toInt()}x';
      testWidgets(name, (tester) async {
        try {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(390, 1000);
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            harness(
              screen: _OpensSheet(s.open),
              brightness: b,
              textScale: scale,
              disableAnimations: true,
              native: FakeNative(),
              extra: [..._data(), ...s.extra],
            ),
          );
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 500));
          }
          final e = tester.takeException();
          if (e != null) _problems.add('$name: ${e.toString().split('\n').first}');
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('$_out/$name.png'));
        } catch (e) {
          _record(name, e);
        }
      });
    }
  }
}
