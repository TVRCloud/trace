import 'dart:async';

import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/cash_api.dart';
import 'package:trace_money/core/cash.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/realtime/realtime_dispatcher.dart';
import 'package:trace_money/features/cash/cash_screen.dart';
import 'package:trace_money/features/cash/cash_sheets.dart';
import 'package:trace_money/features/plan/plan_screen.dart';
import 'package:trace_money/shared/haptics.dart';
import 'package:trace_money/shared/widgets.dart' show Skeleton;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

String iso(int daysAgo) =>
    DateTime.now().subtract(Duration(days: daysAgo)).toUtc().toIso8601String();

Map<String, Object?> cashDoc({
  int balance = 320000,
  int low = 50000,
  bool isDefault = true,
  bool account = true,
  bool withdrawals = true,
  bool? isLow,
}) => {
  'account': account
      ? {
          'id': 'c1',
          'name': 'Cash',
          'balance': balance,
          'currency': 'INR',
          'lowBalanceAt': isDefault ? null : low,
        }
      : null,
  'lowBalanceAt': low,
  'lowBalanceIsDefault': isDefault,
  'isLow': isLow ?? (account && balance <= low),
  'last30Days': {
    'withdrawn': withdrawals ? 800000 : 0,
    'withdrawals': withdrawals ? 3 : 0,
    'spent': withdrawals ? 560000 : 0,
  },
  'recentWithdrawals': withdrawals
      ? [
          {
            'id': 'w1',
            'amount': 300000,
            'date': iso(2),
            'fromAccountId': 'a1',
            'description': 'ATM withdrawal',
          },
          {
            'id': 'w2',
            'amount': 200000,
            'date': iso(9),
            'fromAccountId': 'a1',
            'description': 'ATM withdrawal',
          },
        ]
      : <Object>[],
};

/// A small in-memory server for `/api/integrations/cash`, shaped like the real
/// one: GET reads, POST creates once and updates after.
class FakeCashServer {
  FakeCashServer([Map<String, Object?>? doc]) : doc = doc ?? cashDoc();
  Map<String, Object?> doc;
  final calls = <({String method, String path, Object? body, String? key})>[];
  Object? failWith;

  Future<Object?> call(
    String method,
    String path, {
    Object? body,
    String? idempotencyKey,
  }) async {
    calls.add((method: method, path: path, body: body, key: idempotencyKey));
    if (method != 'GET') {
      expect(
        idempotencyKey,
        isNotNull,
        reason: 'every write carries an idempotency key',
      );
    }
    final f = failWith;
    if (f != null) throw f;
    if (method == 'GET') return {...doc};
    final b = (body! as Map).cast<String, Object?>();
    final account = doc['account'] as Map<String, Object?>?;
    if (account == null) {
      doc = cashDoc(
        balance: (b['openingBalance'] as int?) ?? 0,
        withdrawals: false,
      );
      (doc['account']! as Map<String, Object?>)['name'] = b['name'] ?? 'Cash';
    } else {
      if (b['name'] != null) account['name'] = b['name'];
      if (b.containsKey('lowBalanceAt')) {
        final v = b['lowBalanceAt'] as int?;
        account['lowBalanceAt'] = v;
        doc['lowBalanceAt'] = v ?? 50000;
        doc['lowBalanceIsDefault'] = v == null;
      }
    }
    return {...doc};
  }
}

