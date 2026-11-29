import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/accounts.dart';
import 'package:trace_money/core/api/accounts_api.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/net_worth_api.dart';
import 'package:trace_money/core/money.dart';
import 'package:trace_money/core/net_worth.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/features/accounts/account_style.dart';
import 'package:trace_money/features/accounts/accounts_hero.dart';
import 'package:trace_money/features/accounts/accounts_screen.dart';
import 'package:trace_money/features/home/account_card.dart';
import 'package:trace_money/theme/app_theme.dart';
import 'package:trace_money/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

Map<String, Object?> json({
  String id = 'a1',
  String name = 'HDFC Bank',
  String type = 'bank',
  int balance = 1250000,
  bool archived = false,
  Object? meta = _absent,
  Object? sms = _absent,
  String? color,
}) => {
  '_id': id,
  'name': name,
  'type': type,
  'balance': balance,
  'currency': 'INR',
  'color': ?color,
  if (archived) 'isArchived': true,
  if (meta != _absent) 'creditMeta': meta,
  if (sms != _absent) 'smsLastFour': sms,
};

const _absent = Object();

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
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    Object? body;
    if (requestStream != null) {
      final bytes = await requestStream.expand((b) => b).toList();
      body = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
    }
    requests.add(_Recorded(options, body));
    final r = handler(options);
    return ResponseBody.fromString(jsonEncode(r.body), r.status, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

({int status, Object? body}) ok(Object data, {int status = 200}) => (status: status, body: {'success': true, 'data': data, 'requestId': 'r'});
({int status, Object? body}) fail(int status, String code) =>
    (status: status, body: {'success': false, 'error': {'code': code, 'message': 'm'}, 'requestId': 'r'});

class _NoAuth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => null;
}

/// Serves and records what the screens ask for, without a network.
class FakeAccounts extends AccountsApi {
  FakeAccounts(this.accounts) : super(ReviewApi(auth: _NoAuth()));
  List<ManagedAccount> accounts;
  Object? listError;
  final calls = <String>[];
  Map<String, Object>? lastChanges;

  @override
  Future<List<ManagedAccount>> list() async {
    if (listError != null) throw listError!;
    return accounts;
  }

  @override
  Future<ManagedAccount> create({
    required String name,
    required String type,
    int openingBalance = 0,
    String? color,
    CardDetails? card,
    List<String> smsLastFour = const [],
    String? idempotencyKey,
  }) async {
    calls.add('create:$name:$type:${color ?? '-'}:${card?.toJson() ?? '-'}:$smsLastFour');
    final made = ManagedAccount(id: 'new', name: name, type: type, balance: 0, color: color);
    accounts = [...accounts, made];
    return made;
  }

  @override
  Future<ManagedAccount> update(String id, Map<String, Object> changes, {String? idempotencyKey}) async {
    calls.add('update:$id');
    lastChanges = changes;
    return accounts.firstWhere((a) => a.id == id);
  }

  @override
  Future<void> archive(String id, {String? idempotencyKey}) async => calls.add('archive:$id');

  @override
  Future<ManagedAccount> restore(String id, {String? idempotencyKey}) async {
    calls.add('restore:$id');
    return accounts.firstWhere((a) => a.id == id);
  }
}

/// A save shows a check for half a second before the sheet closes.
Future<void> closeSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

/// Net worth from a server that does not have it (an older server): the hero
/// falls back to the accounts. Pass [worth] for a server that does.
NetWorthApi worthApi({Map<String, Object?>? worth, List<String>? paths}) =>
    NetWorthApi((method, path, {body, idempotencyKey}) async {
      paths?.add(path);
      if (worth == null) throw const ApiException(code: 'HTTP_404', message: '', status: 404);
      return worth;
    });

Widget screen(
  FakeAccounts fake, {
  Brightness brightness = Brightness.light,
  double scale = 1,
  bool asTab = false,
  NetWorthApi? worth,
}) => harness(
  screen: AccountsScreen(asTab: asTab),
  brightness: brightness,
  textScale: scale,
  native: FakeNative(),
  extra: [
    accountsApiProvider.overrideWithValue(fake),
    netWorthApiProvider.overrideWithValue(worth ?? worthApi()),
  ],
);

