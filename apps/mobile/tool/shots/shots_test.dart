// Renders the Phase 2 screens to PNGs so a design change can be looked at
// without a phone. Not part of `flutter test` (it lives outside test/).
//
//   flutter test tool/shots/shots_test.dart --update-goldens
//
// Pictures land in build/shots/ (git-ignored): <screen>_<light|dark>.png.
// Fonts are the real Inter files, so text widths match the app.
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:trace_money/core/accounts.dart';
import 'package:trace_money/core/api/aa_api.dart';
import 'package:trace_money/core/api/accounts_api.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/net_worth_api.dart';
import 'package:trace_money/core/net_worth.dart';
import 'package:trace_money/core/bank_sync.dart';
import 'package:trace_money/features/bank_sync/bank_sync_screen.dart';
import 'package:trace_money/features/bank_sync/consent_detail_screen.dart';
import 'package:trace_money/features/bank_sync/link_sheet.dart';
import 'package:trace_money/core/api/budgets_api.dart';
import 'package:trace_money/core/api/envelopes_api.dart';
import 'package:trace_money/core/envelopes.dart';
import 'package:trace_money/features/envelopes/envelope_sheets.dart' show ChoicePill;
import 'package:trace_money/features/envelopes/envelopes_screen.dart';
import 'package:trace_money/core/api/goals_api.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/currencies_api.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/notifications_api.dart';
import 'package:trace_money/core/notifications.dart';
import 'package:trace_money/core/api/data_api.dart';
import 'package:trace_money/core/api/backup_api.dart';
import 'package:trace_money/core/backup.dart';
import 'package:trace_money/core/offload.dart';
import 'package:trace_money/core/api/tax_api.dart';
import 'package:trace_money/core/budgets.dart';
import 'package:trace_money/core/currencies.dart';
import 'package:trace_money/core/data.dart';
import 'package:trace_money/core/goals.dart';
import 'package:trace_money/core/api/holdings_api.dart';
import 'package:trace_money/core/holdings.dart';
import 'package:trace_money/features/investments/investments_screen.dart';
import 'package:trace_money/core/tax.dart';
import 'package:trace_money/core/api/txn_extras_api.dart';
import 'package:trace_money/features/activity/ledger_detail_sheet.dart';
import 'package:trace_money/features/txn_extras/extras_bar.dart';
import 'package:trace_money/features/txn_extras/receipt_widgets.dart';
import 'package:trace_money/features/txn_extras/split_editor.dart';
import 'package:trace_money/features/txn_extras/tag_widgets.dart';
import 'package:image/image.dart' as img;
import 'package:trace_money/features/accounts/accounts_screen.dart';
import 'package:trace_money/features/activity/activity_screen.dart';
import 'package:trace_money/features/activity/add_transaction_sheet.dart';
import 'package:trace_money/features/activity/ledger_row.dart';
import 'package:trace_money/features/activity/txn_sheet_parts.dart';
import 'package:trace_money/shared/widgets.dart';
import 'package:trace_money/features/backup/backup_screen.dart';
import 'package:trace_money/features/budgets/budgets_screen.dart';
import 'package:trace_money/features/data/data_screen.dart';
import 'package:trace_money/features/data/export_screen.dart';
import 'package:trace_money/features/data/import_screen.dart';
import 'package:trace_money/features/data/mapping_sheet.dart';
import 'package:trace_money/core/api/household_api.dart';
import 'package:trace_money/core/household.dart';
import 'package:trace_money/features/goals/goals_screen.dart';
import 'package:trace_money/features/household/accept_sheet.dart';
import 'package:trace_money/features/household/add_shared_sheet.dart';
import 'package:trace_money/features/household/code_sheet.dart';
import 'package:trace_money/features/household/household_screen.dart';
import 'package:trace_money/features/household/invite_sheet.dart';
import 'package:trace_money/features/household/shared_household_screen.dart';
import 'package:trace_money/features/home/spending_card.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/features/tax/deductible_sheet.dart';
import 'package:trace_money/features/tax/tax_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:trace_money/core/anomalies.dart';
import 'package:trace_money/core/api/anomalies_api.dart';
import 'package:trace_money/features/anomalies/anomalies_screen.dart';
import 'package:trace_money/core/alerts.dart';
import 'package:trace_money/features/anomalies/anomaly_settings_sheet.dart';
import 'package:trace_money/features/settings/rationale_screen.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/features/onboarding/onboarding_screen.dart';
import 'package:trace_money/features/review/review_screen.dart';
import 'package:trace_money/core/platform_capabilities.dart';

import '../../test/anomalies_test.dart' show FakeServer, alert;
import '../../test/helpers/aa_fakes.dart';
import '../../test/helpers/backup_fakes.dart';
import '../../test/household_test.dart'
    show FakeHousehold, ownedView, receivedView, shareDoc;
import '../../test/helpers/fake_native.dart';
import '../../test/helpers/fixtures.dart';
import '../../test/helpers/harness.dart';

Future<void> _loadFonts() async {
  Future<void> family(String name, List<String> paths) async {
    final l = FontLoader(name);
    for (final f in paths) {
      l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await l.load();
  }

  // Icon fonts, so glyphs draw instead of boxes. Paths come from the local SDK and pub cache.
  final sdk = File(Platform.resolvedExecutable)
      .parent
      .parent
      .parent; // unused fallback
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? sdk.path;
  await family('MaterialIcons', [
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]);
  final pub =
      '${Platform.environment['HOME']}/.pub-cache/hosted/pub.dev/lucide_icons_flutter-4.0.0/assets';
  await family('packages/lucide_icons_flutter/Lucide', ['$pub/lucide.ttf']);

  await family('Inter', [
    for (final f in ['Regular', 'Medium', 'SemiBold', 'Bold'])
      'assets/fonts/Inter-$f.ttf',
  ]);
  await family('BricolageGrotesque', [
    'assets/fonts/BricolageGrotesque-SemiBold.ttf',
    'assets/fonts/BricolageGrotesque-Bold.ttf',
  ]);
  await family('BricolageGrotesqueDisplay', [
    'assets/fonts/BricolageGrotesqueDisplay-SemiBold.ttf',
    'assets/fonts/BricolageGrotesqueDisplay-Bold.ttf',
  ]);
}

class _Auth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async =>
      (baseUrl: 'https://x.test', authorization: 'Bearer k');
}

class _Fake implements HttpClientAdapter {
  _Fake(this.data);
  final Object data;
  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? s,
    Future<void>? c,
  ) async => ResponseBody.fromString(
    jsonEncode({'success': true, 'data': data, 'requestId': 'r'}),
    200,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
  @override
  void close({bool force = false}) {}
}

Map<String, Object?> _budget(
  String id,
  String cat,
  int limit,
  int spent, {
  int alertAt = 80,
  bool active = true,
}) => {
  '_id': id,
  'category': cat,
  'month': DateTime.now().month,
  'year': DateTime.now().year,
  'limitAmount': limit,
  'alertAt': alertAt,
  'rollover': false,
  'isActive': active,
  'spent': spent,
  'effectiveLimit': limit,
};

Map<String, Object?> _goal(
  String id,
  String name,
  int target,
  int saved,
  String icon, {
  int? days,
}) => {
  '_id': id,
  'name': name,
  'targetAmount': target,
  'savedAmount': saved,
  'isCompleted': saved >= target,
  'icon': icon,
  if (days != null)
    'targetDate': DateTime.now()
        .add(Duration(days: days))
        .toUtc()
        .toIso8601String(),
};