/// The sheet shows its check for a beat before it closes.
Future<void> afterSheetCloses(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

Widget app(
  FakeCashServer server, {
  Widget screen = const CashScreen(),
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool noAnimations = false,
  List<dynamic> extra = const [],
}) => harness(
  screen: screen,
  brightness: brightness,
  textScale: scale,
  disableAnimations: noAnimations,
  native: FakeNative(),
  extra: [
    cashApiProvider.overrideWithValue(CashApi(server.call)),
    ...extra.cast(),
  ],
);

void main() {
  group('CashSummary', () {
    test('parses the server answer', () {
      final s = CashSummary.fromJson(cashDoc());
      expect(s.hasAccount, isTrue);
      expect(s.account!.name, 'Cash');
      expect(s.account!.balance, 320000);
      expect(
        s.account!.lowBalanceAt,
        isNull,
        reason: 'null means the default line',
      );
      expect(s.lowBalanceAt, 50000);
      expect(s.lowBalanceIsDefault, isTrue);
      expect(s.isLow, isFalse);
      expect((s.withdrawn, s.withdrawals, s.spent), (800000, 3, 560000));
      expect(s.recent.map((w) => w.amount), [300000, 200000]);
      expect(s.recent.first.fromAccountId, 'a1');
    });

    test('no cash account yet: account is null and the figures are zero', () {
      final s = CashSummary.fromJson(
        cashDoc(account: false, withdrawals: false),
      );
      expect(s.hasAccount, isFalse);
      expect(s.withdrawn, 0);
      expect(s.recent, isEmpty);
      expect(s.level, 0);
    });

    test('the level puts the low line at half way and stays inside 0 to 1', () {
      CashSummary at(int balance, {int low = 50000}) =>
          CashSummary.fromJson(cashDoc(balance: balance, low: low));
      expect(at(50000).level, 0.5);
      expect(at(25000).level, 0.25);
      expect(at(100000).level, 1);
      expect(at(900000).level, 1, reason: 'never past full');
      expect(at(-1000).level, 0, reason: 'overdrawn clamps to empty');
      expect(
        at(100, low: 0).level,
        1,
        reason: 'a line of nothing: any cash is plenty',
      );
    });

    test('junk is rejected', () {
      expect(
        () => CashSummary.fromJson({'x': 1}),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => CashSummary.fromJson({...cashDoc(), 'account': 'nope'}),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => CashAccount.fromJson({'id': 'c'}),
        throwsA(isA<ApiException>()),
      );
      expect(
        () => CashWithdrawal.fromJson({
          'id': 'w',
          'amount': 1,
          'date': 'not a date',
        }),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('CashApi', () {
    test('reads with GET and sends nothing else', () async {
      final s = FakeCashServer();
      await CashApi(s.call).summary();
      expect(s.calls.single.method, 'GET');
      expect(s.calls.single.path, '/api/integrations/cash');
      expect(s.calls.single.body, isNull);
    });

    test('POST carries only what was given and the idempotency key', () async {
      final s = FakeCashServer(cashDoc(account: false, withdrawals: false));
      await CashApi(s.call)
          .save(name: 'Wallet', openingBalance: 150000, idempotencyKey: 'k1');
      final c = s.calls.single;
      expect(c.method, 'POST');
      expect(c.key, 'k1');
      expect(c.body, {'name': 'Wallet', 'openingBalance': 150000});
    });

    test('a low line goes as paise, the default goes as an explicit null, and neither is sent when untouched', () async {
      final s = FakeCashServer();
      final api = CashApi(s.call);
      await api.save(lowBalanceAt: 100000, idempotencyKey: 'a');
      expect(s.calls.last.body, {'lowBalanceAt': 100000});
      await api.save(useDefaultLine: true, idempotencyKey: 'b');
      expect(s.calls.last.body, {
        'lowBalanceAt': null,
      }, reason: 'null puts the default back');
      await api.save(name: 'Purse', idempotencyKey: 'c');
      expect(s.calls.last.body, {'name': 'Purse'});
    });

    test('an answer that is not a map is rejected', () {
      expect(
        CashApi((m, p, {body, idempotencyKey}) async => [1]).summary(),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('cashProvider', () {
    test(
      'save replaces the state with the server answer and reuses a given key',
      () async {
        final s = FakeCashServer(cashDoc(account: false, withdrawals: false));
        final c = ProviderContainer(
          overrides: [cashApiProvider.overrideWithValue(CashApi(s.call))],
        );
        addTearDown(c.dispose);
        expect((await c.read(cashProvider.future)).hasAccount, isFalse);
        final saved = await c
            .read(cashProvider.notifier)
            .save(name: 'Cash', openingBalance: 99900, key: 'same');
        expect(saved.account!.balance, 99900);
        expect(c.read(cashProvider).value!.account!.balance, 99900);
        expect(s.calls.last.key, 'same');
      },
    );

    test('a failed refresh keeps what is on screen', () async {
      final s = FakeCashServer();
      final c = ProviderContainer(
        overrides: [cashApiProvider.overrideWithValue(CashApi(s.call))],
      );
      addTearDown(c.dispose);
      await c.read(cashProvider.future);
      s.failWith = const ApiException(code: 'NETWORK', message: 'x');
      await c.read(cashProvider.notifier).refresh();
      expect(c.read(cashProvider).value!.account!.balance, 320000);
    });
  });

  group('Cash screen', () {
    testWidgets('shows the balance, the line, the month and the withdrawals', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1000));
      await tester.pumpWidget(app(FakeCashServer()));
      await tester.pumpAndSettle();
      expect(find.text('In hand'), findsOneWidget);
      expect(find.text('₹3,200.00'), findsOneWidget);
      expect(find.text('₹2,700.00 above the line.'), findsOneWidget);
      expect(
        find.textContaining('Low-cash line ₹500.00 (default)'),
        findsOneWidget,
      );
      expect(find.text('Last 30 days'), findsOneWidget);
      expect(find.text('₹8,000.00'), findsOneWidget);
      expect(find.text('3 trips to the ATM'), findsOneWidget);
      expect(find.text('₹5,600.00'), findsOneWidget);
      expect(find.text('ATM withdrawals'), findsOneWidget);
      expect(find.text('ATM withdrawal'), findsNWidgets(2));
      expect(find.text('₹3,000.00'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('^Cash, .* in hand')),
        findsOneWidget,
      );
    });

    testWidgets(
      'at or under the line it says running low, and the warning is felt only when it drops while open',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1000));
        final played = <String>[];
        Haptics.onPlay = played.add;
        addTearDown(() => Haptics.onPlay = null);
        final s = FakeCashServer(
          cashDoc(balance: 32000, low: 50000, isDefault: false),
        );
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        expect(find.text('Running low'), findsOneWidget);
        expect(
          find.text('₹180.00 under the line. Top up soon.'),
          findsOneWidget,
        );
        expect(
          find.text('Low-cash line ₹500.00'),
          findsOneWidget,
          reason: 'a line the person set has no (default) note',
        );
        expect(
          played,
          isEmpty,
          reason: 'arriving on a low balance is not a surprise',
        );

        // The balance recovers, then drops again while the screen is open.
        s.doc = cashDoc(balance: 900000);
        final c = ProviderScope.containerOf(
          tester.element(find.byType(CashScreen)),
        );
        await c.read(cashProvider.notifier).refresh();
        await tester.pumpAndSettle();
        expect(find.text('In hand'), findsOneWidget);
        s.doc = cashDoc(balance: 1000);
        await c.read(cashProvider.notifier).refresh();
        await tester.pumpAndSettle();
        expect(played, ['heavy']);
      },
    );

    testWidgets(
      'no cash account: one clear action opens the set-up sheet and saves it',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1000));
        final s = FakeCashServer(cashDoc(account: false, withdrawals: false));
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        expect(find.text('No cash account yet'), findsOneWidget);
        expect(find.byTooltip('Cash settings'), findsNothing);
        await tester.tap(find.text('Set up cash'));
        await tester.pumpAndSettle();
        expect(
          find.text('Set up cash'),
          findsNWidgets(3),
          reason: 'the empty state button, the sheet title and the sheet button',
        );
        await tester.enterText(
          find.byKey(const ValueKey('cash-amount')),
          '1500',
        );
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, 'Set up cash').last);
        await tester.pump();
        await afterSheetCloses(tester);
        await tester.pumpAndSettle();
        final post = s.calls.firstWhere((c) => c.method == 'POST');
        expect(post.body, {'name': 'Cash', 'openingBalance': 150000});
        expect(find.text('₹1,500.00'), findsOneWidget);
        expect(
          find.text('Cash set up'),
          findsOneWidget,
          reason: 'the confirmation',
        );
      },
    );

    testWidgets('a quiet month says how withdrawals appear', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      await tester.pumpWidget(app(FakeCashServer(cashDoc(withdrawals: false))));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No ATM withdrawals in the last 30 days'),
        findsOneWidget,
      );
      expect(find.text('No ATM trips'), findsOneWidget);
    });

    testWidgets(
      'hidden balances show dots everywhere and the spoken label hides the amount',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1000));
        await tester.pumpWidget(
          app(
            FakeCashServer(),
            extra: [balanceHiddenProvider.overrideWith(() => _Hidden())],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('₹3,200.00'), findsNothing);
        expect(find.text('₹8,000.00'), findsNothing);
        expect(find.text('••••'), findsWidgets);
        expect(find.bySemanticsLabel(RegExp('amount hidden')), findsWidgets);
      },
    );

    testWidgets('loading shows skeletons shaped like the screen', (
      tester,
    ) async {
      usePhone(tester);
      final never = Completer<Object?>();
      await tester.pumpWidget(
        harness(
          screen: const CashScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            cashApiProvider.overrideWithValue(
              CashApi((m, p, {body, idempotencyKey}) => never.future),
            ),
          ],
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(Skeleton), findsNWidgets(3));
    });

    testWidgets(
      'an old server says to update it; a network error offers a retry',
      (tester) async {
        usePhone(tester);
        final old = FakeCashServer()
          ..failWith = const ApiException(
            code: 'INTERNAL_ERROR',
            message: '',
            status: 404,
          );
        await tester.pumpWidget(app(old));
        await tester.pumpAndSettle();
        expect(find.textContaining('Update the server'), findsOneWidget);

        final down = FakeCashServer()
          ..failWith = const ApiException(code: 'NETWORK', message: 'x');
        await tester.pumpWidget(app(down));
        await tester.pumpAndSettle();
        expect(find.text('Try again'), findsOneWidget);
        down.failWith = null;
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        expect(find.text('In hand'), findsOneWidget);
      },
    );

    testWidgets(
      'a realtime transactions event refreshes the balance once the screen was opened',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1000));
        final s = FakeCashServer();
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        expect(find.text('₹3,200.00'), findsOneWidget);
        s.doc = cashDoc(balance: 270000);
        final c = ProviderScope.containerOf(
          tester.element(find.byType(CashScreen)),
        );
        c.read(realtimeDispatcherProvider).request([
          Resource.transactions,
        ], delay: Duration.zero);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();
        expect(find.text('₹2,700.00'), findsOneWidget);
      },
    );

    for (final b in Brightness.values) {
      testWidgets(
        'survives 200% text in ${b.name}, healthy and low, with and without a cash account',
        (tester) async {
          usePhone(tester, logical: const Size(360, 1000));
          for (final doc in [
            cashDoc(),
            cashDoc(balance: 100, isDefault: false),
            cashDoc(account: false, withdrawals: false),
          ]) {
            await tester.pumpWidget(
              app(FakeCashServer(doc), brightness: b, scale: 2),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
        },
      );
    }

    testWidgets('removed animations: no motion, same content', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      await tester.pumpWidget(app(FakeCashServer(), noAnimations: true));
      await tester.pump();
      expect(
        find.text('₹3,200.00'),
        findsOneWidget,
        reason: 'the figure is there at once, not counting up',
      );
    });
  });

  group('Cash settings sheet', () {
    testWidgets('changing the line sends paise and says it saved', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1000));
      final s = FakeCashServer();
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Cash settings'));
      await tester.pumpAndSettle();
      expect(find.text('Cash settings'), findsOneWidget);
      expect(find.textContaining('Using the default line'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('cash-amount')), '1000');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      await afterSheetCloses(tester);
      await tester.pumpAndSettle();
      final post = s.calls.firstWhere((c) => c.method == 'POST');
      expect(post.body, {
        'lowBalanceAt': 100000,
      }, reason: 'the name did not change, so it is not sent');
      expect(find.textContaining('Low-cash line ₹1,000.00'), findsOneWidget);
      expect(find.text('Cash updated'), findsOneWidget);
    });

    testWidgets('use the default line sends an explicit null', (tester) async {
      usePhone(tester, logical: const Size(360, 1000));
      final s = FakeCashServer(
        cashDoc(balance: 320000, low: 100000, isDefault: false),
      );
      await tester.pumpWidget(app(s));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Cash settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use the default line'));
      await tester.pump();
      expect(find.text('Using the default line'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pump();
      await afterSheetCloses(tester);
      await tester.pumpAndSettle();
      expect(s.calls.firstWhere((c) => c.method == 'POST').body, {
        'lowBalanceAt': null,
      });
      expect(find.textContaining('(default)'), findsOneWidget);
    });

    testWidgets(
      'a name that is empty or an amount that is not a number keeps Save off',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1000));
        await tester.pumpWidget(
          app(
            FakeCashServer(),
            screen: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: Material(
                  child: CashFormSheet(
                    current: CashSummary.fromJson(cashDoc()),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        bool enabled() =>
            tester
                .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
                .onPressed !=
            null;
        expect(enabled(), isTrue);
        await tester.enterText(find.byKey(const ValueKey('cash-name')), '  ');
        await tester.pump();
        expect(enabled(), isFalse);
        await tester.enterText(
          find.byKey(const ValueKey('cash-name')),
          'Wallet',
        );
        await tester.enterText(find.byKey(const ValueKey('cash-amount')), '0');
        await tester.pump();
        expect(enabled(), isTrue, reason: 'a low line of zero is allowed');
      },
    );

    testWidgets(
      'a server error shows in the sheet, keeps it open, and a retry reuses the same key',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1000));
        final s = FakeCashServer();
        await tester.pumpWidget(app(s));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Cash settings'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('cash-amount')),
          '700',
        );
        await tester.pump();
        s.failWith = const ApiException(code: 'NETWORK', message: 'x');
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();
        expect(
          find.text('Cash settings'),
          findsOneWidget,
          reason: 'still open',
        );
        s.failWith = null;
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pump();
        await afterSheetCloses(tester);
        final posts = s.calls.where((c) => c.method == 'POST').toList();
        expect(posts.length, 2);
        expect(posts[0].key, posts[1].key, reason: 'one action, one key');
      },
    );

    for (final b in Brightness.values) {
      testWidgets('both sheets survive 200% text in ${b.name}', (tester) async {
        usePhone(tester, logical: const Size(360, 800));
        for (final sheet in [
          const CashFormSheet(),
          CashFormSheet(
            current: CashSummary.fromJson(cashDoc(isDefault: false)),
          ),
        ]) {
          await tester.pumpWidget(
            app(
              FakeCashServer(),
              brightness: b,
              scale: 2,
              screen: Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: Material(child: sheet),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      });
    }
  });

  group('Plan tile', () {
    testWidgets(
      'Cash is a ready tool and its tile shows what is in hand, or running low',
      (tester) async {
        usePhone(tester, logical: const Size(360, 1400));
        final entry = planGroups
            .expand((g) => g.entries)
            .firstWhere((e) => e.title == 'Cash');
        expect(entry.route, '/plan/cash');
        await tester.pumpWidget(
          app(FakeCashServer(), screen: const PlanScreen()),
        );
        await tester.pumpAndSettle();
        expect(find.text('Cash'), findsOneWidget);
        expect(find.text('in hand'), findsOneWidget);
        await tester.pumpWidget(
          app(
            FakeCashServer(cashDoc(balance: 100)),
            screen: const PlanScreen(),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('running low'), findsOneWidget);
      },
    );

    testWidgets('with no cash account the tile keeps its plain subtitle', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(
        app(
          FakeCashServer(cashDoc(account: false, withdrawals: false)),
          screen: const PlanScreen(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('In hand and ATM withdrawals'), findsOneWidget);
    });
  });
}
