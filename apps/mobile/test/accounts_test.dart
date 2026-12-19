import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/account_identity.dart';
import 'package:trace_money/core/accounts.dart';
import 'package:trace_money/core/institutions.dart';
import 'package:trace_money/core/accounts_trend.dart';
import 'package:trace_money/core/api/accounts_api.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/uuid.dart';
import 'package:trace_money/core/money.dart';
import 'package:trace_money/core/money_display.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/accounts/account_style.dart';
import 'package:trace_money/features/accounts/accounts_hero.dart';
import 'package:trace_money/features/accounts/account_sheet.dart'
    show AccountForm;
import 'package:trace_money/features/accounts/accounts_screen.dart';
import 'package:trace_money/features/home/account_card.dart';
import 'package:trace_money/shared/account_picker.dart';
import 'package:trace_money/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

/// An account as GET /api/accounts returns it.
Map<String, Object?> json({
  String id = 'a1',
  String name = 'HDFC Bank',
  String type = 'bank',
  int balance = 1250000,
  int openingBalance = 0,
  bool archived = false,
  bool hasTransactions = true,
  Map<String, Object?>? card,
  List<String> digits = const [],
  String? color,
  String? institution,
}) => {
  'id': id,
  'name': name,
  'type': type,
  'openingBalance': openingBalance,
  'balance': balance,
  'color': color,
  'sortOrder': 0,
  'archivedAt': archived ? 1700000000000 : null,
  'createdAt': 1700000000000,
  'updatedAt': 1700000000000,
  'hasTransactions': hasTransactions,
  'card': card,
  'matchDigits': digits,
  'institution': institution,
};

class _Recorded {
  _Recorded(this.options, this.body);
  final RequestOptions options;
  final Object? body;
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.handler);
  final ({int status, Object? body}) Function(RequestOptions) handler;
  final requests = <_Recorded>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    Object? body;
    if (requestStream != null) {
      final bytes = await requestStream.expand((b) => b).toList();
      body = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
    }
    requests.add(_Recorded(options, body));
    final r = handler(options);
    return ResponseBody.fromString(
      jsonEncode(r.body),
      r.status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _NoAuth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => null;
}

/// Serves and records what the screens ask for, without a network.
class FakeAccounts extends AccountsApi {
  FakeAccounts(this.accounts) : super(ReviewApi(auth: _NoAuth()));
  List<Account> accounts;
  Object? listError;

  /// Thrown by [create] and [update] when set (a server refusal).
  Object? saveError;
  final calls = <String>[];
  Map<String, Object?>? lastChanges;
  Map<String, Object?>? lastCreate;
  List<({String date, int delta})> deltas = const [];
  String? firstDate;
  final trendFroms = <String?>[];

  @override
  Future<List<Account>> list() async {
    if (listError != null) throw listError!;
    return accounts;
  }

  @override
  Future<Account> create({
    required String name,
    required String type,
    int openingBalance = 0,
    String? color,
    CardDetails? card,
    List<String> matchDigits = const [],
    String? institution,
    bool? countsAsSavings,
    String? id,
  }) async {
    calls.add('create:$name:$type');
    if (saveError != null) throw saveError!;
    lastCreate = {
      'id': id,
      'color': color,
      'countsAsSavings': countsAsSavings,
      'institution': institution,
      'openingBalance': openingBalance,
      'card': card == null ? null : cardToJson(card),
      'matchDigits': matchDigits,
    };
    final made = Account(id: 'new', name: name, type: type, color: color, institution: institution);
    accounts = [...accounts, made];
    return made;
  }

  @override
  Future<Account> update(String id, Map<String, Object?> changes, {int? baseUpdatedAt}) async {
    calls.add('update:$id');
    if (saveError != null) throw saveError!;
    lastChanges = changes;
    return accounts.firstWhere((a) => a.id == id);
  }

  @override
  Future<Account> archive(String id) async {
    calls.add('archive:$id');
    return accounts.firstWhere((a) => a.id == id);
  }

  @override
  Future<Account> restore(String id) async {
    calls.add('restore:$id');
    return accounts.firstWhere((a) => a.id == id);
  }

  @override
  Future<void> delete(String id) async => calls.add('delete:$id');

  @override
  Future<void> reorder(List<String> ids) async =>
      calls.add('reorder:${ids.join(',')}');

  @override
  Future<NetWorthDeltas> netWorth({String? from}) async {
    trendFroms.add(from);
    return NetWorthDeltas(deltas: deltas, firstDate: firstDate);
  }
}

/// A save shows a check for half a second before the sheet closes.
Future<void> closeSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

Widget screen(
  FakeAccounts fake, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool asTab = false,
}) => harness(
  screen: AccountsScreen(asTab: asTab),
  brightness: brightness,
  textScale: scale,
  native: FakeNative(),
  extra: [accountsApiProvider.overrideWithValue(fake)],
);