Map<String, Object?> _account(
  String id,
  String name,
  String type,
  int balance, {
  Object? meta,
  List<String>? sms,
  bool archived = false,
}) => {
  '_id': id,
  'name': name,
  'type': type,
  'balance': balance,
  'currency': 'INR',
  if (archived) 'isArchived': true,
  'creditMeta': ?meta,
  'smsLastFour': ?sms,
};

class _Accounts extends AccountsApi {
  _Accounts(this.all) : super(ReviewApi(auth: _Auth()));
  final List<ManagedAccount> all;
  @override
  Future<List<ManagedAccount>> list() async => all;
}

class _Tax extends TaxApi {
  _Tax(this.json) : super(ReviewApi(auth: _Auth()));
  final Map<String, dynamic> json;
  @override
  Future<TaxSummary> summary({int? fy}) async => TaxSummary.fromJson(json);
}

Future<void> _shoot(
  WidgetTester tester,
  String name,
  Widget Function(Brightness) build, {
  double height = 800,
  // Images to decode before the picture is taken (a test clock never finishes decoding by itself).
  List<ImageProvider> warm = const [],
}) async {
  for (final b in [Brightness.light, Brightness.dark]) {
    usePhone(tester, logical: Size(360, height));
    await tester.pumpWidget(build(b));
    if (warm.isNotEmpty) {
      await tester.runAsync(() async {
        for (final p in warm) {
          await precacheImage(p, tester.element(find.byType(MaterialApp)));
        }
      });
    }
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../build/shots/${name}_${b.name}.png'),
    );
  }
}

/// Alerts row as it looks after the phone refused the permission.
class _DeniedAlerts extends AlertsController {
  @override
  AlertsState build() => const AlertsState(denied: true);
}

class _ShotData implements DataApi {
  @override
  Future<ExportFile> exportTransactions({
    String? accountId,
    DateTime? from,
    DateTime? to,
  }) async => const ExportFile(csv: 'a\n1\n', rows: 1204, truncated: false);

  @override
  Future<ImportPreview> preview(
    ImportRequest r,
  ) async => ImportPreview.fromJson({
    'account': {'name': 'HDFC Savings'},
    'headers': ['Date', 'Narration', 'Amount'],
    'mapping': {'date': 'Date', 'amount': 'Amount', 'description': 'Narration'},
    'totalRows': 142,
    'validCount': 136,
    'duplicateCount': 9,
    'invalidCount': 2,
    'importCount': 127,
    'incomeTotal': 8450000,
    'expenseTotal': 5128050,
    'errors': [
      {
        'row': 31,
        'field': 'date',
        'message': 'Cannot read the date "31-13-2026"',
      },
      {'row': 77, 'field': 'amount', 'message': 'Cannot read the amount "n/a"'},
    ],
    'sample': [
      {
        'row': 1,
        'date': '2026-10-05',
        'type': 'expense',
        'amount': 25000,
        'description': 'Swiggy',
        'category': 'food',
        'tags': <String>[],
        'duplicate': false,
      },
      {
        'row': 2,
        'date': '2026-10-06',
        'type': 'income',
        'amount': 8450000,
        'description': 'Salary',
        'category': 'salary',
        'tags': <String>[],
        'duplicate': false,
      },
      {
        'row': 3,
        'date': '2026-10-07',
        'type': 'expense',
        'amount': 129900,
        'description': 'Amazon',
        'category': 'shopping',
        'tags': <String>[],
        'duplicate': true,
      },
    ],
    'ambiguousDates': true,
    'warnings': <String>[],
  });

  @override
  Future<ImportResult> commit(
    ImportRequest r, {
    required String idempotencyKey,
    bool includeDuplicates = false,
    bool adjustBalance = false,
  }) async => ImportResult.fromJson({
    'totalRows': 142,
    'imported': 127,
    'skippedDuplicates': 9,
    'invalidCount': 2,
    'failed': 0,
    'errors': <Object>[],
  });
}

class _ShotFiles implements DataFiles {
  @override
  Future<void> shareCsv({
    required String csv,
    required String fileName,
  }) async {}
  @override
  Future<PickedCsv?> pickCsv() async =>
      const PickedCsv(name: 'hdfc-statement-oct.csv', text: 'x', rows: 142);
  @override
  Future<void> sweep() async {}
}

/// Like [_shoot] but taps through [steps] first, for screens that need a few touches to get where they are going.
Future<void> _shootFlow(
  WidgetTester tester,
  String name,
  Widget Function(Brightness) build,
  Future<void> Function() steps, {
  double height = 800,
}) async {
  for (final b in [Brightness.light, Brightness.dark]) {
    usePhone(tester, logical: Size(360, height));
    await tester.pumpWidget(KeyedSubtree(key: UniqueKey(), child: build(b)));
    await tester.pump(const Duration(seconds: 2));
    await steps();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../build/shots/${name}_${b.name}.png'),
    );
  }
}

