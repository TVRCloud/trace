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
import 'package:trace_money/core/api/models.dart' show Account, Category;
import 'package:trace_money/core/api/recurring_api.dart';
import 'package:trace_money/core/notifications.dart' show notificationsApiProvider;
import 'package:trace_money/core/offload.dart';
import 'package:trace_money/core/platform_capabilities.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/recurring.dart';
import 'package:trace_money/core/update.dart';
import 'package:trace_money/core/update_models.dart';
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
import 'package:trace_money/router.dart';
import 'package:trace_money/shared/account_picker.dart';
import 'package:trace_money/shared/dialogs.dart';
import 'package:trace_money/shared/menu.dart';
import 'package:trace_money/shared/screen_error.dart';
import 'package:trace_money/shared/sheets.dart';

import '../../test/budgets_test.dart' as budgets;
import '../../test/credit_cards_test.dart' as cards;
import '../../test/helpers/fake_native.dart';
import '../../test/helpers/fake_notifications.dart';
import '../../test/helpers/fixtures.dart';
import '../../test/helpers/fonts.dart';
import 'shots_data.dart';
import '../../test/helpers/harness.dart';
import '../../test/ledger_receipt_test.dart' as receipt;
import '../../test/recurring_test.dart' as recurring;

const _out = '../../build/shots/audit';

/// Failures (a picture that threw) and problems (a picture was drawn but a layout exception was raised).
final _failures = <String>[];
final _problems = <String>[];

// ---------------------------------------------------------------------------------------------------------------------
// Data shared by routes and sheets.

List<Override> _data() => shotsData();

// ---------------------------------------------------------------------------------------------------------------------
// Routes.

/// Which data a route is drawn with: the standard month, Home with nothing to act on, Home for a brand new person, or
/// long lists (to look at the end of a scrolling page).
enum _Scenario { normal, needsEmpty, noAccounts, longLists }

class _Route {
  const _Route(
    this.path, {
    this.pushed = false,
    this.signedIn = true,
    this.seenTour = true,
    this.height = 2400,
    this.scenario = _Scenario.normal,
    this.suffix = '',
  });
  final String path;
  final bool pushed;
  final bool signedIn;
  final bool seenTour;

  /// The canvas height at 1x text (twice that at 2x): short for the pages a phone shows in one screen.
  final double height;
  final _Scenario scenario;

  /// Added to the picture name for a variant of the same route.
  final String suffix;

  String get file => path.replaceAll('/', '_') + suffix;
}