String _day(int daysAgo) {
  final d = DateTime.now().subtract(Duration(days: daysAgo));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

void main() {
  final bank = Account.fromJson(json(digits: ['1234'], hasTransactions: false));
  final card = Account.fromJson(
    json(
      id: 'c1',
      name: 'Axis Magnus',
      type: 'credit_card',
      balance: -420000,
      card: {
        'network': 'visa',
        'nameOnCard': 'A Person',
        'lastFour': '4242',
        'creditLimit': 15000000,
        'billDay': 5,
        'dueDay': 25,
      },
    ),
  );
  final old = Account.fromJson(
    json(id: 'o1', name: 'Old wallet', type: 'wallet', archived: true),
  );

  group('negative net worth', () {
    // Owing more than you own (#196): the hero once printed "-₹4,000" whose hyphen ran into the ₹ at hero tracking.
    test('a negative whole figure has a true minus, the same string as the web, never a bare hyphen', () {
      expect(formatRupees(-400000), '\u2212₹4,000');
      expect(formatRupees(400000), '₹4,000');
    });

    for (final (b, scale) in variants) {
      testWidgets(
        'the hero reads and fits when you owe more than you own (${b.name}, ${scale}x)',
        (tester) async {
          usePhone(tester);
          final trend = NetWorthTrend(
            dates: [
              for (var i = 29; i >= 0; i--)
                DateTime.now().subtract(Duration(days: i)),
            ],
            values: [for (var i = 0; i < 30; i++) 200000 - 20000 * i],
          );
          await tester.pumpWidget(
            harness(
              brightness: b,
              textScale: scale,
              screen: Scaffold(
                body: SingleChildScrollView(
                  child: AccountsHero(
                    net: -400000,
                    parts: splitFromAccounts([bank, card]),
                    hidden: false,
                    trend: trend,
                    range: TrendRange.m3,
                    onRange: (_) {},
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('\u2212₹4,000'), findsOneWidget);
          expect(find.textContaining('-₹'), findsNothing);
        },
      );
    }
  });

  group('accounts API', () {
    late _Adapter adapter;
    late AccountsApi api;
    AccountsApi make(({int status, Object? body}) Function(RequestOptions) h) {
      adapter = _Adapter(h);
      return AccountsApi(
        ReviewApi(
          auth: FixedAuth('https://trace.example.com', 'session=abc'),
          dio: Dio()..httpClientAdapter = adapter,
        ),
      );
    }

    ({int status, Object? body}) ok(Object body, {int status = 200}) =>
        (status: status, body: body);

    test(
      'list reads {accounts} and parses card, digits and archive state',
      () async {
        api = make(
          (o) => ok({
            'accounts': [
              json(card: {'network': 'visa', 'lastFour': '4242'}),
              json(id: 'o1', archived: true, color: 'green'),
            ],
          }),
        );
        final all = await api.list();
        expect(
          adapter.requests.single.options.uri.toString(),
          'https://trace.example.com/api/accounts',
        );
        expect(
          adapter.requests.single.options.headers['Cookie'],
          'session=abc',
        );
        expect(
          adapter.requests.single.options.headers.containsKey(
            'Idempotency-Key',
          ),
          isFalse,
        );
        expect(all.map((a) => (a.id, a.isArchived)), [
          ('a1', false),
          ('o1', true),
        ]);
        expect(all.first.card!.network, 'visa');
        expect(all.first.lastFour, '4242');
        expect(all.last.color, 'green');
      },
    );

    test('create sends the app-made UUIDv7 id, the opening balance, card and digits', () async {
      api = make((o) => ok(json(id: 'n1'), status: 201));
      await api.create(
        name: 'Axis',
        type: 'credit_card',
        openingBalance: -5000,
        color: 'blue',
        card: const CardDetails(
          network: 'visa',
          lastFour: '4242',
          creditLimit: 5000000,
          billDay: 5,
          dueDay: 25,
        ),
        matchDigits: ['1234'],
        id: '0195f3a0-0000-7000-8000-000000000000',
      );
      final r = adapter.requests.single;
      expect(r.options.method, 'POST');
      expect(r.options.uri.path, '/api/accounts');
      expect(r.body, {
        'id': '0195f3a0-0000-7000-8000-000000000000',
        'name': 'Axis',
        'type': 'credit_card',
        'openingBalance': -5000,
        'color': 'blue',
        'card': {
          'network': 'visa',
          'nameOnCard': null,
          'lastFour': '4242',
          'creditLimit': 5000000,
          'billDay': 5,
          'dueDay': 25,
          'shareLimitWith': null,
          'billTogether': false,
        },
        'matchDigits': ['1234'],
        'institution': null,
      });
    });

    test('a made id is a UUIDv7', () {
      final id = newUuidV7(
        now: DateTime.fromMillisecondsSinceEpoch(0x0195f3a00000),
      );
      expect(uuidPattern.hasMatch(id), isTrue);
      expect(id[14], '7');
      expect(id, startsWith('0195f3a0-0000-'));
      expect(newUuidV7(), isNot(newUuidV7()));
    });

    test('update sends only what changed', () async {
      api = make((o) => ok(json()));
      await api.update('a1', {'name': 'Renamed'});
      final r = adapter.requests.single;
      expect(r.options.method, 'PATCH');
      expect(r.options.uri.path, '/api/accounts/a1');
      expect(r.body, {'name': 'Renamed'});
    });

    test(
      'archive and restore patch archived; delete and reorder use their routes',
      () async {
        api = make((o) => ok(json()));
        await api.archive('a1');
        expect(adapter.requests.last.body, {'archived': true});
        await api.restore('a1');
        expect(adapter.requests.last.body, {'archived': false});
        api = make((o) => ok({'id': 'a1'}));
        await api.delete('a1');
        expect(adapter.requests.single.options.method, 'DELETE');
        api = make(
          (o) => ok({
            'ids': ['a', 'b'],
          }),
        );
        await api.reorder(['a', 'b']);
        expect(adapter.requests.single.options.method, 'PUT');
        expect(adapter.requests.single.options.uri.path, '/api/accounts/order');
        expect(adapter.requests.single.body, {
          'ids': ['a', 'b'],
        });
      },
    );

    test('net worth deltas are read with the from date', () async {
      api = make(
        (o) => ok({
          'deltas': [
            {'date': '2026-11-01', 'delta': 500},
          ],
          'firstDate': '2026-10-01',
        }),
      );
      final r = await api.netWorth(from: '2026-10-01');
      expect(
        adapter.requests.single.options.uri.toString(),
        'https://trace.example.com/api/accounts/net-worth?from=2026-10-01',
      );
      expect(r.deltas.single, (date: '2026-11-01', delta: 500));
      expect(r.firstDate, '2026-10-01');
    });

    test('an error body {code, message} maps to ApiException', () async {
      api = make(
        (o) => (
          status: 409,
          body: {'code': 'IN_USE', 'message': 'It has transactions.'},
        ),
      );
      expect(
        api.delete('a1'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'IN_USE')
              .having((e) => e.message, 'message', 'It has transactions.'),
        ),
      );
    });
  });

  group('trend', () {
    test(
      'builds net worth per day backwards from today using each day\'s change',
      () {
        final t = buildTrend(
          1000,
          [(date: '2026-11-03', delta: 100), (date: '2026-11-02', delta: -50)],
          '2026-11-01',
          '2026-11-03',
        );
        expect(t.values, [950, 900, 1000]);
        expect(t.change, 50);
        expect(t.hasLine, isTrue);
        expect(t.percent, closeTo(5.26, 0.01));
      },
    );

    test('no sensible percent from a start at or below zero', () {
      final t = buildTrend(
        100,
        [(date: '2026-11-02', delta: 200)],
        '2026-11-01',
        '2026-11-02',
      );
      expect(t.values.first, -100);
      expect(t.percent, isNull);
    });
  });

  group('colours', () {
    test('keys resolve to colours, an unset one is null', () {
      expect(accountColorOf('green'), RowColors.green);
      expect(accountColorOf(null), isNull);
      expect(accountColorName('blue'), 'Blue');
      expect(accountColorName('graphite'), 'Graphite');
    });
  });

  group('Accounts screen', () {
    testWidgets('lists active accounts with balances and archived ones apart', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 2200));
      await tester.pumpWidget(screen(FakeAccounts([bank, card, old])));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AccountCard),
          matching: find.text('HDFC Bank'),
        ),
        findsOneWidget,
      );
      expect(find.text('Money you have'), findsOneWidget);
      expect(find.text('Cards'), findsOneWidget);
      expect(find.text('What you own'), findsNothing);
      expect(find.text('What you owe'), findsNothing);
      expect(
        find.text('₹12,500'),
        findsNWidgets(3),
        reason: 'the row, the card in front (the same string as Home) and the hero legend',
      );
      expect(find.text('₹4,200'), findsNWidgets(2), reason: 'the card row reads a whole-rupee amount (and the hero legend)');
      expect(find.text('owed'), findsOneWidget, reason: 'and says what it is');
      expect(find.text('Credit card · 4242'), findsOneWidget);
      expect(find.text('Net worth'), findsOneWidget);
      expect(
        find.text('₹8,300'),
        findsOneWidget,
        reason: 'the figure is the live accounts, the card counted as owed',
      );
      expect(find.text('Cash and bank'), findsOneWidget);
      expect(find.text('Owed'), findsOneWidget);
      expect(find.text('Archived accounts'), findsOneWidget);
      expect(
        find.text('Old wallet'),
        findsNothing,
        reason: 'archived accounts are folded away',
      );
      await tester.tap(find.text('Archived accounts'));
      await tester.pumpAndSettle();
      expect(find.text('Old wallet'), findsOneWidget);
    });

    testWidgets(
      'the trend: change in words, range switch asks for that window',
      (tester) async {
        usePhone(tester, logical: const Size(360, 2200));
        final fake = FakeAccounts([bank, card])
          ..firstDate = _day(100)
          ..deltas = [(date: _day(1), delta: 100000)];
        await tester.pumpWidget(screen(fake, asTab: true));
        await tester.pumpAndSettle();
        // Net now ₹8,300; yesterday's ₹1,000 gain is not in the older days.
        expect(find.text('Up ₹1,000 (13.7%) in 3 months'), findsOneWidget);
        expect(fake.trendFroms.last, _day(91));
        await tester.tap(find.text('All'));
        await tester.pumpAndSettle();
        expect(
          fake.trendFroms.last,
          isNull,
          reason: 'All asks for every change',
        );
        expect(find.textContaining('since the start'), findsOneWidget);
      },
    );

    testWidgets('Hide balance blanks the hero, the legend and the rows', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 2200));
      await tester.pumpWidget(screen(FakeAccounts([bank, card])));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AccountsScreen)),
      );
      container.read(balanceHiddenProvider.notifier).toggle();
      await tester.pumpAndSettle();
      expect(find.text('₹8,300'), findsNothing);
      expect(find.text('₹12,500.00'), findsNothing);
      expect(find.textContaining('••••'), findsWidgets);
      expect(find.text('₹4,200'), findsNothing, reason: 'the card figure is masked too');
      expect(find.textContaining('₹4,200 owed'), findsNothing, reason: 'and so is the Credit cards row total');
      expect(find.text('owed'), findsOneWidget, reason: 'the word stays, the figure goes');
    });

    group('clarity (grouping, figures, subtitles)', () {
      Account mk(String id, String name, String type, int balance, {String? bank, Map<String, Object?>? card, List<String> digits = const []}) =>
          Account.fromJson(json(id: id, name: name, type: type, balance: balance, institution: bank, card: card, digits: digits));
      Account cardOf(String id, String name, int balance, {String? bank, String last = '4609'}) =>
          mk(id, name, 'credit_card', balance, bank: bank, card: {'network': 'visa', 'lastFour': last});

      test('grouping is by type only: an overdrawn bank account is not "owed"', () {
        expect(accountOwes(mk('a', 'SBI Savings', 'bank', -91900)), isFalse);
        expect(accountBelowZero(mk('a', 'SBI Savings', 'bank', -91900)), isTrue);
        expect(accountOwes(cardOf('c', 'Card', 500)), isTrue, reason: 'a card in credit is still a card');
        expect(accountBelowZero(cardOf('c', 'Card', -500)), isFalse);
      });

      test('the Credit cards total is the sum of what the card rows show as owed', () {
        final list = [cardOf('a', 'A', -26250), cardOf('b', 'B', -26250), cardOf('c', 'C', 1219000), mk('d', 'SBI', 'bank', -91900)];
        // ₹262.50 shows as ₹263 on each row (half away from zero): 526, not the raw 525.
        expect(cardsOwedTotal(list), 52600);
        expect(cardsOwedTotal([cardOf('a', 'A', 0)]), 0);
      });

      test('the hero split: cards owe, an overdrawn bank lowers cash, a card in credit counts as other money, as the web', () {
        final parts = splitFromAccounts([mk('b', 'Main', 'bank', 100000), mk('o', 'SBI', 'bank', -91900), cardOf('c', 'C', -4000), cardOf('d', 'D', 2500)]);
        expect(parts.map((p) => (p.kind, p.amount)), [(SplitKind.cash, 100000 - 91900), (SplitKind.other, 2500), (SplitKind.owed, 4000)]);
      });

      test('a card owed under ₹0.50 is still owed: the row total and the split keep it', () {
        final list = [cardOf('c', 'C', -40), cardOf('d', 'D', -450)];
        expect(cardOwedShown(-40), 40);
        expect(cardsOwedTotal(list), 40 + 500, reason: 'each line shown: 0.40 and 5');
        expect(splitFromAccounts(list).map((p) => (p.kind, p.amount)), [(SplitKind.owed, 540)]);
      });

      test('net worth is the sum of the figures the rows show, and the legend parts add up to it', () {
        // 100.40 -> 100, 200.40 -> 200 (rounded one by one), an overdraft of 0.20 keeps its sign, a card owes 49.60 -> 50.
        final list = [
          mk('a', 'A', 'bank', 10040),
          mk('b', 'B', 'bank', 20040),
          mk('o', 'O', 'bank', -20),
          cardOf('c', 'C', -4960),
          mk('s', 'S', 'savings', 30050),
        ];
        expect(netWorthShown(list), 10000 + 20000 - 20 - 5000 + 30100);
        final parts = splitFromAccounts(list);
        final sum = parts.fold<int>(0, (s, p) => s + (p.kind == SplitKind.owed ? -p.amount : p.amount));
        expect(sum, netWorthShown(list));
        expect(netWorthShown(list), isNot(wholeOrSmall(list.fold<int>(0, (s, a) => s + a.balance))), reason: 'not one rounding of the raw total');
        expect(netWorthShown([mk('o', 'O', 'bank', -20)]), -20, reason: 'an overdraft under ₹1 keeps its sign');
      });

      testWidgets('rows say what each figure is, an overdrawn bank stays under Money you have', (tester) async {
        usePhone(tester, logical: const Size(360, 2200));
        final list = [
          mk('s', 'SBI Savings', 'bank', -91900, bank: 'sbi', digits: ['6390']),
          cardOf('c1', 'Axis Magnus', -26200, bank: 'axis'),
          cardOf('c2', 'ICICI Amazon', 1219000, bank: 'icici', last: '1111'),
          cardOf('c3', 'Paid up', 0, last: '2222'),
        ];
        await tester.pumpWidget(screen(FakeAccounts(list)));
        await tester.pumpAndSettle();
        final own = tester.getRect(find.text('Money you have')).top;
        final cards = tester.getRect(find.text('Cards')).top;
        final sbi = tester.getRect(find.text('SBI Savings').first).top;
        expect(sbi, greaterThan(own));
        expect(sbi, lessThan(cards), reason: 'the overdrawn bank is not moved under Cards');
        expect(find.text('\u2212₹919'), findsNWidgets(2), reason: 'the row and the card in front');
        expect(find.text('Below zero'), findsOneWidget);
        expect(find.text('Bank account · 6390'), findsOneWidget, reason: 'SBI is in the name: not repeated');
        expect(find.text('₹262'), findsNWidgets(2), reason: 'the row and the hero legend');
        expect(find.text('owed'), findsOneWidget);
        expect(find.text('₹12,190'), findsWidgets);
        expect(find.text('in credit'), findsOneWidget);
        expect(find.text('Nothing owed'), findsWidgets);
        expect(find.text('Credit card · 1111'), findsOneWidget);
        expect(find.textContaining('₹262 owed, due dates and limits'), findsOneWidget, reason: 'the card in credit counts 0');
      });

      testWidgets('TalkBack: the row names the figure, an overdraft says to check the opening balance', (tester) async {
        usePhone(tester, logical: const Size(360, 2200));
        final handle = tester.ensureSemantics();
        final list = [
          mk('s', 'SBI Savings', 'bank', -91900, bank: 'sbi', digits: ['6390']),
          cardOf('c1', 'Axis Magnus', -26200, bank: 'axis'),
          cardOf('c2', 'ICICI Amazon', 1219000, bank: 'icici', last: '1111'),
          cardOf('c3', 'Paid up', 0, last: '2222'),
        ];
        await tester.pumpWidget(screen(FakeAccounts(list)));
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('SBI Savings, Bank account · 6390, minus 919 rupees, below zero, check its opening balance'), findsOneWidget);
        expect(find.bySemanticsLabel('Axis Magnus, Credit card · 4609, 262 rupees owed'), findsOneWidget);
        expect(find.bySemanticsLabel('ICICI Amazon, Credit card · 1111, 12,190 rupees in credit'), findsOneWidget);
        expect(find.bySemanticsLabel('Paid up, Credit card · 2222, nothing owed'), findsOneWidget);
        handle.dispose();
      });

      testWidgets('figures under ₹0.50 keep their paise and sign: overdraft, owed card, hero, TalkBack', (tester) async {
        usePhone(tester, logical: const Size(360, 2200));
        final handle = tester.ensureSemantics();
        final list = [mk('o', 'Tiny overdraft', 'bank', -20), cardOf('c1', 'Small card', -40, last: '3333')];
        await tester.pumpWidget(screen(FakeAccounts(list)));
        await tester.pumpAndSettle();
        expect(find.text('\u2212₹0.20'), findsWidgets, reason: 'the row (and the hero net worth part), signed');
        expect(find.text('₹0.40'), findsWidgets, reason: 'the card row keeps its paise');
        expect(find.text('Nothing owed'), findsNothing, reason: 'a card owing 40 paise is not settled');
        expect(find.textContaining('₹0.40 owed, due dates and limits'), findsOneWidget);
        expect(find.bySemanticsLabel('Small card, Credit card · 3333, 40 paise owed'), findsOneWidget);
        expect(find.bySemanticsLabel('Tiny overdraft, Bank account, minus 20 paise, below zero, check its opening balance'), findsOneWidget);
        expect(tester.widget<AccountsHero>(find.byType(AccountsHero)).net, -60, reason: 'the hero net is the sum of the shown figures, signed');
        handle.dispose();
      });

      testWidgets('Hide balance masks every figure and the Credit cards total', (tester) async {
        usePhone(tester, logical: const Size(360, 2200));
        final list = [mk('s', 'SBI Savings', 'bank', -91900), cardOf('c1', 'Axis Magnus', -26200), cardOf('c3', 'Paid up', 0, last: '2222')];
        await tester.pumpWidget(screen(FakeAccounts(list)));
        await tester.pumpAndSettle();
        ProviderScope.containerOf(tester.element(find.byType(AccountsScreen))).read(balanceHiddenProvider.notifier).toggle();
        await tester.pumpAndSettle();
        expect(find.textContaining('919'), findsNothing);
        expect(find.textContaining('₹262'), findsNothing);
        expect(find.text('Nothing owed'), findsNothing, reason: 'a settled card shows only the mask when hidden');
      });

      test('the subtitle: kind and last four, the bank only when the name lacks it (shared golden)', () {
        final golden = jsonDecode(File('../../packages/shared/src/account-subtitle-golden.json').readAsStringSync()) as Map<String, dynamic>;
        for (final c in (golden['cases'] as List).cast<Map<String, dynamic>>()) {
          final a = c['account'] as Map<String, dynamic>;
          final type = a['type'] as String;
          final last = a['lastFour'] as String?;
          final acct = Account.fromJson(
            json(
              name: a['name'] as String,
              type: type,
              institution: a['institution'] as String?,
              card: last != null ? {'lastFour': last} : null,
              digits: [for (final d in (a['matchDigits'] as List? ?? const [])) d as String],
            ),
          );
          expect(accountListSubtitle(acct), c['expected'], reason: c['name'] as String);
        }
      });
    });

    testWidgets(
      'as a tab there is no back button and no Lent and borrowed row',
      (tester) async {
        usePhone(tester, logical: const Size(360, 2200));
        await tester.pumpWidget(
          screen(FakeAccounts([bank, card]), asTab: true),
        );
        await tester.pumpAndSettle();
        expect(find.byTooltip('Back'), findsNothing);
        expect(find.text('Lent and borrowed'), findsNothing);
      },
    );

    testWidgets('Add a card opens the sheet on a credit card', (tester) async {
      usePhone(tester, logical: const Size(360, 2200));
      final fake = FakeAccounts([bank]);
      await tester.pumpWidget(screen(fake));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add a card'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Axis');
      await tester.pump();
      await tester.tap(find.text('Create account'));
      await closeSheet(tester);
      expect(fake.calls.single, 'create:Axis:credit_card');
    });

    testWidgets('a Credit cards row under Cards shows the owed total once there is a card', (tester) async {
      usePhone(tester, logical: const Size(360, 2200));
      await tester.pumpWidget(screen(FakeAccounts([bank])));
      await tester.pumpAndSettle();
      expect(find.text('Credit cards'), findsNothing, reason: 'no card, no row');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(screen(FakeAccounts([bank, card])));
      await tester.pumpAndSettle();
      expect(find.text('Credit cards'), findsOneWidget);
      expect(find.textContaining('₹4,200 owed, due dates and limits'), findsOneWidget);
    });

    testWidgets('Change the order saves the new order', (tester) async {
      usePhone(tester, logical: const Size(360, 2200));
      final fake = FakeAccounts([bank, card]);
      await tester.pumpWidget(screen(fake));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Change the order'));
      await tester.tap(find.text('Change the order'));
      await tester.pumpAndSettle();
      final save = find.widgetWithText(TextButton, 'Save');
      expect(
        tester.widget<TextButton>(save).onPressed,
        isNull,
        reason: 'nothing moved yet',
      );
      await tester.timedDrag(
        find.byIcon(LucideIcons.gripVertical).first,
        const Offset(0, 140),
        const Duration(milliseconds: 500),
      );
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(fake.calls, ['reorder:c1,a1']);
    });

    testWidgets('long press on a row archives it too', (tester) async {
      usePhone(tester, logical: const Size(360, 2200));
      final fake = FakeAccounts([bank, card]);
      await tester.pumpWidget(screen(fake));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Credit card · 4242'));
      await tester.pumpAndSettle();
      expect(fake.calls, ['archive:c1']);
    });

    testWidgets('a wide window puts the hero beside the lists', (tester) async {
      usePhone(tester, logical: const Size(1100, 1400));
      await tester.pumpWidget(
        screen(FakeAccounts([bank, card, old]), asTab: true),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final hero = tester.getRect(find.byType(AccountsHero));
      final own = tester.getRect(find.text('Money you have'));
      expect(
        own.left,
        greaterThan(hero.right),
        reason: 'the lists sit to the right of the hero',
      );
    });

    test('the split from the live accounts', () {
      expect(splitFromAccounts([bank, card]).map((p) => (p.kind, p.amount)), [
        (SplitKind.cash, 1250000),
        (SplitKind.owed, 420000),
      ]);
    });

    testWidgets('swiping to the card shows its limit and due day', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(screen(FakeAccounts([bank, card])));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(PageView));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(PageView), const Offset(-250, 0));
      await tester.pumpAndSettle();
      expect(
        find.text('Axis Magnus'),
        findsNWidgets(2),
        reason: 'the row and the detail',
      );
      // The same figures as the Credit cards screen (CardSummary): the share used, then what is left.
      expect(find.text('2% of ₹1,50,000 used · fine'), findsOneWidget);
      expect(find.text('₹1,45,800 available'), findsOneWidget);
      expect(find.text('Bill due on the 25th'), findsOneWidget);
    });

    testWidgets('long press archives with Undo that restores', (tester) async {
      usePhone(tester, logical: const Size(360, 1400));
      final fake = FakeAccounts([bank]);
      await tester.pumpWidget(screen(fake));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(AccountCard).first);
      await tester.pumpAndSettle();
      await tester.longPress(find.byType(AccountCard).first);
      await tester.pumpAndSettle();
      expect(fake.calls, ['archive:a1']);
      expect(find.text('Archived HDFC Bank'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(fake.calls, ['archive:a1', 'restore:a1']);
    });

    testWidgets('no accounts: says so and offers Add account', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(screen(FakeAccounts([])));
      await tester.pumpAndSettle();
      expect(find.textContaining('No accounts yet'), findsOneWidget);
      expect(find.text('Add account'), findsOneWidget);
    });

    testWidgets('a failure shows its message and Try again', (tester) async {
      usePhone(tester);
      final fake = FakeAccounts([])
        ..listError = const ApiException(code: 'NETWORK', message: '');
      await tester.pumpWidget(screen(fake));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't load your accounts"), findsOneWidget);
      fake
        ..listError = null
        ..accounts = [bank];
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountCard), findsOneWidget);
    });

    for (final (brightness, scale) in variants) {
      testWidgets('fits at ${scale}x text in ${brightness.name}', (
        tester,
      ) async {
        usePhone(tester);
        await tester.pumpWidget(
          screen(
            FakeAccounts([bank, card, old]),
            brightness: brightness,
            scale: scale,
            asTab: true,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, -3000),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('account sheet', () {
    Future<FakeAccounts> open(
      WidgetTester tester,
      List<Account> accounts, {
      double scale = 1,
      Brightness b = Brightness.light,
    }) async {
      usePhone(tester, logical: const Size(360, 1400));
      final fake = FakeAccounts(accounts);
      await tester.pumpWidget(screen(fake, brightness: b, scale: scale));
      await tester.pumpAndSettle();
      return fake;
    }

    // Scrolls the sheet's form (the vertical list, not a text field's own scroller) until [f] is built and on screen.
    Future<void> reveal(WidgetTester tester, Finder f) async {
      await tester.scrollUntilVisible(
        f,
        200,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last,
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'add: Create waits for a name, then creates a bank account with the app-made id',
      (tester) async {
        final fake = await open(tester, []);
        await tester.tap(find.byTooltip('Add account'));
        await tester.pumpAndSettle();
        FilledButton save() => tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Create account'),
        );
        expect(save().onPressed, isNull);
        await tester.enterText(
          find.widgetWithText(TextField, 'Name'),
          'Federal Bank',
        );
        await tester.enterText(find.byKey(const Key('openingBalance')), '5000');
        await tester.pump();
        expect(save().onPressed, isNotNull);
        await tester.tap(find.text('Create account'));
        await closeSheet(tester);
        expect(fake.calls, ['create:Federal Bank:bank']);
        expect(uuidPattern.hasMatch(fake.lastCreate!['id']! as String), isTrue);
        expect(fake.lastCreate!['openingBalance'], 500000);
        expect(fake.lastCreate!['color'], 'blue', reason: 'the colour is chosen for the person');
        expect(
          find.widgetWithText(FilledButton, 'Create account'),
          findsNothing,
          reason: 'sheet closed',
        );
      },
    );

    testWidgets(
      'add a credit card: network, digits, limit and days go in the card details',
      (tester) async {
        final fake = await open(tester, []);
        await tester.tap(find.byTooltip('Add account'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Name'),
          'Axis Magnus',
        );
        await tester.tap(find.text('Credit card'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Visa'));
        await tester.tap(find.text('Visa'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Last 4 digits'),
          '4242',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Credit limit'),
          '150000',
        );
        await tester.enterText(find.widgetWithText(TextField, 'Bill day'), '5');
        await tester.enterText(find.widgetWithText(TextField, 'Due day'), '25');
        await tester.pump();
        await tester.tap(find.text('Create account'));
        await closeSheet(tester);
        expect(fake.calls.single, 'create:Axis Magnus:credit_card');
        final c = fake.lastCreate!['card']! as Map;
        expect(c['creditLimit'], 15000000);
        expect(c['lastFour'], '4242');
        expect(c['network'], 'visa');
        expect(c['billDay'], 5);
        expect(c['dueDay'], 25);
      },
    );

    group('card opening figure', () {
      Future<void> newCard(WidgetTester tester) async {
        await tester.tap(find.byTooltip('Add account'));
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Axis Magnus');
        await tester.tap(find.text('Credit card').last);
        await tester.pumpAndSettle();
      }

      Future<void> typeLimit(WidgetTester tester, String limit) async {
        await reveal(tester, find.widgetWithText(TextField, 'Credit limit'));
        await tester.enterText(find.widgetWithText(TextField, 'Credit limit'), limit);
        await tester.pump();
      }

      Future<void> backToTop(WidgetTester tester) async {
        await tester.scrollUntilVisible(
          find.byKey(const Key('availableSwitch')),
          -200,
          scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last,
        );
        await tester.pumpAndSettle();
      }

      testWidgets('a bank account keeps "Opening balance"', (tester) async {
        await open(tester, []);
        await tester.tap(find.byTooltip('Add account'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextField, 'Opening balance'), findsOneWidget);
        expect(find.text('Amount you owe now'), findsNothing);
        expect(find.byKey(const Key('availableSwitch')), findsNothing);
      });

      testWidgets('a card asks what is owed, typed positive and stored below zero', (tester) async {
        final fake = await open(tester, []);
        await newCard(tester);
        expect(find.widgetWithText(TextField, 'Amount you owe now'), findsOneWidget);
        expect(find.text("What's on your card today, not your limit or available credit."), findsOneWidget);
        expect(find.text('Opening balance'), findsNothing);
        await tester.enterText(find.byKey(const Key('openingBalance')), '5000');
        await typeLimit(tester, '30000');
        await backToTop(tester);
        expect(find.text('₹5,000 owed · ₹25,000 available'), findsOneWidget);
        await tester.tap(find.text('Create account'));
        await closeSheet(tester);
        expect(fake.lastCreate!['openingBalance'], -500000);
      });

      testWidgets('from the available credit: owed is the limit minus it', (tester) async {
        final fake = await open(tester, []);
        await newCard(tester);
        await typeLimit(tester, '30000');
        await backToTop(tester);
        await tester.tap(find.byKey(const Key('availableSwitch')));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextField, 'Available to spend now'), findsOneWidget);
        await tester.enterText(find.byKey(const Key('availableNow')), '30000');
        await tester.pump();
        expect(find.text('₹0 · ₹30,000 available'), findsOneWidget);
        await tester.enterText(find.byKey(const Key('availableNow')), '26000');
        await tester.pump();
        expect(find.text('₹4,000 owed · ₹26,000 available'), findsOneWidget);
        await tester.tap(find.text('Create account'));
        await closeSheet(tester);
        expect(fake.lastCreate!['openingBalance'], -400000);
      });

      testWidgets('available credit needs the limit and cannot pass it', (tester) async {
        final fake = await open(tester, []);
        await newCard(tester);
        await tester.tap(find.byKey(const Key('availableSwitch')));
        await tester.pumpAndSettle();
        expect(find.text('Add the credit limit below to work out what you owe.'), findsOneWidget);
        await typeLimit(tester, '30000');
        await backToTop(tester);
        await tester.enterText(find.byKey(const Key('availableNow')), '31000');
        await tester.pump();
        expect(find.text("Available to spend can't be more than the credit limit."), findsOneWidget);
        await tester.tap(find.text('Create account'));
        await tester.pumpAndSettle();
        expect(fake.calls, isEmpty);
      });

      testWidgets('editing a card shows what it owed as a positive figure', (tester) async {
        final owing = Account.fromJson(
          json(
            id: 'c9',
            name: 'IDFC First',
            type: 'credit_card',
            balance: -500000,
            openingBalance: -500000,
            card: {'network': 'visa', 'creditLimit': 2500000},
          ),
        );
        final fake = await open(tester, [owing]);
        await tester.tap(find.byType(AccountCard).first);
        await tester.pumpAndSettle();
        final field = tester.widget<TextField>(find.byKey(const Key('openingBalance')));
        expect(field.controller!.text, '5000');
        expect(find.text('₹5,000 owed · ₹20,000 available'), findsOneWidget);
        await tester.enterText(find.byKey(const Key('openingBalance')), '262');
        await tester.pump();
        await tester.tap(find.text('Save changes'));
        await closeSheet(tester);
        expect(fake.lastChanges, {'openingBalance': -26200});
      });

      testWidgets('a pasted figure with the true minus (U+2212) is read like a hyphen', (tester) async {
        final fake = await open(tester, [bank]);
        await tester.tap(find.byType(AccountCard).first);
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('openingBalance')), '\u2212250.50');
        await tester.pump();
        await tester.tap(find.text('Save changes'));
        await closeSheet(tester);
        expect(fake.lastChanges, {'openingBalance': -25050});
      });

      testWidgets('a card with transactions keeps one meaning: the opening owed, no available switch', (tester) async {
        final used = Account.fromJson(
          json(
            id: 'c8',
            name: 'HDFC Regalia',
            type: 'credit_card',
            balance: -800000,
            openingBalance: -500000,
            card: {'network': 'visa', 'creditLimit': 2500000},
          ),
        );
        final fake = await open(tester, [used]);
        await tester.tap(find.byType(AccountCard).first);
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextField, 'Amount you owed when you added it'), findsOneWidget);
        expect(find.byKey(const Key('availableSwitch')), findsNothing);
        expect(tester.widget<TextField>(find.byKey(const Key('openingBalance'))).controller!.text, '5000');
        await tester.enterText(find.byKey(const Key('openingBalance')), '4000');
        await tester.pump();
        // What the card will show today: the transactions on top of the new opening figure.
        expect(find.text('₹7,000 owed · ₹18,000 available'), findsOneWidget);
        await tester.tap(find.text('Save changes'));
        await closeSheet(tester);
        expect(fake.lastChanges, {'openingBalance': -400000});
      });

      testWidgets('on a shared limit the available switch is off, with the reason', (tester) async {
        final a = Account.fromJson(
          json(id: 'v1', name: 'HDFC Visa', type: 'credit_card', balance: 0, card: {'creditLimit': 3000000, 'creditLineId': 'L'}),
        );
        final b = Account.fromJson(
          json(id: 'r1', name: 'HDFC RuPay', type: 'credit_card', balance: 0, card: {'creditLimit': 3000000, 'creditLineId': 'L'}),
        );
        await open(tester, [a, b]);
        await tester.tap(find.byType(AccountCard).first);
        await tester.pumpAndSettle();
        expect(find.text('Not for a shared limit: the available figure covers every card on it.'), findsOneWidget);
        final sw = tester.widget<Switch>(find.descendant(of: find.byKey(const Key('availableSwitch')), matching: find.byType(Switch)));
        expect(sw.onChanged, isNull);
      });

      for (final (b, scale) in variants) {
        testWidgets('the card figure lays out (${b.name}, ${scale}x)', (tester) async {
          await open(tester, [], scale: scale, b: b);
          await newCard(tester);
          await tester.tap(find.byKey(const Key('availableSwitch')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byKey(const Key('availableNow')), findsOneWidget);
        });
      }
    });

    testWidgets(
      'a card can share the limit of another card, and come on one bill with it',
      (tester) async {
        final mastercard = Account.fromJson(
          json(
            id: 'mc',
            name: 'HDFC Mastercard',
            type: 'credit_card',
            balance: 0,
            card: {'network': 'mastercard', 'creditLimit': 3000000, 'creditLineId': 'L'},
          ),
        );
        final fake = await open(tester, [mastercard]);
        await tester.tap(find.byTooltip('Add account'));
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextField, 'Name'), 'HDFC RuPay');
        // The accounts list behind the sheet also says "Credit card": the sheet's tile is the last one.
        await tester.tap(find.text('Credit card').last);
        await tester.pumpAndSettle();
        // The choice only appears when there is another card to share with.
        await tester.ensureVisible(find.text('Visa'));
        await tester.pumpAndSettle();
        // "HDFC RuPay" is HDFC by its name; the Mastercard has no bank set, so it may share (ADR 0028).
        await reveal(tester, find.byKey(const Key('shareSwitch')));
        expect(find.text('Shares its limit with another card'), findsOneWidget);
        expect(find.byKey(const ValueKey('share-mc')), findsNothing, reason: 'no until the person says yes');
        expect(find.text('Bill'), findsNothing);
        await tester.tap(find.byKey(const Key('shareSwitch')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('share-mc')), findsOneWidget);
        // Joining a limit shows that limit, and asks about the bill.
        expect(find.widgetWithText(TextField, 'Shared credit limit'), findsOneWidget);
        final limit = tester.widget<TextField>(find.widgetWithText(TextField, 'Shared credit limit'));
        expect(limit.controller!.text, '30000');
        await reveal(tester, find.text('One bill with the other card'));
        await tester.tap(find.text('One bill with the other card'));
        await tester.pumpAndSettle();
        await reveal(tester, find.widgetWithText(TextField, 'Shared bill day'));
        expect(find.widgetWithText(TextField, 'Shared bill day'), findsOneWidget);
        await tester.tap(find.text('Create account'));
        await closeSheet(tester);
        final c = fake.lastCreate!['card']! as Map;
        expect(c['shareLimitWith'], 'mc');
        expect(c['billTogether'], true);
        expect(c['creditLimit'], 3000000);
      },
    );

    testWidgets('with no other card there is no sharing choice, and the card keeps its own limit', (
      tester,
    ) async {
      final fake = await open(tester, []);
      await tester.tap(find.byTooltip('Add account'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Solo');
      await tester.tap(find.text('Credit card'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Visa'));
      await tester.pumpAndSettle();
      expect(find.text('Its own limit'), findsNothing);
      await tester.enterText(find.widgetWithText(TextField, 'Credit limit'), '50000');
      await tester.pump();
      await tester.tap(find.text('Create account'));
      await closeSheet(tester);
      final c = fake.lastCreate!['card']! as Map;
      expect(c['shareLimitWith'], isNull);
      expect(c['billTogether'], false);
      expect(c['creditLimit'], 5000000);
    });

    testWidgets('match digits are split on commas and sent as a list', (
      tester,
    ) async {
      final fake = await open(tester, []);
      await tester.tap(find.byTooltip('Add account'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Bank');
      await tester.ensureVisible(
        find.widgetWithText(TextField, 'Last 4 digits in bank messages'),
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Last 4 digits in bank messages'),
        '1234, 5678',
      );
      await tester.pump();
      await tester.tap(find.text('Create account'));
      await closeSheet(tester);
      expect(fake.lastCreate!['matchDigits'], ['1234', '5678']);
    });

    testWidgets('a bad day of the month is explained and nothing is sent', (
      tester,
    ) async {
      final fake = await open(tester, []);
      await tester.tap(find.byTooltip('Add account'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Card');
      await tester.tap(find.text('Credit card'));
      await tester.pumpAndSettle();
      await reveal(tester, find.widgetWithText(TextField, 'Bill day'));
      await tester.enterText(find.widgetWithText(TextField, 'Bill day'), '45');
      await tester.pump();
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(find.textContaining('day of the month'), findsOneWidget);
      expect(fake.calls, isEmpty);
    });

    testWidgets('picking a colour tints the preview card', (tester) async {
      await open(tester, []);
      await tester.tap(find.byTooltip('Add account'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<AccountCard>(find.byType(AccountCard)).tint,
        isNull,
        reason: 'a new account stays on its type\'s own metal until a colour is picked',
      );
      await tester.ensureVisible(find.byKey(const Key('colourChange')));
      await tester.tap(find.byKey(const Key('colourChange')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.bySemanticsLabel('Red'));
      await tester.tap(find.bySemanticsLabel('Red'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<AccountCard>(find.byType(AccountCard)).tint,
        RowColors.red,
      );
    });

    testWidgets('editing shows only the account type, and says it is fixed', (
      tester,
    ) async {
      await open(tester, [bank]);
      await tester.tap(
        find.descendant(
          of: find.byType(AccountCard),
          matching: find.text('HDFC Bank'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bank account'), findsOneWidget);
      expect(find.text('Cash'), findsNothing);
      expect(find.textContaining('type is fixed'), findsOneWidget);
    });

    testWidgets('edit: renaming sends only the name', (tester) async {
      final fake = await open(tester, [bank]);
      await tester.tap(find.byType(AccountCard).first);
      await tester.pumpAndSettle();
      expect(find.text('Edit account'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Name'),
        'HDFC Salary',
      );
      await tester.pump();
      await tester.tap(find.text('Save changes'));
      await closeSheet(tester);
      expect(fake.calls, ['update:a1']);
      // An edit never guesses the bank from a new name: no bank saved stays no bank.
      expect(fake.lastChanges, {'name': 'HDFC Salary'});
    });

    testWidgets('edit: Counts as savings shows for a savings account and sends only that', (tester) async {
      final saving = bank.copyWith(type: 'savings');
      final fake = await open(tester, [saving]);
      await tester.tap(find.byType(AccountCard).first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('countsAsSavings')),
        200,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last,
      );
      await tester.tap(find.byKey(const Key('countsAsSavings')));
      await tester.pump();
      await tester.tap(find.text('Save changes'));
      await closeSheet(tester);
      expect(fake.lastChanges, {'countsAsSavings': true});
    });

    testWidgets('edit: a bank account has no Counts as savings switch', (tester) async {
      await open(tester, [bank]);
      await tester.tap(find.byType(AccountCard).first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('countsAsSavings')), findsNothing);
    });

    testWidgets('edit: the opening balance is editable', (tester) async {
      final fake = await open(tester, [bank]);
      await tester.tap(find.byType(AccountCard).first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('openingBalance')), '250.50');
      await tester.pump();
      await tester.tap(find.text('Save changes'));
      await closeSheet(tester);
      expect(fake.lastChanges, {'openingBalance': 25050});
    });

    testWidgets('edit: Save stays off until something changes', (tester) async {
      await open(tester, [bank]);
      await tester.tap(find.byType(AccountCard).first);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save changes'),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets('edit a card: the whole card is sent when one field changes', (
      tester,
    ) async {
      final fake = await open(tester, [card]);
      await tester.tap(find.byType(AccountCard).first);
      await tester.pumpAndSettle();
      await reveal(tester, find.widgetWithText(TextField, 'Credit limit'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Credit limit'),
        '200000',
      );
      await tester.pump();
      await tester.tap(find.text('Save changes'));
      await closeSheet(tester);
      final sent = fake.lastChanges!['card']! as Map;
      expect(sent['creditLimit'], 20000000);
      expect(sent['network'], 'visa');
      expect(sent['dueDay'], 25);
      expect(fake.lastChanges!.keys, ['card']);
    });

    testWidgets('editing a card on a shared limit keeps it on that limit', (tester) async {
      Account on(String id, String name, {bool together = false}) => Account.fromJson(
        json(
          id: id,
          name: name,
          type: 'credit_card',
          balance: 0,
          card: {'network': 'visa', 'creditLimit': 3000000, 'creditLineId': 'L', 'billTogether': together, 'dueDay': 25},
        ),
      );
      final mc = on('mc', 'HDFC Mastercard');
      final ru = on('ru', 'HDFC RuPay', together: true);
      final fake = await open(tester, [mc, ru]);
      await tester.tap(find.text('HDFC RuPay').first);
      await tester.pumpAndSettle();
      // Untouched, nothing to save.
      expect(
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save changes')).onPressed,
        isNull,
      );
      await tester.ensureVisible(find.text('Visa'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Shared credit limit'), '40000');
      await tester.pump();
      await tester.tap(find.text('Save changes'));
      await closeSheet(tester);
      final sent = fake.lastChanges!['card']! as Map;
      // Still on the Mastercard's limit, still on one bill; the new limit applies to the line.
      expect(sent['shareLimitWith'], 'mc');
      expect(sent['billTogether'], true);
      expect(sent['creditLimit'], 4000000);
    });

    testWidgets('going back to a limit of its own brings back the one typed before', (tester) async {
      final mastercard = Account.fromJson(
        json(
          id: 'mc',
          name: 'HDFC Mastercard',
          type: 'credit_card',
          balance: 0,
          card: {'network': 'mastercard', 'creditLimit': 3000000, 'creditLineId': 'L'},
        ),
      );
      await open(tester, [mastercard]);
      await tester.tap(find.byTooltip('Add account'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'HDFC RuPay');
      await tester.tap(find.text('Credit card').last);
      await tester.pumpAndSettle();
      await reveal(tester, find.widgetWithText(TextField, 'Credit limit'));
      await tester.enterText(find.widgetWithText(TextField, 'Credit limit'), '50000');
      await reveal(tester, find.byKey(const Key('shareSwitch')));
      await tester.tap(find.byKey(const Key('shareSwitch')));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Shared credit limit')).controller!.text, '30000');
      await reveal(tester, find.byKey(const Key('shareSwitch')));
      await tester.tap(find.byKey(const Key('shareSwitch')));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Credit limit')).controller!.text, '50000');
    });

    testWidgets(
      'an account with no transactions can be deleted, after asking',
      (tester) async {
        final fake = await open(tester, [bank]);
        await tester.tap(find.byType(AccountCard).first);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Delete account'));
        await tester.tap(find.text('Delete account'));
        await tester.pumpAndSettle();
        expect(find.text('Delete HDFC Bank?'), findsOneWidget);
        await tester.tap(
          find.widgetWithText(TextButton, 'Delete').last,
          warnIfMissed: false,
        );
        await closeSheet(tester);
        expect(fake.calls, ['delete:a1']);
      },
    );

    testWidgets('an account with transactions can only be archived', (
      tester,
    ) async {
      await open(tester, [card]);
      await tester.tap(find.byType(AccountCard).first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Archive account'),
        300,
        scrollable: find
            .descendant(
              of: find.byType(AccountForm),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Delete account'), findsNothing);
      await tester.scrollUntilVisible(
        find.textContaining('only be archived'),
        300,
        scrollable: find
            .descendant(
              of: find.byType(AccountForm),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.textContaining('only be archived'), findsOneWidget);
    });

    testWidgets('archive happens at once, with an Undo that restores', (tester) async {
      final fake = await open(tester, [bank]);
      await tester.tap(find.byType(AccountCard).first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Archive account'));
      await tester.tap(find.text('Archive account'));
      await closeSheet(tester);
      expect(find.text('Archive HDFC Bank?'), findsNothing, reason: 'a reversible action does not ask first');
      expect(fake.calls, ['archive:a1']);
      expect(find.text('Archived HDFC Bank'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(fake.calls, ['archive:a1', 'restore:a1']);
    });

    testWidgets('an archived account can be restored, not edited', (
      tester,
    ) async {
      final fake = await open(tester, [old]);
      await tester.tap(find.text('Old wallet'));
      await tester.pumpAndSettle();
      expect(find.text('Archived account'), findsOneWidget);
      expect(find.text('Save changes'), findsNothing);
      await tester.tap(find.text('Restore account'));
      await closeSheet(tester);
      expect(fake.calls, ['restore:o1']);
    });

    for (final (brightness, scale) in variants) {
      testWidgets(
        'the card form fits at ${scale}x text in ${brightness.name}',
        (tester) async {
          final fake = FakeAccounts([card]);
          usePhone(tester);
          await tester.pumpWidget(
            screen(fake, brightness: brightness, scale: scale),
          );
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.byType(AccountCard).first);
          await tester.pumpAndSettle();
          await tester.tap(find.byType(AccountCard).first);
          await tester.pumpAndSettle();
          expect(find.text('Edit account'), findsOneWidget);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.drag(
            find.byType(Scrollable).last,
            const Offset(0, -2000),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('account identity', () {
    Account acc(String id, String name, String type, {String? bank, String? last, bool archived = false}) =>
        Account.fromJson(
          json(
            id: id,
            name: name,
            type: type,
            institution: bank,
            archived: archived,
            card: type == 'credit_card' ? {'network': 'visa', 'lastFour': ?last} : null,
            digits: type != 'credit_card' && last != null ? [last] : const [],
          ),
        );

    test('the second line names the bank and the last digits, leaving out what is missing', () {
      expect(accountIdentityLine(acc('a', 'Salary', 'bank', bank: 'hdfc', last: '4321')), 'HDFC · •• 4321');
      expect(accountIdentityLine(acc('a', 'Salary', 'bank', bank: 'hdfc')), 'HDFC');
      expect(accountIdentityLine(acc('a', 'Card', 'credit_card', last: '4242')), '•• 4242');
      expect(accountIdentityLine(acc('a', 'Cash', 'cash')), isNull);
      // An id from a newer server's list is not shown.
      expect(accountIdentityLine(acc('a', 'X', 'bank', bank: 'zz_new')), isNull);
      expect(accountIdentitySpoken(acc('a', 'Salary', 'bank', bank: 'sbi', last: '1111')), 'State Bank of India, ending 1111');
    });

    test('sameInstitution: same bank, or either not known', () {
      expect(sameInstitution('hdfc', 'hdfc'), isTrue);
      expect(sameInstitution('hdfc', 'axis'), isFalse);
      expect(sameInstitution(null, 'axis'), isTrue);
      expect(sameInstitution('hdfc', null), isTrue);
      expect(sameInstitution('', 'axis'), isTrue);
      expect(sameInstitution(null, null), isTrue);
    });

    test('shareableCards mirrors the shared helper: live cards but itself, and by bank only when asked', () {
      final all = [
        acc('self', 'HDFC Regalia', 'credit_card', bank: 'hdfc'),
        acc('h2', 'HDFC Millennia', 'credit_card', bank: 'hdfc'),
        acc('ax', 'Axis Ace', 'credit_card', bank: 'axis'),
        acc('nb', 'Old card', 'credit_card'),
        acc('gone', 'HDFC Old', 'credit_card', bank: 'hdfc', archived: true),
        acc('bk', 'HDFC Savings', 'bank', bank: 'hdfc'),
      ];
      List<String> ids(List<Account> l) => [for (final a in l) a.id];
      expect(ids(shareableCards(all, 'self')), ['h2', 'ax', 'nb']);
      expect(ids(shareableCards(all, 'self', byBank: true, institution: 'hdfc')), ['h2', 'nb']);
      expect(ids(shareableCards(all, 'self', byBank: true, institution: 'axis')), ['ax', 'nb']);
      // No bank known on this card: any card (the API's rule; the sheet asks for the bank first anyway).
      expect(ids(shareableCards(all, null, byBank: true)), ['self', 'h2', 'ax', 'nb']);
    });
  });

  group('account picker', () {
    final many = [
      Account.fromJson(json(id: 'cash', name: 'Pocket', type: 'cash', balance: 50000)),
      Account.fromJson(
        json(id: 'hdfc-cc', name: 'Regalia', type: 'credit_card', balance: -420000, institution: 'hdfc', card: {
          'network': 'visa',
          'lastFour': '4242',
        }),
      ),
      Account.fromJson(json(id: 'hdfc-sb', name: 'Salary', type: 'bank', institution: 'hdfc', digits: ['4321'])),
      Account.fromJson(json(id: 'sbi-sb', name: 'Salary', type: 'savings', institution: 'sbi', digits: ['9876'])),
      Account.fromJson(json(id: 'paytm', name: 'Paytm', type: 'wallet', institution: 'paytm')),
      Account.fromJson(json(id: 'inv', name: 'Stocks', type: 'investment')),
      Account.fromJson(
        json(id: 'axis-cc', name: 'Ace', type: 'credit_card', institution: 'axis', card: {'network': 'visa', 'lastFour': '1111'}),
      ),
      Account.fromJson(json(id: 'old', name: 'Old', type: 'bank', archived: true)),
    ];

    Widget picker(List<Account> accounts, {Brightness b = Brightness.light, double scale = 1}) => harness(
      screen: Scaffold(body: AccountPickerSheet(accounts: accounts, selectedId: 'hdfc-sb')),
      brightness: b,
      textScale: scale,
    );

    double top(WidgetTester tester, Finder f) => tester.getTopLeft(f).dy;

    testWidgets('groups Bank accounts, Cards, Cash and wallets, Other in order; archived left out', (tester) async {
      usePhone(tester, logical: const Size(360, 1600));
      await tester.pumpWidget(picker(many));
      await tester.pumpAndSettle();
      final headers = ['Bank accounts', 'Cards', 'Cash and wallets', 'Other'];
      for (var i = 1; i < headers.length; i++) {
        expect(top(tester, find.text(headers[i])), greaterThan(top(tester, find.text(headers[i - 1]))));
      }
      // Each account under its own group.
      final rows = {
        'hdfc-sb': ('Bank accounts', 'Cards'),
        'sbi-sb': ('Bank accounts', 'Cards'),
        'hdfc-cc': ('Cards', 'Cash and wallets'),
        'axis-cc': ('Cards', 'Cash and wallets'),
        'cash': ('Cash and wallets', 'Other'),
        'paytm': ('Cash and wallets', 'Other'),
      };
      for (final MapEntry(key: id, value: (from, to)) in rows.entries) {
        final y = top(tester, find.byKey(ValueKey('pick-$id')));
        expect(y, greaterThan(top(tester, find.text(from))), reason: id);
        expect(y, lessThan(top(tester, find.text(to))), reason: id);
      }
      expect(top(tester, find.byKey(const ValueKey('pick-inv'))), greaterThan(top(tester, find.text('Other'))));
      expect(find.byKey(const ValueKey('pick-old')), findsNothing);
      // Two accounts named Salary are told apart by their bank and digits.
      expect(find.text('HDFC · •• 4321'), findsOneWidget);
      expect(find.text('SBI · •• 9876'), findsOneWidget);
      expect(find.text('HDFC · •• 4242'), findsOneWidget);
      // The row reads as one thing to a screen reader, balance included.
      expect(
        find.bySemanticsLabel(RegExp(r'^Salary, HDFC Bank, ending 4321, balance ')),
        findsOneWidget,
      );
    });

    testWidgets('more than 6 accounts get a search by name, bank or last digits', (tester) async {
      usePhone(tester, logical: const Size(360, 1600));
      await tester.pumpWidget(picker(many));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('accountSearch')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('accountSearch')), 'hdfc');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pick-hdfc-sb')), findsOneWidget);
      expect(find.byKey(const ValueKey('pick-hdfc-cc')), findsOneWidget);
      expect(find.byKey(const ValueKey('pick-sbi-sb')), findsNothing);
      expect(find.text('Cash and wallets'), findsNothing, reason: 'an empty group is not shown');
      await tester.enterText(find.byKey(const Key('accountSearch')), '9876');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pick-sbi-sb')), findsOneWidget);
      expect(find.byKey(const ValueKey('pick-hdfc-sb')), findsNothing);
      // Every word must match: bank and digits together.
      await tester.enterText(find.byKey(const Key('accountSearch')), 'hdfc 43');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pick-hdfc-sb')), findsOneWidget);
      expect(find.byKey(const ValueKey('pick-hdfc-cc')), findsNothing);
      await tester.enterText(find.byKey(const Key('accountSearch')), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('No account matches "zzz".'), findsOneWidget);
    });

    testWidgets('6 accounts or fewer: no search field', (tester) async {
      usePhone(tester, logical: const Size(360, 1600));
      await tester.pumpWidget(picker(many.take(6).toList()));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('accountSearch')), findsNothing);
    });

    for (final (b, scale) in [
      (Brightness.light, 1.0),
      (Brightness.dark, 1.0),
      (Brightness.light, 2.0),
      (Brightness.dark, 2.0),
    ]) {
      testWidgets('renders without overflow in ${b.name} at ${scale}x text, rows at least 48 tall', (tester) async {
        usePhone(tester);
        await tester.pumpWidget(picker(many, b: b, scale: scale));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byKey(const ValueKey('pick-hdfc-sb'))).height, greaterThanOrEqualTo(48));
        await tester.drag(find.byType(Scrollable).last, const Offset(0, -2000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets('the account field shows the same identity in ${b.name} at ${scale}x text', (tester) async {
        usePhone(tester);
        await tester.pumpWidget(
          harness(
            screen: Scaffold(
              body: AccountFieldRow(label: 'Account', account: many[2], onTap: () {}),
            ),
            brightness: b,
            textScale: scale,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Salary'), findsOneWidget);
        // The identity is the row's second line, in ink3 (it tells two accounts at one bank apart).
        final id = find.text(accountIdentityLine(many[2])!);
        expect(id, findsOneWidget);
        expect(tester.widget<Text>(id).style?.color, (b == Brightness.dark ? AppColors.dark : AppColors.light).ink3);
        expect(find.bySemanticsLabel('Account, Salary, HDFC Bank, ending 4321. Change'), findsOneWidget);
        expect(tester.getSize(find.byType(AccountFieldRow)).height, greaterThanOrEqualTo(48));
      });
    }
  });

  group('shared limit question', () {
    Account cardOf(String id, String name, {String? bank, String? line}) => Account.fromJson(
      json(
        id: id,
        name: name,
        type: 'credit_card',
        balance: 0,
        institution: bank,
        card: {'network': 'visa', 'creditLimit': 3000000, 'creditLineId': ?line},
      ),
    );

    Future<FakeAccounts> addCard(WidgetTester tester, List<Account> accounts, String name, {double scale = 1, Brightness b = Brightness.light}) async {
      usePhone(tester, logical: const Size(360, 1400));
      final fake = FakeAccounts(accounts);
      await tester.pumpWidget(screen(fake, brightness: b, scale: scale));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add account'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), name);
      await tester.tap(find.text('Credit card').last);
      await tester.pumpAndSettle();
      return fake;
    }

    Future<void> reveal(WidgetTester tester, Finder f) async {
      await tester.scrollUntilVisible(
        f,
        200,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last,
      );
      await tester.pumpAndSettle();
    }

    final hdfc = cardOf('h', 'HDFC Millennia', bank: 'hdfc');
    final axis = cardOf('x', 'Axis Ace', bank: 'axis');
    final unknown = cardOf('u', 'Old card');

    testWidgets('defaults to no, and lists only cards of the same bank (or of no known bank)', (tester) async {
      final fake = await addCard(tester, [hdfc, axis, unknown], 'HDFC Regalia');
      await reveal(tester, find.byKey(const Key('shareSwitch')));
      expect(tester.widget<Switch>(find.descendant(of: find.byKey(const Key('shareSwitch')), matching: find.byType(Switch))).value, isFalse);
      await tester.tap(find.byKey(const Key('shareSwitch')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('share-h')), findsOneWidget);
      expect(find.byKey(const ValueKey('share-u')), findsOneWidget);
      expect(find.byKey(const ValueKey('share-x')), findsNothing, reason: 'another bank');
      await tester.tap(find.byKey(const ValueKey('share-u')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create account'));
      await closeSheet(tester);
      expect(fake.lastCreate!['institution'], 'hdfc');
      expect((fake.lastCreate!['card']! as Map)['shareLimitWith'], 'u');
    });

    testWidgets('hidden when no card of the same bank exists', (tester) async {
      await addCard(tester, [axis], 'HDFC Regalia');
      await reveal(tester, find.widgetWithText(TextField, 'Credit limit'));
      expect(find.byKey(const Key('shareSwitch')), findsNothing);
      expect(find.byKey(const Key('shareChooseBank')), findsNothing);
    });

    testWidgets('with no bank yet, yes lists any card with a hint; picking the bank narrows it', (tester) async {
      await addCard(tester, [hdfc, axis], 'My card');
      await reveal(tester, find.byKey(const Key('shareSwitch')));
      await tester.tap(find.byKey(const Key('shareSwitch')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('share-h')), findsOneWidget);
      expect(find.byKey(const ValueKey('share-x')), findsOneWidget);
      expect(find.text('Pick the bank to see only its cards.'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('bankField')),
        -200,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('bankField')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('bank-axis')));
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const Key('shareSwitch')));
      expect(find.byKey(const ValueKey('share-h')), findsNothing);
      expect(find.text('Pick the bank to see only its cards.'), findsNothing);
    });

    group('editing a card on a shared limit', () {
      Future<FakeAccounts> editFirst(WidgetTester tester, List<Account> accounts) async {
        usePhone(tester, logical: const Size(360, 1400));
        final fake = FakeAccounts(accounts);
        await tester.pumpWidget(screen(fake));
        await tester.pumpAndSettle();
        await tester.tap(find.text(accounts.first.name).first);
        await tester.pumpAndSettle();
        expect(find.text('Edit account'), findsOneWidget);
        return fake;
      }

      testWidgets('renaming one of a cross-bank pair keeps the pair (no card sent)', (tester) async {
        final a1 = cardOf('a1', 'HDFC Regalia', bank: 'hdfc', line: 'L');
        final b1 = cardOf('b1', 'Axis Ace', bank: 'axis', line: 'L');
        final fake = await editFirst(tester, [a1, b1]);
        await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Regalia Gold');
        await tester.pump();
        await tester.tap(find.text('Save changes'));
        await closeSheet(tester);
        expect(fake.lastChanges, {'name': 'Regalia Gold'});
      });

      testWidgets('a bank away and back, or an emptied limit, never sends a null limit for the same pair', (tester) async {
        final a1 = cardOf('a1', 'HDFC Regalia', bank: 'hdfc', line: 'L');
        final b1 = cardOf('b1', 'HDFC Millennia', bank: 'hdfc', line: 'L');
        final fake = await editFirst(tester, [a1, b1]);
        Future<void> pick(String id) async {
          await reveal(tester, find.byKey(const Key('bankField')));
          await tester.tap(find.byKey(const Key('bankField')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(Key('bank-$id')));
          await tester.pumpAndSettle();
        }

        await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Regalia Gold');
        await pick('axis');
        await tester.scrollUntilVisible(
          find.byKey(const Key('bankField')),
          -200,
          scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last,
        );
        await tester.pumpAndSettle();
        await pick('hdfc');
        await reveal(tester, find.widgetWithText(TextField, 'Shared credit limit'));
        await tester.enterText(find.widgetWithText(TextField, 'Shared credit limit'), '');
        await tester.pump();
        await tester.tap(find.text('Save changes'));
        await closeSheet(tester);
        // Same pair, same bank, the emptied field keeps the line's saved limit: the card is unchanged, not sent.
        expect(fake.lastChanges, {'name': 'Regalia Gold'});
      });

      testWidgets('leaving the shared limit shows the line limit as its own, not a blank', (tester) async {
        final a1 = cardOf('a1', 'HDFC Regalia', bank: 'hdfc', line: 'L');
        final b1 = cardOf('b1', 'HDFC Millennia', bank: 'hdfc', line: 'L');
        final fake = await editFirst(tester, [a1, b1]);
        await reveal(tester, find.byKey(const Key('shareSwitch')));
        await tester.tap(find.byKey(const Key('shareSwitch')));
        await tester.pumpAndSettle();
        await reveal(tester, find.widgetWithText(TextField, 'Credit limit'));
        expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Credit limit')).controller!.text, '30000');
        await tester.tap(find.text('Save changes'));
        await closeSheet(tester);
        final card = fake.lastChanges!['card']! as Map;
        expect(card['shareLimitWith'], isNull);
        expect(card['creditLimit'], 3000000);
      });
    });

    testWidgets('the bank search also matches hints, every word', (tester) async {
      await addCard(tester, [], 'Card');
      await reveal(tester, find.byKey(const Key('bankField')));
      await tester.tap(find.byKey(const Key('bankField')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('bankSearch')), 'stanchart');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bank-sc')), findsOneWidget);
      expect(find.byKey(const Key('bank-hdfc')), findsNothing);
      await tester.enterText(find.byKey(const Key('bankSearch')), 'bank india');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bank-boi')), findsOneWidget);
      expect(find.byKey(const Key('bank-sbi')), findsOneWidget);
      expect(find.byKey(const Key('bank-hdfc')), findsNothing);
    });

    testWidgets('the bank is guessed from the name until one is picked, and None clears it', (tester) async {
      final fake = await addCard(tester, [], 'ICICI Amazon');
      await reveal(tester, find.byKey(const Key('bankField')));
      expect(find.text('ICICI Bank'), findsOneWidget);
      expect(find.text('Picked from the name. Tap to change'), findsOneWidget);
      await tester.tap(find.byKey(const Key('bankField')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('bankSearch')), 'amaz');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('bank-amazon_pay')));
      await tester.pumpAndSettle();
      expect(find.text('Picked from the name. Tap to change'), findsNothing);
      // Typing on no longer changes a picked bank.
      await tester.scrollUntilVisible(
        find.widgetWithText(TextField, 'Name'),
        -200,
        scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last,
      );
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'HDFC Amazon');
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const Key('bankField')));
      expect(find.text('Amazon Pay'), findsOneWidget);
      await tester.tap(find.byKey(const Key('bankField')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('bank-none')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create account'));
      await closeSheet(tester);
      expect(fake.lastCreate!['institution'], isNull);
    });

    testWidgets('the server refusing two banks shows its sentence at the shared limit', (tester) async {
      final fake = await addCard(tester, [hdfc], 'HDFC Regalia');
      fake.saveError = const ApiException(
        code: 'VALIDATION_ERROR',
        message: 'Cards share a limit only with a card from the same bank.',
        status: 400,
        details: {
          'issues': [
            {'path': 'card.shareLimitWith', 'message': 'Cards share a limit only with a card from the same bank.'},
          ],
        },
      );
      await reveal(tester, find.byKey(const Key('shareSwitch')));
      await tester.tap(find.byKey(const Key('shareSwitch')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const Key('shareError')));
      expect(find.text('Cards share a limit only with a card from the same bank.'), findsOneWidget);
    });

    testWidgets('an unknown bank id from the server shows under the Bank field', (tester) async {
      final fake = await addCard(tester, [], 'HDFC Regalia');
      fake.saveError = const ApiException(
        code: 'VALIDATION_ERROR',
        message: 'Invalid',
        status: 400,
        details: {
          'issues': [
            {'path': ['institution'], 'message': 'Pick a bank from the list.'},
          ],
        },
      );
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const Key('bankField')));
      expect(find.text('Pick a bank from the list.'), findsOneWidget);
    });

    for (final (b, scale) in [
      (Brightness.light, 1.0),
      (Brightness.dark, 1.0),
      (Brightness.light, 2.0),
      (Brightness.dark, 2.0),
    ]) {
      testWidgets('the bank and shared limit render in ${b.name} at ${scale}x text', (tester) async {
        await addCard(tester, [hdfc, unknown], 'HDFC Regalia', b: b, scale: scale);
        await reveal(tester, find.byKey(const Key('shareSwitch')));
        await tester.tap(find.byKey(const Key('shareSwitch')));
        await tester.pumpAndSettle();
        await reveal(tester, find.byKey(const ValueKey('share-u')));
        expect(tester.takeException(), isNull);
        // The Bank field is above: scroll back up to it.
        await tester.scrollUntilVisible(
          find.byKey(const Key('bankField')),
          -200,
          scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last,
        );
        await tester.pumpAndSettle();
        expect(tester.getSize(find.byKey(const Key('bankField'))).height, greaterThanOrEqualTo(48));
        await tester.tap(find.byKey(const Key('bankField')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