void main() {
  setUpAll(() async {
    // A real isolate never finishes under the fake clock a widget test runs in.
    offloadToIsolate = false;
    await _loadFonts();
  });

  testWidgets(
    'plan',
    (t) => _shoot(
      t,
      'plan',
      (b) => harness(
        screen: const PlanScreen(),
        brightness: b,
        native: FakeNative(),
      ),
    ),
  );

  // The Alerts bell (#154): Plan, Activity and Budgets with alerts waiting, Plan with none, at 200% text; Home and Settings have none.
  Future<Object?> unreadInbox(String m, String p, {Object? body, String? idempotencyKey}) async => {
    'items': [
      for (var i = 0; i < 3; i++)
        {
          '_id': 'n$i',
          'type': 'budget_alert',
          'title': 'Food budget at 84%',
          'body': 'You have used 84% of your food budget.',
          'isRead': false,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        },
    ],
    'total': 3,
    'unreadCount': 3,
    'skip': 0,
    'limit': 30,
  };
  final withAlerts = notificationsApiProvider.overrideWithValue(NotificationsApi(unreadInbox));
  for (final scale in [1.0, 2.0]) {
    final x = scale == 1 ? '' : '_2x';
    testWidgets('bell plan$x', (t) async {
      await _shoot(
        t,
        'bell_plan$x',
        (b) => harness(screen: const PlanScreen(), brightness: b, textScale: scale, native: FakeNative(), extra: [withAlerts]),
        height: scale == 1 ? 800 : 1400,
      );
    });
    testWidgets('bell activity$x', (t) async {
      await _shoot(
        t,
        'bell_activity$x',
        (b) => harness(screen: const ActivityScreen(), brightness: b, textScale: scale, native: FakeNative(), extra: [withAlerts]),
      );
    });
    testWidgets('bell goals$x', (t) async {
      Future<Object?> call(String m, String p, {Object? body, String? idempotencyKey}) async => [
        _goal('1', 'Trip to Goa', 5000000, 1250000, '✈️', days: 90),
      ];
      await _shoot(
        t,
        'bell_goals$x',
        (b) => harness(
          screen: const GoalsScreen(),
          brightness: b,
          textScale: scale,
          native: FakeNative(),
          extra: [withAlerts, goalsApiProvider.overrideWithValue(GoalsApi(call))],
        ),
        height: scale == 1 ? 700 : 1100,
      );
    });
  }
  testWidgets('bell none on settings', (t) async {
    await _shoot(
      t,
      'bell_settings',
      (b) => harness(screen: const SettingsScreen(), brightness: b, native: FakeNative(), extra: [withAlerts]),
      height: 700,
    );
  });

  testWidgets('budgets', (t) async {
    final dio = Dio()
      ..httpClientAdapter = _Fake([
        _budget('1', 'food', 1200000, 1010000),
        _budget('2', 'shopping', 800000, 910000),
        _budget('3', 'transport', 400000, 90000),
        _budget('4', 'entertainment', 300000, 0, active: false),
      ]);
    final api = BudgetsApi(ReviewApi(auth: _Auth(), dio: dio));
    await _shoot(
      t,
      'budgets',
      (b) => harness(
        screen: const BudgetsScreen(),
        brightness: b,
        native: FakeNative(),
        extra: [budgetsApiProvider.overrideWithValue(api)],
      ),
      height: 900,
    );
  });

  // Envelopes (#68): the plan with money left to assign, over-assigned, an empty month, mode off, 200% text, and the move sheet.
  Map<String, Object?> envPlan({
    bool enabled = true,
    int income = 6500000,
    List<Map<String, Object?>>? list,
    bool hasPrevious = false,
    List<Map<String, Object?>> suggested = const [],
    List<Map<String, Object?>> moves = const [],
  }) {
    Map<String, Object?> e(String c, int a, int sp) => {
      'category': c,
      'assigned': a,
      'spent': sp,
      'left': a - sp,
      'overspent': sp > a,
    };
    final envelopes =
        list ??
        [
          e('rent', 2200000, 2200000),
          e('food', 1200000, 1010000),
          e('transport', 400000, 520000),
          e('entertainment', 500000, 90000),
        ];
    final assigned = envelopes.fold<int>(
      0,
      (a, x) => a + (x['assigned']! as int),
    );
    final now = DateTime.now();
    return {
      'enabled': enabled,
      'month': monthKey(DateTime(now.year, now.month)),
      'currency': 'INR',
      'exponent': 2,
      'income': income,
      'assigned': assigned,
      'unassigned': income - assigned,
      'overAssigned': income - assigned < 0,
      'envelopes': envelopes,
      'suggested': suggested,
      'moves': moves,
      'previousMonth': monthKey(DateTime(now.year, now.month - 1)),
      'hasPrevious': hasPrevious,
    };
  }

  Widget envScreen(
    Brightness b,
    Map<String, Object?> plan, {
    double scale = 1,
  }) => harness(
    screen: const EnvelopesScreen(),
    brightness: b,
    textScale: scale,
    native: FakeNative(),
    extra: [
      envelopesApiProvider.overrideWithValue(
        EnvelopesApi(
          ReviewApi(auth: _Auth(), dio: Dio()..httpClientAdapter = _Fake(plan)),
        ),
      ),
    ],
  );

  testWidgets('envelopes', (t) async {
    await _shoot(
      t,
      'envelopes',
      (b) => envScreen(
        b,
        envPlan(
          suggested: [
            {'category': 'fuel', 'limitAmount': 300000},
          ],
          moves: [
            {
              'from': 'food',
              'to': 'transport',
              'amount': 50000,
              'at': DateTime.now().toIso8601String(),
            },
          ],
        ),
      ),
      height: 1500,
    );
  });

  testWidgets('envelopes over-assigned', (t) async {
    await _shoot(
      t,
      'envelopes_over',
      (b) => envScreen(b, envPlan(income: 3000000)),
      height: 1100,
    );
  });

  testWidgets('envelopes all assigned', (t) async {
    await _shoot(
      t,
      'envelopes_settled',
      (b) => envScreen(b, envPlan(income: 4300000)),
      height: 1100,
    );
  });

  testWidgets('envelopes empty month', (t) async {
    await _shoot(
      t,
      'envelopes_empty',
      (b) => envScreen(b, envPlan(income: 0, list: [], hasPrevious: true)),
    );
  });

  testWidgets('envelopes off', (t) async {
    await _shoot(t, 'envelopes_off', (b) => envScreen(b, {'enabled': false}));
  });

  testWidgets('envelopes at 200% text', (t) async {
    await _shoot(
      t,
      'envelopes_2x',
      (b) => envScreen(b, envPlan(), scale: 2),
      height: 2600,
    );
  });

  testWidgets('envelopes move sheet', (t) async {
    await _shootFlow(
      t,
      'envelopes_move',
      (b) => envScreen(b, envPlan()),
      () async {
        await t.ensureVisible(find.text('Move money'));
        await t.pump(const Duration(milliseconds: 300));
        await t.tap(find.text('Move money'));
        await t.pump(const Duration(seconds: 1));
        await t.tap(find.widgetWithText(ChoicePill, 'Food').first);
        await t.pump(const Duration(milliseconds: 300));
        await t.tap(find.widgetWithText(ChoicePill, 'Entertainment').last);
        await t.pump(const Duration(milliseconds: 300));
        await t.enterText(find.byKey(const ValueKey('move-amount')), '2500');
      },
      height: 900,
    );
  });

  testWidgets('goals', (t) async {
    final goals = [
      _goal('1', 'Trip to Goa', 5000000, 1250000, '✈️', days: 90),
      _goal('2', 'Laptop', 100000, 100000, '💻'),
      _goal('3', 'Emergency fund', 20000000, 6200000, '🛟'),
    ];
    Future<Object?> call(
      String m,
      String p, {
      Object? body,
      String? idempotencyKey,
    }) async => goals;
    await _shoot(
      t,
      'goals',
      (b) => harness(
        screen: const GoalsScreen(),
        brightness: b,
        native: FakeNative(),
        extra: [goalsApiProvider.overrideWithValue(GoalsApi(call))],
      ),
      height: 900,
    );
  });

  testWidgets('accounts', (t) async {
    final fake = _Accounts([
      ManagedAccount.fromJson(
        _account('a1', 'HDFC Bank', 'bank', 12450000, sms: ['1234']),
      ),
      ManagedAccount.fromJson(
        _account(
          'c1',
          'Axis Magnus',
          'credit_card',
          -420000,
          meta: {
            'network': 'visa',
            'lastFourDigits': '4242',
            'creditLimit': 15000000,
            'billingCycleDay': 5,
            'paymentDueDay': 25,
          },
          sms: <String>[],
        ),
      ),
      ManagedAccount.fromJson(_account('w1', 'Wallet', 'cash', 320000)),
      ManagedAccount.fromJson(
        _account('o1', 'Old wallet', 'wallet', 0, archived: true),
      ),
    ]);
    await _shoot(
      t,
      'accounts',
      (b) => harness(
        screen: const AccountsScreen(asTab: true),
        brightness: b,
        native: FakeNative(),
        extra: [accountsApiProvider.overrideWithValue(fake), _accountsWorth],
      ),
      height: 1900,
    );
  });
  // Tags, split and receipts (Phase 6).
  final receiptPng = () {
    final im = img.Image(width: 300, height: 420);
    img.fill(im, color: img.ColorRgb8(250, 248, 242));
    for (var y = 40; y < 380; y += 22) {
      img.drawLine(
        im,
        x1: 30,
        y1: y,
        x2: 30 + (y % 3 == 0 ? 240 : 170),
        y2: y,
        color: img.ColorRgb8(90, 90, 90),
        thickness: 3,
      );
    }
    return Uint8List.fromList(img.encodePng(im));
  }();

  testWidgets('split editor', (t) async {
    for (final scale in [1.0, 2.0]) {
      await _shoot(
        t,
        'split${scale == 2 ? '_2x' : ''}',
        (b) => harness(
          screen: const Scaffold(
            body: SplitEditorSheet(
              total: 245000,
              initial: [
                SplitLine(category: 'groceries', amount: 150000),
                SplitLine(category: 'entertainment', amount: 60000),
                SplitLine(category: 'bills', amount: 30000),
              ],
            ),
          ),
          brightness: b,
          textScale: scale,
          native: FakeNative(),
        ),
        height: 900,
      );
    }
  });

  testWidgets('extras bar', (t) async {
    for (final scale in [1.0, 2.0]) {
      await _shoot(
        t,
        'extras${scale == 2 ? '_2x' : ''}',
        (b) => harness(
          screen: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: SingleChildScrollView(
                child: ExtrasBar(
                  tags: const ['trip', 'work lunch'],
                  split: const [
                    SplitLine(category: 'food', amount: 150000),
                    SplitLine(category: 'transport', amount: 95000),
                  ],
                  splitValid: true,
                  canSplit: true,
                  receipts: [
                    PendingReceipt(receiptPng),
                    PendingReceipt(receiptPng),
                  ],
                  hidden: false,
                  enabled: true,
                  onTags: () {},
                  onSplit: () {},
                  onAddReceipt: () {},
                  onRemoveReceipt: (_) {},
                  onOpenReceipt: (_) {},
                ),
              ),
            ),
          ),
          brightness: b,
          textScale: scale,
          native: FakeNative(),
        ),
        height: 600,
        warm: [ResizeImage(MemoryImage(receiptPng), width: 228)],
      );
    }
  });

  testWidgets('tags sheet', (t) async {
    await _shoot(
      t,
      'tags',
      (b) => harness(
        screen: Scaffold(body: _TagsShot()),
        brightness: b,
        native: FakeNative(),
        extra: [
          txnExtrasApiProvider.overrideWithValue(_ShotExtras(receiptPng)),
        ],
      ),
      height: 640,
    );
  });

  testWidgets('detail with extras', (t) async {
    final row = LedgerTransaction.fromJson({
      '_id': 'l9',
      'account': 'acc1',
      'type': 'expense',
      'amount': 150000,
      'category': 'groceries',
      'description': 'Big Bazaar',
      'date': DateTime.now().toUtc().toIso8601String(),
      'source': 'manual',
      'tags': ['trip', 'family'],
      'splitGroupId': 'g1',
    });
    for (final scale in [1.0, 2.0]) {
      await _shoot(
        t,
        'detail_extras${scale == 2 ? '_2x' : ''}',
        (b) => harness(
          screen: Scaffold(body: LedgerDetailSheet(txn: row)),
          brightness: b,
          textScale: scale,
          native: FakeNative(),
          extra: [
            txnExtrasApiProvider.overrideWithValue(_ShotExtras(receiptPng)),
          ],
        ),
        height: 2000,
        warm: [ResizeImage(MemoryImage(receiptPng), width: 228)],
      );
    }
  });
  // Multi-currency: the add form on dollars, the picker, a ledger row and its detail.
  final fx = CurrencyTable.fromJson({
    'base': 'INR',
    'canChangeBase': false,
    'currencies': [
      {'code': 'INR', 'name': 'Indian Rupee', 'exponent': 2},
      {'code': 'USD', 'name': 'US Dollar', 'exponent': 2},
      {'code': 'EUR', 'name': 'Euro', 'exponent': 2},
      {'code': 'JPY', 'name': 'Japanese Yen', 'exponent': 0},
      {'code': 'KWD', 'name': 'Kuwaiti Dinar', 'exponent': 3},
    ],
    'rates': {'USD': 83.3333, 'EUR': 90.1, 'JPY': 0.55, 'KWD': 270.5},
    'rateDate': DateTime.utc(2026, 10, 24).toIso8601String(),
    'stale': false,
  });
  final foreign = LedgerTransaction.fromJson({
    '_id': 'f1',
    'account': 'acc1',
    'type': 'expense',
    'amount': 104167,
    'currency': 'INR',
    'category': 'food',
    'description': 'Sushi Bar',
    'date': DateTime.utc(2026, 10, 20, 12).toIso8601String(),
    'source': 'manual',
    'originalAmount': 1250,
    'originalCurrency': 'USD',
    'originalExponent': 2,
    'rate': 83.3333,
    'rateDate': DateTime.utc(2026, 10, 20).toIso8601String(),
    'rateSource': 'provider',
  });

  for (final scale in [1.0, 2.0]) {
    for (final b in [Brightness.light, Brightness.dark]) {
      testWidgets('fx add ${b.name} ${scale}x', (t) async {
        usePhone(t, logical: const Size(360, 800));
        await t.pumpWidget(
          harness(
            screen: const ActivityScreen(),
            brightness: b,
            textScale: scale,
            native: FakeNative(),
            defaultCurrencies: false,
            extra: [currenciesProvider.overrideWith((ref) async => fx)],
          ),
        );
        await t.pumpAndSettle();
        addTransactionFlow(t.element(find.byType(ActivityScreen)));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const Key('currencyChip')));
        await t.pumpAndSettle();
        if (scale == 1.0 && b == Brightness.light) {
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('../../build/shots/fx_picker_light.png'),
          );
        }
        await t.tap(find.byKey(const ValueKey('currency-USD')));
        await t.pumpAndSettle();
        for (final k in '1250.5'.split('')) {
          await t.tap(
            find.descendant(
              of: find.byType(AmountKeypad),
              matching: find.text(k),
            ),
          );
          await t.pump();
        }
        await t.pumpAndSettle();
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            '../../build/shots/fx_add_${b.name}_${scale == 1.0 ? '1x' : '2x'}.png',
          ),
        );
      });
    }
  }

  for (final b in [Brightness.light, Brightness.dark]) {
    testWidgets('fx ledger ${b.name}', (t) async {
      usePhone(t, logical: const Size(360, 700));
      await t.pumpWidget(
        harness(
          screen: Scaffold(
            body: ListView(
              children: [
                GroupedSection(
                  header: 'Today',
                  dividerIndent: LedgerRow.dividerIndent,
                  children: [LedgerRow(txn: foreign, accountName: 'HDFC Bank')],
                ),
                const SizedBox(height: 16),
                SizedBox(height: 520, child: LedgerDetailSheet(txn: foreign)),
              ],
            ),
          ),
          brightness: b,
          native: FakeNative(),
        ),
      );
      await t.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../../build/shots/fx_ledger_${b.name}.png'),
      );
    });
  }
  Widget dataHarness(Widget screen, Brightness b, {double scale = 1}) =>
      harness(
        screen: screen,
        brightness: b,
        textScale: scale,
        native: FakeNative(),
        extra: [
          dataApiProvider.overrideWithValue(_ShotData()),
          dataFilesProvider.overrideWithValue(_ShotFiles()),
        ],
      );

  testWidgets(
    'data',
    (t) => _shoot(
      t,
      'data',
      (b) => dataHarness(const DataScreen(), b),
      height: 520,
    ),
  );

  testWidgets(
    'export',
    (t) => _shoot(
      t,
      'export',
      (b) => dataHarness(const ExportScreen(), b),
      height: 900,
    ),
  );

  testWidgets(
    'import-start',
    (t) => _shoot(
      t,
      'import_start',
      (b) => dataHarness(const ImportScreen(), b),
      height: 900,
    ),
  );

  testWidgets('import-preview', (t) async {
    await _shootFlow(
      t,
      'import_preview',
      (b) => dataHarness(const ImportScreen(), b),
      () async {
        await t.tap(find.text('HDFC Savings'));
        await t.pump(const Duration(seconds: 1));
        await t.tap(find.text('Choose a CSV file'));
        await t.pump(const Duration(seconds: 1));
        await t.tap(find.text('Day first'));
        await t.pump(const Duration(seconds: 1));
      },
      height: 2100,
    );
  });

  testWidgets('import-preview-2x', (t) async {
    for (final b in [Brightness.light]) {
      usePhone(t, logical: const Size(360, 3400));
      await t.pumpWidget(dataHarness(const ImportScreen(), b, scale: 2));
      await t.pump(const Duration(seconds: 2));
      await t.tap(find.text('HDFC Savings'));
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('Choose a CSV file'));
      await t.pump(const Duration(seconds: 3));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../../build/shots/import_preview_2x_${b.name}.png'),
      );
    }
  });

  testWidgets('import-mapping', (t) async {
    for (final b in [Brightness.light, Brightness.dark]) {
      usePhone(t, logical: const Size(360, 1000));
      await t.pumpWidget(
        harness(
          screen: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showMappingSheet(
                    context,
                    headers: const [
                      'When',
                      'Narration',
                      'Withdrawal',
                      'Deposit',
                    ],
                    initial: const ImportMapping(
                      date: 'When',
                      description: 'Narration',
                    ),
                    missing: const ['amount'],
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
          brightness: b,
          native: FakeNative(),
        ),
      );
      await t.tap(find.text('open'));
      await t.pump(const Duration(seconds: 2));
      await t.pump(const Duration(seconds: 1));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../../build/shots/import_mapping_${b.name}.png'),
      );
    }
  });

  testWidgets('import-done', (t) async {
    await _shootFlow(
      t,
      'import_done',
      (b) => dataHarness(const ImportScreen(), b),
      () async {
        await t.tap(find.text('HDFC Savings'));
        await t.pump(const Duration(seconds: 1));
        await t.tap(find.text('Choose a CSV file'));
        await t.pump(const Duration(seconds: 1));
        await t.tap(find.text('Day first'));
        await t.pump(const Duration(seconds: 1));
        await t.tap(find.widgetWithText(FilledButton, 'Add 127 transactions'));
        await t.pump(const Duration(seconds: 1));
      },
      height: 2100,
    );
  });
  // Backup and restore: the screen, then each step of both sheets. `<name>_<light|dark>[_2x].png`.
  for (final (step, scale) in [
    ('screen', 1.0),
    ('form', 1.0),
    ('ready', 1.0),
    ('restore', 1.0),
    ('preview', 1.0),
    ('form', 2.0),
    ('preview', 2.0),
  ]) {
    testWidgets('backup $step ${scale}x', (t) async {
      for (final b in [Brightness.light, Brightness.dark]) {
        usePhone(t);
        final server = FakeBackupServer()
          ..made = madeDoc(
            warnings: ['2 receipts are not included in the backup.'],
          )
          ..report = ({required dryRun}) => reportDoc(
            dryRun: dryRun,
            warnings: [
              'Balances of accounts that already exist here are not recalculated.',
            ],
            baseCurrency: {'inBackup': 'USD', 'current': null, 'willSet': true},
          );
        final files = FakeFiles()..next = backupFile();
        await t.pumpWidget(
          harness(
            screen: const BackupScreen(),
            brightness: b,
            textScale: scale,
            native: FakeNative(),
            extra: [
              backupApiProvider.overrideWithValue(BackupApi(server.call)),
              backupFilesProvider.overrideWithValue(files),
            ],
          ),
        );
        await t.pumpAndSettle();
        Future<void> tapKey(String k) async {
          await t.scrollUntilVisible(
            find.byKey(ValueKey(k)).hitTestable(),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await t.tap(find.byKey(ValueKey(k)));
          await t.pumpAndSettle();
        }

        Future<void> type(String k, String v) async {
          await t.enterText(find.byKey(ValueKey(k)), v);
          await t.pumpAndSettle();
        }

        if (step == 'form' || step == 'ready') {
          await tapKey('backup-start');
          await type('backup-pass', goodPass);
          await type('backup-again', goodPass);
          if (step == 'ready') {
            await t.tap(find.text('Make backup'));
            await t.pump(const Duration(seconds: 1));
            await t.pumpAndSettle();
          }
        }
        if (step == 'restore' || step == 'preview') {
          await tapKey('restore-start');
          await type('restore-pass', goodPass);
          if (step == 'preview') {
            await t.tap(find.text('Check backup'));
            await t.pump(const Duration(seconds: 1));
            await t.pumpAndSettle();
          }
        }
        final x = scale == 2 ? '_2x' : '';
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('../../build/shots/backup_${step}_${b.name}$x.png'),
        );
      }
    });
  }
  testWidgets('tax', (t) async {
    final api = _Tax(taxJson());
    for (final scale in [1.0, 2.0]) {
      await _shoot(
        t,
        scale == 1 ? 'tax' : 'tax_2x',
        (b) => harness(
          screen: TaxScreen(now: DateTime(2026, 10, 25)),
          brightness: b,
          textScale: scale,
          native: FakeNative(),
          extra: [taxApiProvider.overrideWithValue(api)],
        ),
        height: 2000,
      );
    }
  });

  testWidgets('tax deductible sheet', (t) async {
    final api = _Tax(taxJson());
    await _shoot(
      t,
      'tax_sheet',
      (b) => harness(
        screen: const Scaffold(body: DeductibleSheet(fy: null)),
        brightness: b,
        native: FakeNative(),
        extra: [taxApiProvider.overrideWithValue(api)],
      ),
      height: 800,
    );
  });

  testWidgets('household', (t) async {
    final server = FakeHousehold(
      owned: [
        shareDoc(
          id: 'o-a',
          status: 'pending',
          memberEmail: 'ravi@example.com',
          memberName: null,
          accountIds: const ['acc1'],
        ),
        shareDoc(
          id: 'o-b',
          memberName: 'Meera Nair',
          role: 'editor',
          budgets: true,
        ),
      ],
      received: [
        shareDoc(
          id: 'r-a',
          status: 'pending',
          ownerName: 'Asha Rao',
          ownerId: 'o2',
        ),
        shareDoc(id: 'r-b', ownerName: 'Dev Patel', ownerId: 'o3'),
      ],
    );
    final api = HouseholdApi(server.call);
    for (final scale in [1.0, 2.0]) {
      await _shoot(
        t,
        scale == 1 ? 'household' : 'household_2x',
        (b) => harness(
          screen: const HouseholdScreen(),
          brightness: b,
          textScale: scale,
          native: FakeNative(),
          extra: [householdApiProvider.overrideWithValue(api)],
        ),
        height: scale == 1 ? 900 : 1900,
      );
    }
  });

  testWidgets('household shared', (t) async {
    final server =
        FakeHousehold(received: [shareDoc(role: 'editor', budgets: true)])
          ..role = 'editor'
          ..budgets = true
          ..ledgerCount = 4;
    final api = HouseholdApi(server.call);
    for (final scale in [1.0, 2.0]) {
      await _shoot(
        t,
        scale == 1 ? 'household_shared' : 'household_shared_2x',
        (b) => harness(
          screen: const SharedHouseholdScreen(ownerId: 'o1'),
          brightness: b,
          textScale: scale,
          native: FakeNative(),
          extra: [householdApiProvider.overrideWithValue(api)],
        ),
        height: scale == 1 ? 1800 : 3600,
      );
    }
  });

  testWidgets('household sheets', (t) async {
    final server = FakeHousehold();
    final api = HouseholdApi(server.call);
    final invite = HouseholdShare.owned(
      ownedView(
        shareDoc(
          status: 'pending',
          memberEmail: 'ravi@example.com',
          memberName: null,
        ),
      ),
    );
    final received = HouseholdShare.received(
      receivedView(
        shareDoc(status: 'pending', ownerName: 'Asha Rao', ownerId: 'o2'),
      ),
    );
    final sheets = <String, Widget>{
      'household_invite': const InviteSheet(),
      'household_code': CodeSheet(share: invite),
      'household_join': AcceptSheet(invite: received),
      'household_add': AddSharedSheet(
        ownerId: 'o1',
        data: SharedAccounts.fromJson(sharedAccountsShot),
      ),
    };
    for (final scale in [1.0, 2.0]) {
      for (final e in sheets.entries) {
        await _shoot(
          t,
          scale == 1 ? e.key : '${e.key}_2x',
          (b) => harness(
            screen: Scaffold(
              body: Align(alignment: Alignment.bottomCenter, child: e.value),
            ),
            brightness: b,
            textScale: scale,
            native: FakeNative(),
            extra: [
              householdApiProvider.overrideWithValue(api),
              shareCodeProvider.overrideWith(() => _HeldCode(invite.id)),
            ],
          ),
          height: 800,
        );
      }
    }
  });

  testWidgets('anomalies', (t) async {
    final server = FakeServer([
      alert('a'),
      alert('b', kind: 'duplicate_charge', category: 'shopping', amount: 129900, tx: 'l3', data: {'otherTransaction': 'l9', 'windowMinutes': 5}),
      alert('c', kind: 'category_jump', category: 'travel', amount: 900000, tx: null, data: {'baseline': 300000, 'monthToDate': 900000, 'month': '2026-10', 'elapsedDays': 12, 'factor': 2}),
      alert('d', status: 'dismissed', category: 'fuel', tx: 'l5'),
      alert('e', status: 'reported', category: 'groceries', tx: 'l5'),
    ], settings: {'enabled': true, 'mutedCategories': ['rent', 'electricity']});
    for (final scale in [1.0, 2.0]) {
      await _shoot(
        t,
        scale == 1 ? 'anomalies' : 'anomalies_2x',
        (b) => harness(
          screen: const AnomaliesScreen(),
          brightness: b,
          textScale: scale,
          native: FakeNative(),
          extra: [anomaliesApiProvider.overrideWithValue(AnomaliesApi(server.call))],
        ),
        height: scale == 1 ? 1500 : 3400,
      );
    }
    for (final scale in [1.0, 2.0]) {
      await _shoot(
        t,
        scale == 1 ? 'anomaly_settings' : 'anomaly_settings_2x',
        (b) => harness(
          screen: const Scaffold(body: Align(alignment: Alignment.bottomCenter, child: AnomalySettingsSheet())),
          brightness: b,
          textScale: scale,
          native: FakeNative(),
          extra: [anomaliesApiProvider.overrideWithValue(AnomaliesApi(server.call))],
        ),
        height: scale == 1 ? 900 : 1700,
      );
    }
  });

  testWidgets('alerts_on_this_phone', (t) async {
    for (final scale in [1.0, 2.0]) {
      await _shoot(
        t,
        scale == 1 ? 'alerts_settings' : 'alerts_settings_2x',
        (b) => harness(screen: const SettingsScreen(), brightness: b, textScale: scale, native: FakeNative()),
        height: scale == 1 ? 2700 : 6200,
      );
    }
  });

  testWidgets('alerts_denied', (t) async {
    await _shoot(
      t,
      'alerts_settings_denied',
      (b) => harness(
        screen: const SettingsScreen(),
        brightness: b,
        native: FakeNative(),
        extra: [alertsProvider.overrideWith(_DeniedAlerts.new)],
      ),
      height: 2700,
    );
  });

  testWidgets('alerts_rationale', (t) async {
    for (final scale in [1.0, 2.0]) {
      await _shoot(
        t,
        scale == 1 ? 'alerts_rationale' : 'alerts_rationale_2x',
        (b) => harness(
          screen: const RationaleScreen(channel: RationaleChannel.alerts),
          brightness: b,
          textScale: scale,
          native: FakeNative(),
        ),
        height: scale == 1 ? 800 : 1500,
      );
    }
  });

  testWidgets('investments', (t) async {
    String day(int ahead) {
      final d = DateTime.now().add(Duration(days: ahead));
      return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    }

    Map<String, Object?> h(String id, String name, String kind, int invested, int value, {String? units, Map<String, Object?>? sip, Map<String, Object?>? fd}) => {
      'id': id,
      'name': name,
      'kind': kind,
      'note': null,
      'units': units,
      'invested': invested,
      'value': value,
      'gain': value - invested,
      'gainPercent': invested == 0 ? null : ((value - invested) * 1000 / invested).round() / 10,
      'valueUpdatedAt': DateTime.now().subtract(const Duration(days: 3)).toUtc().toIso8601String(),
      'sip': sip,
      'fd': fd,
    };
    final sip = {'amount': 500000, 'dayOfMonth': 5, 'startDay': '2026-01-05', 'active': true, 'nextDue': day(9)};
    final list = [
      h('1', 'Nifty 50 index fund', 'mutual_fund', 6000000, 7120000, units: '412.381', sip: sip),
      h('2', 'Infosys', 'stock', 2500000, 2310000, units: '15'),
      h('3', 'Sovereign gold bond', 'gold', 1800000, 2240000, units: '30'),
      h('4', 'Bank FD', 'fixed_deposit', 5000000, 5180000, fd: {
        'principal': 5000000,
        'rateBps': 710,
        'startDay': '2026-03-12',
        'maturityDay': day(214),
        'accrued': 180000,
        'maturityValue': 5355000,
        'termDays': 365,
        'daysToMaturity': 214,
        'matured': false,
      }),
    ];
    Map<String, Object?> kind(String k, List<Map<String, Object?>> rows) => {
      'kind': k,
      'count': rows.length,
      'invested': rows.fold<int>(0, (a, r) => a + (r['invested']! as int)),
      'value': rows.fold<int>(0, (a, r) => a + (r['value']! as int)),
      'gain': rows.fold<int>(0, (a, r) => a + (r['gain']! as int)),
    };
    final doc = {
      'holdings': list,
      'totals': {'count': 4, 'invested': 15300000, 'value': 16850000, 'gain': 1550000, 'gainPercent': 10.1},
      'byKind': [
        kind('mutual_fund', [list[0]]),
        kind('fixed_deposit', [list[3]]),
        kind('gold', [list[2]]),
        kind('stock', [list[1]]),
      ],
      'upcomingSips': [
        {'holdingId': '1', 'name': 'Nifty 50 index fund', 'amount': 500000, 'date': day(9)},
      ],
    };
    final api = HoldingsApi((m, p, {body, idempotencyKey}) async => p.endsWith('/holdings') ? doc : {...list[0], 'history': <Object>[]});
    Widget screenAt(Brightness b, double scale) => harness(
      screen: const InvestmentsScreen(),
      brightness: b,
      textScale: scale,
      native: FakeNative(),
      extra: [holdingsApiProvider.overrideWithValue(api)],
    );
    Widget screen(Brightness b) => screenAt(b, 1);
    Widget screen2x(Brightness b) => screenAt(b, 2);
    await _shoot(t, 'investments', screen, height: 1900);
    await _shoot(t, 'investments_2x', screen2x, height: 3600);
    await _shootFlow(t, 'investments_add_fd', screen, () async {
      await t.tap(find.byTooltip('Add an investment'));
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('Fixed deposit').last);
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(seconds: 1));
    });
    await _shootFlow(t, 'investments_value', screen, () async {
      await t.scrollUntilVisible(find.text('Infosys'), 300, scrollable: find.byType(Scrollable).first);
      await t.tap(find.text('Infosys').first);
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(seconds: 1));
      await t.ensureVisible(find.byKey(const ValueKey('holding-update-value')));
      await t.tap(find.byKey(const ValueKey('holding-update-value')));
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('Price per unit'));
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(seconds: 1));
      await t.enterText(find.byKey(const ValueKey('holding-price')), '1540.5');
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(seconds: 1));
    });
    // The same sheets at 200% text.
    await _shootFlow(t, 'investments_add_fd_2x', screen2x, () async {
      await t.tap(find.byTooltip('Add an investment'));
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('Fixed deposit').last);
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(seconds: 1));
    });
    await _shootFlow(t, 'investments_value_2x', screen2x, () async {
      await t.scrollUntilVisible(find.text('Infosys'), 300, scrollable: find.byType(Scrollable).first);
      await t.tap(find.text('Infosys').first);
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(seconds: 1));
    });
  });

  testWidgets('spending', (t) async {
    const rows = [
      (category: 'food', total: 1250000),
      (category: 'shopping', total: 820000),
      (category: 'transport', total: 410000),
      (category: 'bills', total: 260000),
      (category: 'entertainment', total: 90000),
      (category: 'health', total: 40000),
    ];
    await _shoot(
      t,
      'spending',
      (b) => harness(
        screen: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: SingleChildScrollView(
              child: SpendingCard(byCategory: rows, hidden: false),
            ),
          ),
        ),
        brightness: b,
        native: FakeNative(),
      ),
      height: 520,
    );
  });

  // Bank sync (ticket 66): the states of the list, a link with its accounts, and the link sheet.
  for (final scale in [1.0, 2.0]) {
    final x = scale == 1 ? '' : '_2x';
    final active = FakeAaServer(
      consents: [
        consentDoc(
          lastSyncAt: DateTime(2026, 10, 25, 9).toUtc().toIso8601String(),
          linked: [
            linkedDoc(mapped: 'acc1', until: '2026-10-24T00:00:00.000Z'),
            linkedDoc(id: 'l2', bank: 'ICICI Bank', last4: '9876'),
          ],
        ),
        consentDoc(id: 'c2', status: 'pending', linked: []),
        consentDoc(id: 'c3', status: 'expired', linked: [linkedDoc(id: 'l3', bank: 'Axis Bank', last4: '4455')]),
      ],
    );
    Widget aaApp(FakeAaServer srv, Widget screen, Brightness b) =>
        harness(screen: screen, brightness: b, textScale: scale, native: FakeNative(), extra: [aaApiProvider.overrideWithValue(AaApi(srv.call))]);
    testWidgets('bank sync list ${scale}x', (t) async {
      await _shoot(t, 'bank_sync_list$x', (b) => aaApp(active, const BankSyncScreen(), b), height: 1100);
    });
    testWidgets('bank sync empty ${scale}x', (t) async {
      await _shoot(t, 'bank_sync_empty$x', (b) => aaApp(FakeAaServer(), const BankSyncScreen(), b), height: 900);
    });
    testWidgets('bank sync not set up ${scale}x', (t) async {
      await _shoot(t, 'bank_sync_off$x', (b) => aaApp(FakeAaServer(configured: false, provider: null), const BankSyncScreen(), b), height: 700);
    });
    testWidgets('bank sync detail ${scale}x', (t) async {
      await _shoot(t, 'bank_sync_detail$x', (b) => aaApp(active, const ConsentDetailScreen(id: 'c1'), b), height: 1500);
    });
    testWidgets('bank sync link sheet ${scale}x', (t) async {
      await _shoot(t, 'bank_sync_sheet$x', (b) => aaApp(FakeAaServer(), const Scaffold(body: LinkBankSheet()), b), height: 800);
    });
  }

  // Ticket 194: Profile (the old Settings tab), Plan and Review as pushed pages, and the welcome tour.
  for (final scale in [1.0, 2.0]) {
    final x = scale == 1 ? '' : '_2x';
    testWidgets('profile$x', (t) async {
      await _shoot(
        t,
        'profile$x',
        (b) => harness(screen: const SettingsScreen(), brightness: b, textScale: scale, native: FakeNative()),
        height: scale == 1 ? 1000 : 1400,
      );
    });
    testWidgets('profile full$x', (t) async {
      await _shoot(
        t,
        'profile_full$x',
        (b) => harness(screen: const SettingsScreen(), brightness: b, textScale: scale, native: FakeNative()),
        height: scale == 1 ? 2900 : 6400,
      );
    });
    testWidgets('plan pushed$x', (t) async {
      await _shoot(
        t,
        'plan_pushed$x',
        (b) => harness(screen: const PlanScreen(), brightness: b, textScale: scale, native: FakeNative()),
        height: scale == 1 ? 1400 : 2800,
      );
    });
    testWidgets('review pushed$x', (t) async {
      await _shoot(
        t,
        'review_pushed$x',
        (b) => harness(screen: const ReviewScreen(), brightness: b, textScale: scale, native: FakeNative()),
        height: scale == 1 ? 900 : 1600,
      );
    });
    for (final page in [0, 1, 2]) {
      testWidgets('onboarding $page$x', (t) async {
        await _shootFlow(
          t,
          'onboarding_$page$x',
          (b) => harness(screen: const OnboardingScreen(), brightness: b, textScale: scale, native: FakeNative()),
          () async {
            for (var i = 0; i < page; i++) {
              await t.drag(find.byType(PageView), const Offset(-400, 0));
              await t.pump(const Duration(milliseconds: 800));
            }
          },
        );
      });
    }
  }
  testWidgets('onboarding no capture', (t) async {
    await _shoot(
      t,
      'onboarding_basic',
      (b) => harness(
        screen: const OnboardingScreen(),
        brightness: b,
        native: FakeNative(),
        extra: [platformCapabilitiesProvider.overrideWithValue(const PlatformCapabilities.basic())],
      ),
    );
  });
  testWidgets('profile wide', (t) async {
    for (final b in [Brightness.light, Brightness.dark]) {
      usePhone(t, logical: const Size(1000, 1100));
      await t.pumpWidget(harness(screen: const SettingsScreen(), brightness: b, native: FakeNative()));
      await t.pump(const Duration(seconds: 2));
      await t.pump(const Duration(seconds: 2));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../build/shots/profile_wide_${b.name}.png'));
    }
  });

  // Accounts as the third tab (ticket 194): 200% text, a wide window, and an older server with no net worth.
  testWidgets('accounts tab 2x', (t) async {
    await _shoot(
      t,
      'accounts_2x',
      (b) => harness(
        screen: const AccountsScreen(asTab: true),
        brightness: b,
        textScale: 2,
        native: FakeNative(),
        extra: [accountsApiProvider.overrideWithValue(_accountsShotFake()), _accountsWorth],
      ),
      height: 3600,
    );
  });
  testWidgets('accounts tab old server', (t) async {
    await _shoot(
      t,
      'accounts_old_server',
      (b) => harness(
        screen: const AccountsScreen(asTab: true),
        brightness: b,
        native: FakeNative(),
        extra: [
          accountsApiProvider.overrideWithValue(_accountsShotFake()),
          netWorthApiProvider.overrideWithValue(
            NetWorthApi((m, p, {body, idempotencyKey}) async => throw const ApiException(code: 'HTTP_404', message: '', status: 404)),
          ),
        ],
      ),
      height: 900,
    );
  });
  testWidgets('accounts tab wide', (t) async {
    for (final b in [Brightness.light, Brightness.dark]) {
      t.view.devicePixelRatio = 2;
      t.view.physicalSize = const Size(1100, 1300) * 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        harness(
          screen: const AccountsScreen(asTab: true),
          brightness: b,
          native: FakeNative(),
          extra: [accountsApiProvider.overrideWithValue(_accountsShotFake()), _accountsWorth],
        ),
      );
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(seconds: 2));
      await t.pump(const Duration(seconds: 2));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('../../build/shots/accounts_wide_${b.name}.png'));
    }
  });
  // Ticket 194: the Transactions tab and the New entry sheet.
  for (final scale in [1.0, 2.0]) {
    final x = scale == 1 ? '' : '_2x';
    testWidgets('transactions$x', (t) async {
      await _shoot(
        t,
        'transactions$x',
        (b) => harness(screen: const ActivityScreen(), brightness: b, textScale: scale, native: FakeNative()),
        height: scale == 1 ? 800 : 1400,
      );
    });
  }
  testWidgets('transactions empty', (t) async {
    await _shoot(
      t,
      'transactions_empty',
      (b) => harness(
        screen: const ActivityScreen(),
        brightness: b,
        native: FakeNative(),
        fetcher: ({required skip, required limit, type, accountId, search, category, dateFrom, dateTo}) async =>
            const TransactionPage(),
      ),
    );
  });
  Future<void> entryFlow(WidgetTester t, String name, {double scale = 1, String? kind, bool typed = true}) =>
      _shootFlow(
        t,
        name,
        (b) => harness(screen: const ActivityScreen(), brightness: b, textScale: scale, native: FakeNative()),
        () async {
          addTransactionFlow(t.element(find.byType(ActivityScreen)));
          await t.pumpAndSettle();
          if (typed) {
            for (final k in '1250'.split('')) {
              await t.tap(find.descendant(of: find.byType(AmountKeypad), matching: find.text(k)));
              await t.pump();
            }
            await t.enterText(find.byKey(const Key('entryNote')), 'Dinner at Toit');
            FocusManager.instance.primaryFocus?.unfocus();
            await t.pumpAndSettle();
          }
          if (kind != null) {
            await t.tap(find.descendant(of: find.byType(KindSwitch), matching: find.text(kind)));
            await t.pumpAndSettle();
          } else if (typed) {
            await t.tap(find.descendant(of: find.byType(CategoryGrid), matching: find.text('Food')));
            await t.pumpAndSettle();
          }
        },
        height: scale == 1 ? 800 : 1400,
      );
  testWidgets('new entry', (t) => entryFlow(t, 'new_entry'));
  testWidgets('new entry blank', (t) => entryFlow(t, 'new_entry_blank', typed: false));
  testWidgets('new entry received', (t) => entryFlow(t, 'new_entry_received', kind: 'Received'));
  testWidgets('new entry moved', (t) => entryFlow(t, 'new_entry_moved', kind: 'Moved'));
  testWidgets('new entry lent', (t) => entryFlow(t, 'new_entry_lent', kind: 'Lent'));
  testWidgets('new entry 2x', (t) => entryFlow(t, 'new_entry_2x', scale: 2));
}

