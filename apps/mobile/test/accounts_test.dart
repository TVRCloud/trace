import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/accounts.dart';
import 'package:trace_money/core/accounts_trend.dart';
import 'package:trace_money/core/api/accounts_api.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/uuid.dart';
import 'package:trace_money/core/money.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/accounts/account_style.dart';
import 'package:trace_money/features/accounts/accounts_hero.dart';
import 'package:trace_money/features/accounts/account_sheet.dart'
    show AccountForm;
import 'package:trace_money/features/accounts/accounts_screen.dart';
import 'package:trace_money/features/home/account_card.dart';
import 'package:trace_money/theme/tokens.dart';
import 'package:flutter/material.dart';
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
    String? id,
  }) async {
    calls.add('create:$name:$type');
    lastCreate = {
      'id': id,
      'openingBalance': openingBalance,
      'color': color,
      'card': card == null ? null : cardToJson(card),
      'matchDigits': matchDigits,
    };
    final made = Account(id: 'new', name: name, type: type, color: color);
    accounts = [...accounts, made];
    return made;
  }

  @override
  Future<Account> update(String id, Map<String, Object?> changes, {int? baseUpdatedAt}) async {
    calls.add('update:$id');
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
    test('a negative whole figure has a true minus and a narrow no-break space, never a bare hyphen', () {
      expect(formatRupees(-400000), '\u2212\u202F₹4,000');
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
          expect(find.text('\u2212\u202F₹4,000'), findsOneWidget);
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
      expect(find.text('What you own'), findsOneWidget);
      expect(find.text('What you owe'), findsOneWidget);
      expect(
        find.text('₹12,500.00'),
        findsNWidgets(2),
        reason: 'the row and the card in front',
      );
      expect(
        find.text('₹4,200.00'),
        findsOneWidget,
        reason: 'the card row reads what is owed as a plain amount',
      );
      expect(find.text('Credit card ending 4242'), findsOneWidget);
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
        find.byIcon(Icons.drag_handle_rounded).first,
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
      await tester.longPress(find.text('Credit card ending 4242'));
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
      final own = tester.getRect(find.text('What you own'));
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
      expect(find.text('₹4,200.00 of ₹1,50,000.00 used'), findsOneWidget);
      expect(find.text('₹1,45,800.00 available'), findsOneWidget);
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
        await tester.ensureVisible(find.text('Same as HDFC Mastercard'));
        expect(find.text('Its own limit'), findsOneWidget);
        expect(find.text('Bill'), findsNothing);
        await tester.tap(find.text('Same as HDFC Mastercard'));
        await tester.pumpAndSettle();
        // Joining a limit shows that limit, and asks about the bill.
        expect(find.widgetWithText(TextField, 'Shared credit limit'), findsOneWidget);
        final limit = tester.widget<TextField>(find.widgetWithText(TextField, 'Shared credit limit'));
        expect(limit.controller!.text, '30000');
        await tester.ensureVisible(find.text('One bill with the other card'));
        await tester.tap(find.text('One bill with the other card'));
        await tester.pumpAndSettle();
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
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -700));
      await tester.pumpAndSettle();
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
        reason: 'no colour picked yet',
      );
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
      expect(fake.lastChanges, {'name': 'HDFC Salary'});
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
      await tester.tap(find.text('Credit card').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Visa'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Credit limit'), '50000');
      await tester.tap(find.text('Same as HDFC Mastercard'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.widgetWithText(TextField, 'Shared credit limit')).controller!.text, '30000');
      await tester.ensureVisible(find.text('Its own limit'));
      await tester.tap(find.text('Its own limit'));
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

    testWidgets('archive asks first, then archives', (tester) async {
      final fake = await open(tester, [bank]);
      await tester.tap(find.byType(AccountCard).first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Archive account'));
      await tester.tap(find.text('Archive account'));
      await tester.pumpAndSettle();
      expect(find.text('Archive HDFC Bank?'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(fake.calls, isEmpty);
      await tester.tap(find.text('Archive account'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(TextButton, 'Archive').last,
        warnIfMissed: false,
      );
      await closeSheet(tester);
      expect(fake.calls, ['archive:a1']);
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
}