const _routes = <_Route>[
  _Route('/welcome', signedIn: false, seenTour: false, height: 844),
  _Route('/sign-in', signedIn: false, height: 844),
  _Route('/sign-up', signedIn: false, height: 844),
  _Route('/home'),
  _Route('/home', scenario: _Scenario.needsEmpty, suffix: '_needs_empty'),
  _Route('/home', scenario: _Scenario.noAccounts, suffix: '_accounts_empty'),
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
  overrides: shotsMerge([
    ...defaultOverrides(
      FakeNative(connected: r.signedIn),
      defaultTrend: false,
      defaultPlan: false,
      defaultRecurring: false,
      defaultNotifications: false,
      fetcher: r.scenario == _Scenario.longLists ? longFetch : null,
      home: switch (r.scenario) {
        _Scenario.needsEmpty => shotsHome(reviewCount: 0),
        _Scenario.noAccounts => shotsHome(reviewCount: 0, noAccounts: true, noTransactions: true),
        _ => shotsHome(),
      },
    ),
    sessionProvider.overrideWith(() => Session(r.signedIn)),
    onboardingDoneProvider.overrideWith(() => OnboardingDone(r.seenTour)),
    ..._data(),
    if (r.scenario == _Scenario.needsEmpty || r.scenario == _Scenario.noAccounts) ...[
      reviewInboxProvider.overrideWith((ref) async => shotsEmptyInbox),
      recurringProvider.overrideWith((ref) async => <RecurringSeries>[]),
      notificationsApiProvider.overrideWithValue(FakeNotificationsApi()),
    ],
    if (r.scenario == _Scenario.noAccounts) ...[
      accountsProvider.overrideWith((ref) async => <Account>[]),
      managedAccountsProvider.overrideWith((ref) async => <Account>[]),
    ],
    platformCapabilitiesProvider.overrideWithValue(const PlatformCapabilities()),
  ]),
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

final _inbox = shotsInbox;
final _thisMonth = DateTime(DateTime.now().year, DateTime.now().month);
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
  const _Sheet(this.name, this.open, {this.extra = const [], this.height = 1000});
  final String name;
  final double height;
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
  _Sheet('budget_new', (c) => showBudgetSheet(c, month: _thisMonth)),
  _Sheet('budget_edit', (c) => showBudgetSheet(c, month: _thisMonth, budget: budgets.budgetOf(budgets.row('1', 'food', limit: 500000, spent: 120000)))),
  _Sheet('recurring_new', (c) => showRecurringSheet(c)),
  _Sheet('recurring_edit', (c) => showRecurringSheet(c, series: RecurringSeries.fromJson(recurring.seriesJson('r1', nextDue: recurring.day(3))))),
  _Sheet('plan_setup', (c) => showPlanSetup(c)),
  _Sheet('plan_breakdown', (c) => showPlanBreakdown(c)),
  _Sheet(
    'month',
    (c) => showMonthSheet(
      c,
      summary: shotsSummary(),
      byCategory: shotsByCategory,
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
    (c) => showCategorySheet(c, category: Category(id: 'cat-food', kind: 'expense', name: 'Food', icon: 'utensils', color: 'amber', bucket: 'want')),
  ),
  _Sheet(
    'category_edit_tall',
    (c) => showCategorySheet(c, category: Category(id: 'cat-food', kind: 'expense', name: 'Food', icon: 'utensils', color: 'amber', bucket: 'want')),
    height: 1700,
  ),
  _Sheet('category_new_tall', (c) => showCategorySheet(c), height: 1700),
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
          tester.view.physicalSize = Size(390, scale > 1 ? r.height * 2 : r.height);
          addTearDown(tester.view.reset);
          tester.platformDispatcher.platformBrightnessTestValue = b;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearAllTestValues);
          await tester.pumpWidget(_app(r));
          // The tour loops an animation forever, so it never settles. Its first page repeats every 3.6 s and is
          // fully drawn (text, pulse, row) from 2.7 s to 3.3 s: play it to 3.0 s and take the picture there.
          Future<void> settle() => r.seenTour
              ? tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 10))
              : tester.pump(const Duration(milliseconds: 1500));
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

  // Scroll end: a phone-sized window (390 x 844) with long lists, scrolled to the very end, so the clearance between the
  // last row and the dock can be measured. Home (accounts, bills, 5 latest) and Transactions (36 rows).
  const endRoutes = [
    _Route('/home', scenario: _Scenario.longLists, suffix: '_scroll_end'),
    _Route('/activity', scenario: _Scenario.longLists, suffix: '_scroll_end'),
    _Route('/plan', scenario: _Scenario.longLists, suffix: '_scroll_end'),
    _Route('/accounts', scenario: _Scenario.longLists, suffix: '_scroll_end'),
  ];
  for (final r in endRoutes) {
    for (final (b, scale) in routeVariants) {
      final name = 'scrollend_${r.file.replaceFirst(RegExp(r'^_'), '')}_${b.name}_${scale.toInt()}x';
      testWidgets(name, (tester) async {
        try {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(390, 844);
          addTearDown(tester.view.reset);
          tester.platformDispatcher.platformBrightnessTestValue = b;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearAllTestValues);
          await tester.pumpWidget(_app(r));
          Future<void> settle() =>
              tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 10));
          await settle();
          _router(tester).go(r.path);
          await settle();
          for (var i = 0; i < 12; i++) {
            await tester.drag(find.byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical).first, const Offset(0, -3000), warnIfMissed: false);
            await settle();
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

  // Sheets: light 1x, dark 1x, light 2x.
  for (final s in _sheets) {
    for (final (b, scale) in routeVariants) {
      final name = 'sheet_${s.name}_${b.name}_${scale.toInt()}x';
      testWidgets(name, (tester) async {
        try {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(390, s.height);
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