class _TagsShot extends StatelessWidget {
  @override
  Widget build(BuildContext context) =>
      const Padding(padding: EdgeInsets.all(16), child: TagEditorShot());
}

class TagEditorShot extends StatefulWidget {
  const TagEditorShot({super.key});
  @override
  State<TagEditorShot> createState() => _TagEditorShotState();
}

class _TagEditorShotState extends State<TagEditorShot> {
  List<String> tags = ['trip', 'work lunch'];
  @override
  Widget build(BuildContext context) =>
      TagEditor(tags: tags, onChanged: (v) => setState(() => tags = v));
}

class _ShotExtras extends TxnExtrasApi {
  _ShotExtras(this.png) : super(ReviewApi(auth: _Auth()));
  final Uint8List png;
  @override
  Future<List<({String tag, int count})>> tags() async => [
    (tag: 'family', count: 4),
    (tag: 'office', count: 2),
    (tag: 'trip', count: 3),
  ];
  @override
  Future<List<ReceiptMeta>> receipts(String id) async => [
    const ReceiptMeta(id: 'a', contentType: 'image/png', size: 1000),
    const ReceiptMeta(id: 'b', contentType: 'image/png', size: 1000),
  ];
  @override
  Future<Uint8List> receiptBytes(String receiptId) async => png;
  @override
  Future<SplitInfo> splits(String id) async => const SplitInfo(
    splitGroupId: 'g1',
    total: 245000,
    lines: [
      SplitLine(category: 'groceries', amount: 150000, id: 'a'),
      SplitLine(category: 'entertainment', amount: 60000, id: 'b'),
      SplitLine(category: 'bills', amount: 35000, id: 'c'),
    ],
  );
}