String _day(int daysAgo) {
  final d = DateTime.now().subtract(Duration(days: daysAgo));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// Thirty days climbing from ₹10,000 to ₹12,000 net, a bank, savings, holdings, a card owed.
Map<String, Object?> worthDoc() => {
  'assets': 1300000,
  'liabilities': 100000,
  'netWorth': 1200000,
  'breakdown': {
    'assets': [
      {'key': 'bank', 'label': 'Bank accounts', 'amount': 700000, 'count': 1},
      {'key': 'savings', 'label': 'Savings', 'amount': 400000, 'count': 1},
      {'key': 'holdings', 'label': 'Investments', 'amount': 150000, 'count': 2},
      {'key': 'manual', 'label': 'Things you own', 'amount': 50000, 'count': 1},
    ],
    'liabilities': [
      {'key': 'cards', 'label': 'Credit cards', 'amount': 100000, 'count': 1},
    ],
  },
  'history': [
    for (var i = 0; i < 30; i++)
      {'date': _day(29 - i), 'assets': 0, 'liabilities': 100000, 'netWorth': 1000000 + (200000 * i / 29).round()},
  ],
  'change': {'amount': 200000, 'percent': 20.0, 'since': _day(29)},
};

/// The tab inside a router that knows where the hero and the loans row go.
Widget routed(FakeAccounts fake, NetWorthApi worth) {
  final router = GoRouter(
    initialLocation: '/accounts',
    routes: [
      GoRoute(path: '/accounts', builder: (_, _) => const AccountsScreen(asTab: true)),
      GoRoute(path: '/plan/net-worth', builder: (_, _) => const Scaffold(body: Text('net worth page'))),
      GoRoute(path: '/plan/loans', builder: (_, _) => const Scaffold(body: Text('loans page'))),
    ],
  );
  return ProviderScope(
    overrides: [
      ...defaultOverrides(FakeNative()),
      accountsApiProvider.overrideWithValue(fake),
      netWorthApiProvider.overrideWithValue(worth),
    ],
    retry: (_, _) => null,
    child: MaterialApp.router(theme: buildTheme(Brightness.light), routerConfig: router),
  );
}

void main() {
  final bank = ManagedAccount.fromJson(json(sms: ['1234'], meta: null));
  final card = ManagedAccount.fromJson(json(
    id: 'c1',
    name: 'Axis Magnus',
    type: 'credit_card',
    balance: -420000,
    meta: {'network': 'visa', 'lastFourDigits': '4242', 'cardholderName': 'A Person', 'creditLimit': 15000000, 'billingCycleDay': 5, 'paymentDueDay': 25, 'apr': 42.0},
    sms: <String>[],
  ));
  final old = ManagedAccount.fromJson(json(id: 'o1', name: 'Old wallet', type: 'wallet', archived: true));

  group('negative net worth', () {
    // Owing more than you own (#196): the hero once printed "-₹4,000" whose hyphen ran into the ₹ at hero tracking.
    Map<String, Object?> owing() => {
      ...worthDoc(),
      'assets': 50000,
      'liabilities': 450000,
      'netWorth': -400000,
      'breakdown': {
        'assets': [
          {'key': 'bank', 'label': 'Bank', 'amount': 50000, 'count': 1},
        ],
        'liabilities': [
          {'key': 'cards', 'label': 'Cards', 'amount': 450000, 'count': 1},
        ],
      },
      'history': [
        for (var i = 0; i < 30; i++)
          {'date': _day(29 - i), 'assets': 0, 'liabilities': 0, 'netWorth': 200000 - 20000 * i},
      ],
      'change': {'amount': -600000, 'percent': -300.0, 'since': _day(29)},
    };

    test('a negative whole figure has a true minus and a narrow no-break space, never a bare hyphen', () {
      expect(formatRupees(-400000), '\u2212\u202F₹4,000');
      expect(formatRupees(400000), '₹4,000');
    });

    for (final (b, scale) in variants) {
      testWidgets('the hero reads and fits when you owe more than you own (${b.name}, ${scale}x)', (tester) async {
        usePhone(tester);
        final w = NetWorth.fromJson(owing());
        await tester.pumpWidget(
          harness(
            brightness: b,
            textScale: scale,
            screen: Scaffold(
              body: SingleChildScrollView(
                child: AccountsHero(
                  net: w.netWorth,
                  parts: splitFromWorth(w),
                  hidden: false,
                  worth: w,
                  range: NetWorthRange.values.first,
                  onRange: (_) {},
                  onTap: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('\u2212\u202F₹4,000'), findsOneWidget);
        expect(find.textContaining('-₹'), findsNothing);
      });
    }
  });

  group('accounts API', () {
    late _Adapter adapter;
    late AccountsApi api;
    AccountsApi make(({int status, Object? body}) Function(RequestOptions) h) {
      adapter = _Adapter(h);
      return AccountsApi(ReviewApi(auth: FixedAuth('https://money.example.com', 'etk_test'), dio: Dio()..httpClientAdapter = adapter));
    }

    test('list asks for archived accounts too and parses what the server sent', () async {
      api = make((o) => ok([json(), json(id: 'o1', archived: true, color: '#34C759')]));
      final all = await api.list();
      expect(adapter.requests.single.options.uri.toString(), 'https://money.example.com/api/integrations/accounts?includeArchived=1');
      expect(all.map((a) => (a.id, a.isArchived)), [('a1', false), ('o1', true)]);
      expect(all.first.cardKnown, isFalse, reason: 'an older server sends no card details');
      expect(all.first.smsKnown, isFalse);
      expect(all.last.color, '#34C759');
    });

    test('card details and SMS digits are known when the server sends them', () {
      expect(card.cardKnown, isTrue);
      expect(card.card!.network, 'visa');
      expect(card.card!.creditLimit, 15000000);
      expect(bank.smsKnown, isTrue);
      expect(bank.smsLastFour, ['1234']);
    });

    test('create sends the name, type and details with an Idempotency-Key', () async {
      api = make((o) => ok(json(id: 'n1'), status: 201));
      await api.create(
        name: 'Axis',
        type: 'credit_card',
        color: '#007AFF',
        card: const CardDetails(network: 'visa', lastFourDigits: '4242', creditLimit: 5000000),
        idempotencyKey: 'mob-abc',
      );
      final r = adapter.requests.single;
      expect(r.options.method, 'POST');
      expect(r.options.headers['Idempotency-Key'], 'mob-abc');
      expect(r.body, {
        'name': 'Axis',
        'type': 'credit_card',
        'balance': 0,
        'color': '#007AFF',
        'creditMeta': {'creditLimit': 5000000, 'network': 'visa', 'lastFourDigits': '4242'},
      });
    });

    test('update sends only what changed, and never a balance', () async {
      api = make((o) => ok(json()));
      await api.update('a1', {'name': 'Renamed'});
      final r = adapter.requests.single;
      expect(r.options.method, 'PATCH');
      expect(r.options.uri.path, '/api/integrations/accounts/a1');
      expect(r.body, {'name': 'Renamed'});
      expect(r.options.headers['Idempotency-Key'], startsWith('mob-'));
    });

    test('archive is a DELETE and restore patches isArchived false', () async {
      api = make((o) => ok({'id': 'a1', 'archived': true}));
      await api.archive('a1');
      expect(adapter.requests.single.options.method, 'DELETE');
      api = make((o) => ok(json()));
      await api.restore('a1');
      expect(adapter.requests.single.body, {'isArchived': false});
    });

    test('a server without the route is a 404 ApiException', () async {
      api = make((o) => fail(404, 'NOT_FOUND'));
      expect(api.list(), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'NOT_FOUND')));
    });

    test('a changed card is sent whole, keeping the fields the form has no box for', () {
      final c = CardDetails.fromJson({'creditLimit': 100, 'apr': 42.5, 'minPaymentPct': 5, 'network': 'visa'});
      expect(c.toJson(), {'creditLimit': 100, 'apr': 42.5, 'minPaymentPct': 5, 'network': 'visa'});
    });
  });

  group('colours', () {
    test('our swatches and web hex colours resolve, anything else falls back', () {
      expect(accountColorOf('#34c759'), isNotNull);
      expect(accountColorOf('#123456'), const Color.fromARGB(255, 0x12, 0x34, 0x56));
      expect(accountColorOf('var(--violet)'), isNull);
      expect(accountColorOf(null), isNull);
      expect(accountColorName('#007AFF'), 'Blue');
    });
  });

  group('Accounts screen', () {
    testWidgets('lists active accounts with balances and archived ones apart', (tester) async {
      usePhone(tester, logical: const Size(360, 2200));
      await tester.pumpWidget(screen(FakeAccounts([bank, card, old])));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byType(AccountCard), matching: find.text('HDFC Bank')), findsOneWidget);
      expect(find.text('What you own'), findsOneWidget);
      expect(find.text('What you owe'), findsOneWidget);
      expect(find.text('₹12,500.00'), findsNWidgets(2), reason: 'the row and the card in front');
      expect(find.text('₹4,200.00'), findsOneWidget, reason: 'the card row reads what is owed as a plain amount');
      expect(find.text('Credit card ending 4242'), findsOneWidget);
      expect(find.text('Net worth'), findsOneWidget);
      expect(find.text('₹8,300'), findsOneWidget, reason: 'no net worth route: the figure is the accounts, the card counted as owed');
      expect(find.text('From your accounts'), findsOneWidget);
      expect(find.text('Cash and bank'), findsOneWidget);
      expect(find.text('₹12,500'), findsOneWidget);
      expect(find.text('Owed'), findsOneWidget);
      expect(find.text('₹4,200'), findsOneWidget);
      expect(find.text('Archived accounts'), findsOneWidget);
      expect(find.text('Old wallet'), findsNothing, reason: 'archived accounts are folded away');
      await tester.tap(find.text('Archived accounts'));
      await tester.pumpAndSettle();
      expect(find.text('Old wallet'), findsOneWidget);
    });

    testWidgets('net worth from the server: figure, change in words, range switch, split with amounts', (tester) async {
      usePhone(tester, logical: const Size(360, 2200));
      final paths = <String>[];
      await tester.pumpWidget(screen(FakeAccounts([bank, card]), asTab: true, worth: worthApi(worth: worthDoc(), paths: paths)));
      await tester.pumpAndSettle();
      expect(find.text('₹12,000'), findsOneWidget);
      expect(find.text('Up ₹2,000 (20%) in 90 days'), findsOneWidget);
      for (final label in ['Cash and bank', 'Savings', 'Investments', 'Other assets', 'Owed']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('₹7,000'), findsOneWidget);
      expect(find.text('₹1,000'), findsOneWidget, reason: 'owed');
      expect(paths.last, contains('range=90d'));
      await tester.tap(find.text('1Y'));
      await tester.pumpAndSettle();
      expect(paths.last, contains('range=1y'));
      expect(find.text('Up ₹2,000 (20%) in a year'), findsOneWidget);
    });

    testWidgets('Hide balance blanks the hero, the legend and the rows', (tester) async {
      usePhone(tester, logical: const Size(360, 2200));
      await tester.pumpWidget(screen(FakeAccounts([bank, card]), worth: worthApi(worth: worthDoc())));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(tester.element(find.byType(AccountsScreen)));
      container.read(balanceHiddenProvider.notifier).toggle();
      await tester.pumpAndSettle();
      expect(find.text('₹12,000'), findsNothing);
      expect(find.text('₹12,500.00'), findsNothing);
      expect(find.textContaining('••••'), findsWidgets);
    });

    testWidgets('as a tab: no back button, the hero opens Net worth and the loans row opens Loans', (tester) async {
      usePhone(tester, logical: const Size(360, 2200));
      await tester.pumpWidget(routed(FakeAccounts([bank, card]), worthApi(worth: worthDoc())));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Back'), findsNothing);
      await tester.tap(find.text('₹12,000'));
      await tester.pumpAndSettle();
      expect(find.text('net worth page'), findsOneWidget);
      GoRouter.of(tester.element(find.text('net worth page'))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lent and borrowed'));
      await tester.pumpAndSettle();
      expect(find.text('loans page'), findsOneWidget);
    });

    testWidgets('Add a card or loan opens the sheet on a credit card', (tester) async {
      usePhone(tester, logical: const Size(360, 2200));
      final fake = FakeAccounts([bank]);
      await tester.pumpWidget(screen(fake));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add a card or loan'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Axis');
      await tester.pump();
      await tester.tap(find.text('Create account'));
      await closeSheet(tester);
      expect(fake.calls.single, startsWith('create:Axis:credit_card:'));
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
      await tester.pumpWidget(screen(FakeAccounts([bank, card, old]), asTab: true, worth: worthApi(worth: worthDoc())));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final hero = tester.getRect(find.byType(AccountsHero));
      final own = tester.getRect(find.text('What you own'));
      expect(own.left, greaterThan(hero.right), reason: 'the lists sit to the right of the hero');
    });

    test('the split from accounts and from the server', () {
      expect(splitFromAccounts([bank, card]).map((p) => (p.kind, p.amount)), [(SplitKind.cash, 1250000), (SplitKind.owed, 420000)]);
      final w = NetWorth.fromJson(worthDoc());
      expect(splitFromWorth(w).map((p) => (p.kind, p.amount)), [
        (SplitKind.cash, 700000),
        (SplitKind.savings, 400000),
        (SplitKind.investments, 150000),
        (SplitKind.other, 50000),
        (SplitKind.owed, 100000),
      ]);
    });

    testWidgets('swiping to the card shows its limit and due day', (tester) async {
      usePhone(tester, logical: const Size(360, 1400));
      await tester.pumpWidget(screen(FakeAccounts([bank, card])));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byType(PageView));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(PageView), const Offset(-250, 0));
      await tester.pumpAndSettle();
      expect(find.text('Axis Magnus'), findsNWidgets(2), reason: 'the row and the detail');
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

    testWidgets('an old server says to update it, never crashes', (tester) async {
      usePhone(tester);
      final fake = FakeAccounts([])..listError = const ApiException(code: 'NOT_FOUND', message: '', status: 404);
      await tester.pumpWidget(screen(fake));
      await tester.pumpAndSettle();
      expect(find.textContaining('Update the server'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('another failure shows its own message and Try again', (tester) async {
      usePhone(tester);
      final fake = FakeAccounts([])..listError = const ApiException(code: 'NETWORK', message: '');
      await tester.pumpWidget(screen(fake));
      await tester.pumpAndSettle();
      expect(find.textContaining("Couldn't reach the server"), findsOneWidget);
      fake
        ..listError = null
        ..accounts = [bank];
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountCard), findsOneWidget);
    });

    for (final (brightness, scale) in variants) {
      testWidgets('fits at ${scale}x text in ${brightness.name}', (tester) async {
        usePhone(tester);
        await tester.pumpWidget(screen(FakeAccounts([bank, card, old]), brightness: brightness, scale: scale, asTab: true, worth: worthApi(worth: worthDoc())));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('account sheet', () {
    Future<FakeAccounts> open(WidgetTester tester, List<ManagedAccount> accounts, {double scale = 1, Brightness b = Brightness.light}) async {
      usePhone(tester, logical: const Size(360, 1400));
      final fake = FakeAccounts(accounts);
      await tester.pumpWidget(screen(fake, brightness: b, scale: scale));
      await tester.pumpAndSettle();
      return fake;
    }

    testWidgets('add: Create waits for a name, then creates a bank account', (tester) async {
      final fake = await open(tester, []);
      await tester.tap(find.byTooltip('Add account'));
      await tester.pumpAndSettle();
      expect(find.text('New account'), findsWidgets, reason: 'the sheet title, and the placeholder name on the preview card');
      FilledButton save() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Create account'));
      expect(save().onPressed, isNull);
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Federal Bank');
      await tester.pump();
      expect(save().onPressed, isNotNull);
      await tester.tap(find.text('Create account'));
      await closeSheet(tester);
      expect(fake.calls, ['create:Federal Bank:bank:-:-:[]']);
      expect(find.widgetWithText(FilledButton, 'Create account'), findsNothing, reason: 'sheet closed');
    });

    testWidgets('add a credit card: network, last digits and limit go in the card details', (tester) async {
      final fake = await open(tester, []);
      await tester.tap(find.byTooltip('Add account'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Axis Magnus');
      await tester.tap(find.text('Credit card'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Visa'));
      await tester.tap(find.text('Visa'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Last 4 digits'), '4242');
      await tester.enterText(find.widgetWithText(TextField, 'Credit limit'), '150000');
      await tester.enterText(find.widgetWithText(TextField, 'Bill day'), '5');
      await tester.enterText(find.widgetWithText(TextField, 'Due day'), '25');
      await tester.pump();
      await tester.tap(find.text('Create account'));
      await closeSheet(tester);
      expect(fake.calls.single, startsWith('create:Axis Magnus:credit_card:-:'));
      expect(fake.calls.single, contains('creditLimit: 15000000'));
      expect(fake.calls.single, contains('lastFourDigits: 4242'));
      expect(fake.calls.single, contains('network: visa'));
      expect(fake.calls.single, contains('billingCycleDay: 5'));
    });

    testWidgets('a bad day of the month is explained and nothing is sent', (tester) async {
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

    testWidgets('picking a colour tints the preview card; a network pill is chosen', (tester) async {
      await open(tester, []);
      await tester.tap(find.byTooltip('Add account'));
      await tester.pumpAndSettle();
      expect(tester.widget<AccountCard>(find.byType(AccountCard)).tint, isNull, reason: 'no colour picked yet');
      await tester.ensureVisible(find.bySemanticsLabel('Red'));
      await tester.tap(find.bySemanticsLabel('Red'));
      await tester.pumpAndSettle();
      expect(tester.widget<AccountCard>(find.byType(AccountCard)).tint, RowColors.red);
    });

    testWidgets('editing shows only the account type, and says it is fixed', (tester) async {
      await open(tester, [bank]);
      await tester.tap(find.descendant(of: find.byType(AccountCard), matching: find.text('HDFC Bank')));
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
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'HDFC Salary');
      await tester.pump();
      await tester.tap(find.text('Save changes'));
      await closeSheet(tester);
      expect(fake.calls, ['update:a1']);
      expect(fake.lastChanges, {'name': 'HDFC Salary'});
    });

    testWidgets('edit: Save stays off until something changes, and the balance is not editable', (tester) async {
      await open(tester, [bank]);
      await tester.tap(find.byType(AccountCard).first);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save changes')).onPressed, isNull);
      expect(find.textContaining('only through transactions'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Balance'), findsNothing);
    });

    testWidgets('edit a card: only the changed field moves, the rest of the card is sent along', (tester) async {
      final fake = await open(tester, [card]);
      await tester.tap(find.byType(AccountCard).first);
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Credit limit'), '200000');
      await tester.pump();
      await tester.tap(find.text('Save changes'));
      await closeSheet(tester);
      final sent = fake.lastChanges!['creditMeta']! as Map<String, Object>;
      expect(sent['creditLimit'], 20000000);
      expect(sent['apr'], 42.0, reason: 'a field the form has no box for must not be wiped');
      expect(sent['network'], 'visa');
      expect(fake.lastChanges!.keys, ['creditMeta']);
    });

    testWidgets('a card from an older server cannot have its details edited, name still can', (tester) async {
      final unknown = ManagedAccount.fromJson(json(id: 'c2', name: 'Old card', type: 'credit_card'));
      final fake = await open(tester, [unknown]);
      await tester.tap(find.byType(AccountCard).first);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'Credit limit'), findsNothing);
      expect(find.textContaining('until the server is updated'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Renamed card');
      await tester.pump();
      await tester.tap(find.text('Save changes'));
      await closeSheet(tester);
      expect(fake.lastChanges, {'name': 'Renamed card'});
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
      await tester.tap(find.widgetWithText(TextButton, 'Archive').last, warnIfMissed: false);
      await closeSheet(tester);
      expect(fake.calls, ['archive:a1']);
    });

    testWidgets('an archived account can be restored, not edited', (tester) async {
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
      testWidgets('the card form fits at ${scale}x text in ${brightness.name}', (tester) async {
        final fake = FakeAccounts([card]);
        usePhone(tester);
        await tester.pumpWidget(screen(fake, brightness: brightness, scale: scale));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byType(AccountCard).first);
        await tester.pumpAndSettle();
        await tester.tap(find.byType(AccountCard).first);
        await tester.pumpAndSettle();
        expect(find.text('Edit account'), findsOneWidget);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.drag(find.byType(Scrollable).last, const Offset(0, -2000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