const sharedAccountsShot = {
  'owner': {'id': 'o1', 'name': 'Asha Rao'},
  'role': 'editor',
  'includeBudgets': false,
  'currency': 'INR',
  'accounts': [
    {
      'id': 'acc1',
      'name': 'Joint account',
      'type': 'bank',
      'balance': 12345600,
    },
    {'id': 'acc2', 'name': 'Household cash', 'type': 'cash', 'balance': 250000},
  ],
};

class _HeldCode extends ShareCodeHolder {
  _HeldCode(this.shareId);
  final String shareId;
  @override
  ShareCode? build() =>
      ShareCode(shareId: shareId, email: 'ravi@example.com', code: 'K7M2-9QXB');
}

_Accounts _accountsShotFake() => _Accounts([
  ManagedAccount.fromJson(_account('a1', 'HDFC Bank', 'bank', 12450000, sms: ['1234'])),
  ManagedAccount.fromJson(_account('s1', 'SBI Savings', 'savings', 38500000)),
  ManagedAccount.fromJson(
    _account(
      'c1',
      'Axis Magnus',
      'credit_card',
      -420000,
      meta: {'network': 'visa', 'lastFourDigits': '4242', 'creditLimit': 15000000, 'billingCycleDay': 5, 'paymentDueDay': 25},
      sms: <String>[],
    ),
  ),
  ManagedAccount.fromJson(_account('w1', 'Wallet', 'cash', 320000)),
  ManagedAccount.fromJson(_account('o1', 'Old wallet', 'wallet', 0, archived: true)),
]);

/// Net worth for the Accounts hero: 90 days of a gentle climb with a dip, and a breakdown.
final _accountsWorth = netWorthApiProvider.overrideWithValue(
  NetWorthApi((m, p, {body, idempotencyKey}) async {
    String day(int ago) {
      final d = DateTime.now().subtract(Duration(days: ago));
      return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    }

    final history = [
      for (var i = 0; i < 90; i++)
        {
          'date': day(89 - i),
          'assets': 0,
          'liabilities': 420000,
          'netWorth': 62000000 + i * 90000 + (i > 40 && i < 55 ? -2200000 : 0) + (i % 7) * 60000,
        },
    ];
    final first = history.first['netWorth']! as int;
    const now = 70310000;
    return {
      'assets': now + 420000,
      'liabilities': 420000,
      'netWorth': now,
      'breakdown': {
        'assets': [
          {'key': 'savings', 'label': 'Savings', 'amount': 38500000, 'count': 1},
          {'key': 'holdings', 'label': 'Investments', 'amount': 19000000, 'count': 3},
          {'key': 'bank', 'label': 'Bank accounts', 'amount': 12450000, 'count': 1},
          {'key': 'cash', 'label': 'Cash', 'amount': 320000, 'count': 1},
          {'key': 'manual', 'label': 'Things you own', 'amount': 760000, 'count': 1},
        ],
        'liabilities': [
          {'key': 'cards', 'label': 'Credit cards', 'amount': 420000, 'count': 1},
        ],
      },
      'history': history,
      'change': {'amount': now - first, 'percent': (now - first) * 100 / first, 'since': history.first['date']},
    };
  }),
);
