import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/shared/app_shell.dart' show NewEntryButton;
import 'package:trace_money/app.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/currencies_api.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/rewards_api.dart' show RewardKind;
import 'package:trace_money/core/api/transactions_api.dart';
import 'package:trace_money/core/api/txn_extras_api.dart' show SplitLine;
import 'package:trace_money/core/currencies.dart';
import 'package:trace_money/core/money.dart';
import 'package:trace_money/core/prefs.dart';
import 'package:trace_money/features/credit_cards/reward_labels.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/activity/activity_screen.dart';
import 'package:trace_money/features/activity/add_transaction_sheet.dart';
import 'package:trace_money/features/activity/edit_transaction_sheet.dart';
import 'package:trace_money/features/activity/ledger_detail_sheet.dart';
import 'package:trace_money/features/activity/ledger_row.dart';
import 'package:trace_money/features/settings/settings_screen.dart';
import 'package:trace_money/shared/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.handler);
  final ({int status, Object? body}) Function(RequestOptions o) handler;
  final seen = <({RequestOptions options, Object? body})>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    Object? body;
    if (requestStream != null) {
      final bytes = await requestStream.expand((b) => b).toList();
      body = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
    }
    seen.add((options: options, body: body));
    final r = handler(options);
    return ResponseBody.fromString(jsonEncode(r.body), r.status, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

({int status, Object? body}) ok(Object data, {int status = 200}) =>
    (status: status, body: {'success': true, 'data': data, 'requestId': 'r'});

class _Auth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => null;
}

class _FakeTx extends TransactionsApi {
  _FakeTx() : super(ReviewApi(auth: _Auth()));
  final created = <Map<String, Object?>>[];
  ApiException? failNext;

  @override
  Future<String> create({
    required String accountId,
    required String type,
    int? amount,
    int? originalAmount,
    String? originalCurrency,
    double? rate,
    required String category,
    required DateTime date,
    String? description,
    List<String>? tags,
    List<SplitLine>? splits,
    String? idempotencyKey,
  }) async {
    final f = failNext;
    if (f != null) {
      failNext = null;
      throw f;
    }
    created.add({
      'type': type,
      'amount': amount,
      'originalAmount': originalAmount,
      'originalCurrency': originalCurrency,
      'rate': rate,
      'category': category,
    });
    return 'new1';
  }
}

class _ConfirmApi extends ReviewApi {
  _ConfirmApi() : super(auth: _Auth());
  @override
  Future<void> confirm(String transactionId, {String? idempotencyKey}) async {}
}

CurrencyTable table({
  bool canChangeBase = false,
  Map<String, double>? rates,
  bool stale = false,
  DateTime? rateDate,
  String base = 'INR',
  bool flags = false,
}) => CurrencyTable.fromJson({
  'base': base,
  'canChangeBase': canChangeBase,
  'currencies': [
    {'code': 'INR', 'name': 'Indian Rupee', 'exponent': 2, if (flags) 'supportedAsBase': true},
    {'code': 'USD', 'name': 'US Dollar', 'exponent': 2, if (flags) 'supportedAsBase': true},
    {'code': 'EUR', 'name': 'Euro', 'exponent': 2, if (flags) 'supportedAsBase': true},
    {'code': 'JPY', 'name': 'Japanese Yen', 'exponent': 0, if (flags) 'supportedAsBase': false},
    {'code': 'KWD', 'name': 'Kuwaiti Dinar', 'exponent': 3, if (flags) 'supportedAsBase': false},
  ],
  'rates': rates ?? {'USD': 83.3333, 'EUR': 90.1, 'JPY': 0.55, 'KWD': 270.5},
  'rateDate': (rateDate ?? DateTime.utc(2026, 10, 24)).toIso8601String(),
  'stale': stale,
});

Map<String, dynamic> foreignJson({String type = 'expense'}) => {
  '_id': 'f1',
  'account': 'acc1',
  'type': type,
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
};

LedgerTransaction foreignTxn({String type = 'expense'}) => LedgerTransaction.fromJson(foreignJson(type: type));

Future<void> closeSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}


/// The Transactions tab with the shell's round New entry button over it, as the app shows it.
Widget withNewEntry(Widget screen) =>
    Stack(children: [screen, const Positioned(right: 16, bottom: 24, child: NewEntryButton())]);

void main() {
  tearDown(() => useBaseCurrency('INR'));

  group('money in other currencies', () {
    test('formats minor units by the currency digits', () {
      expect(formatMinor(125050, 'USD'), r'$1,250.50');
      expect(formatMinor(1500, 'JPY'), '¥1,500');
      expect(formatMinor(2505, 'KWD'), 'KWD 2.505');
      expect(formatMinor(-2500, 'EUR'), '-€25.00');
      expect(formatMinor(5, 'USD'), r'$0.05');
      expect(formatMinor(125050, 'INR'), '₹1,250.50', reason: 'rupees keep the Indian grouping');
      expect(formatMinor(12345678, 'INR'), '₹1,23,456.78');
      expect(formatSignedMinor(1250, 'USD', isCredit: false), r'−$12.50');
    });

    test('server exponent wins over the built-in table', () {
      expect(formatMinor(1500, 'XYZ', exponent: 0), 'XYZ 1,500');
      expect(currencyExponent('jpy'), 0);
      expect(currencyExponent('KWD'), 3);
      expect(currencyExponent('USD'), 2);
    });

    test('parses typed amounts: yen has no decimals, dinar three', () {
      expect(parseToMinor('1,250.5', 2), 125050);
      expect(parseToMinor('12.50', 2), 1250);
      expect(parseToMinor('12.505', 2), isNull, reason: 'too many decimals for cents');
      expect(parseToMinor('1500', 0), 1500);
      expect(parseToMinor('1500.5', 0), isNull);
      expect(parseToMinor('2.505', 3), 2505);
      expect(parseToMinor('2.5', 3), 2500);
      expect(parseToMinor('0', 2), isNull);
      expect(parseToMinor('', 2), isNull);
      expect(parseToMinor('abc', 2), isNull);
      expect(parseToMinor('-5', 2), isNull);
      expect(parseToMinor('1e5', 2), isNull);
    });

    test('minorToInput round trips', () {
      expect(minorToInput(1250, 2), '12.50');
      expect(minorToInput(1200, 2), '12');
      expect(minorToInput(1500, 0), '1500');
      expect(minorToInput(2505, 3), '2.505');
      for (final (m, e) in [(1250, 2), (1500, 0), (2505, 3), (5, 2)]) {
        expect(parseToMinor(minorToInput(m, e), e), m);
      }
    });

    test('the preview converts half up and refuses a bad rate', () {
      expect(convertToPaise(originalMinor: 1250, exponent: 2, rate: 83.3333), 104167);
      expect(convertToPaise(originalMinor: 1500, exponent: 0, rate: 0.55), 82500);
      expect(convertToPaise(originalMinor: 1250, exponent: 2, rate: null), isNull);
      expect(convertToPaise(originalMinor: 1250, exponent: 2, rate: 0), isNull);
      expect(convertToPaise(originalMinor: 1250, exponent: 2, rate: double.nan), isNull);
      expect(convertToPaise(originalMinor: 0, exponent: 2, rate: 83), isNull);
    });

    test('a base currency other than INR changes every plain amount', () {
      expect(formatPaise(125050), '₹1,250.50');
      useBaseCurrency('usd');
      expect(baseCurrencyCode, 'USD');
      expect(formatPaise(125050), r'$1,250.50');
      expect(formatRupees(125050), r'$1,250');
      expect(spokenPaise(125050), '1,250.50 USD');
      expect(formatMinor(125050, 'INR'), '₹1,250.50', reason: 'a rupee original keeps its own sign');
      useBaseCurrency('INR');
      expect(formatPaise(125050), '₹1,250.50');
    });

    test('digit grouping and the spoken word follow the base currency', () {
      addTearDown(() => useBaseCurrency('INR'));
      expect(baseCurrencyWord(), 'rupees');
      expect(groupWhole(123456), '1,23,456');
      expect(groupTypedAmount('123456.5'), '1,23,456.5');
      expect(groupTypedAmount('999'), '999');
      expect(groupTypedAmount('99.'), '99.');
      useBaseCurrency('USD');
      expect(baseCurrencyWord(), 'USD');
      expect(groupWhole(123456), '123,456');
      expect(groupTypedAmount('123456.5'), '123,456.5');
      expect(groupTypedAmount('1234'), '1,234');
      expect(groupTypedAmount('12345678'), '12,345,678');
      expect(groupTypedAmount('999'), '999');
      expect(groupTypedAmount(''), '');
    });

    test('reward labels follow the base currency too', () {
      addTearDown(() => useBaseCurrency('INR'));
      expect(pointsLabel(123456), '1,23,456 points');
      expect(rateWords(RewardKind.points, 4), '4 points per ₹100');
      useBaseCurrency('USD');
      expect(pointsLabel(123456), '123,456 points');
      expect(rateWords(RewardKind.points, 4), r'4 points per $100');
    });

    test('a sentence with the base sign is read out in words', () {
      expect(speakBaseSign('Up ₹2,000 (20%) in 90 days'), 'Up rupees 2,000 (20%) in 90 days');
      expect(speakBaseSign('No change since the start'), 'No change since the start');
      useBaseCurrency('USD');
      expect(speakBaseSign(r'Up $2,000 (20%) in 90 days'), 'Up USD 2,000 (20%) in 90 days');
      expect(speakBaseSign('Up ₹2,000'), 'Up ₹2,000', reason: 'a rupee figure is not the base sign any more');
    });

    test('the keypad allows as many decimals as the currency has', () {
      String type(String keys, int d) => keys.split('').fold('', (a, k) => applyKeypad(a, k, decimals: d));
      expect(type('12.505', 2), '12.50');
      expect(type('12.505', 3), '12.505');
      expect(type('1500.5', 0), '15005', reason: 'no decimal point for yen');
      expect(type('.5', 2), '0.5');
    });
  });

  group('currency models', () {
    test('a table is read, bad rates are dropped, an empty one is not an error', () {
      final t = CurrencyTable.fromJson({
        'base': 'inr',
        'canChangeBase': true,
        'currencies': [
          {'code': 'usd', 'name': 'US Dollar', 'exponent': 2},
          {'name': 'broken'},
        ],
        'rates': {'USD': 83.5, 'EUR': -1, 'GBP': 'x', 'JPY': 0},
        'rateDate': null,
        'stale': false,
      });
      expect(t.base, 'INR');
      expect(t.canChangeBase, isTrue);
      expect(t.currencies.single.code, 'USD');
      expect(t.rates, {'USD': 83.5});
      expect(t.rateOf('usd'), 83.5);
      expect(t.rateOf('EUR'), isNull);
      expect(t.rateDate, isNull);
      final empty = CurrencyTable.fromJson({'base': 'INR', 'canChangeBase': false, 'currencies': [], 'rates': {}, 'rateDate': null});
      expect(empty.hasRates, isFalse);
    });

    test('a ledger row keeps the original amount, a plain one has none', () {
      final f = foreignTxn();
      expect(f.isForeign, isTrue);
      expect(f.originalAmount, 1250);
      expect(f.originalCurrency, 'USD');
      expect(f.rate, 83.3333);
      expect(f.rateSource, 'provider');
      final plain = LedgerTransaction.fromJson({
        '_id': 'p',
        'account': 'a',
        'type': 'expense',
        'amount': 100,
        'date': DateTime.utc(2026).toIso8601String(),
      });
      expect(plain.isForeign, isFalse);
      expect(plain.originalAmount, isNull);
    });

    test('the service error code inside details is kept, with plain words for a missing rate', () {
      final e = ApiException.fromEnvelope({
        'success': false,
        'error': {
          'code': 'VALIDATION_ERROR',
          'message': 'No exchange rate is available for USD. Send rate.',
          'details': {'errorCode': 'RATE_UNAVAILABLE'},
        },
        'requestId': 'r',
      }, 400);
      expect(e.errorCode, 'RATE_UNAVAILABLE');
      expect(e.userMessage, contains('Type the rate yourself'));
      final band = ApiException.fromEnvelope({
        'success': false,
        'error': {'code': 'VALIDATION_ERROR', 'message': 'x', 'details': {'errorCode': 'RATE_OUT_OF_BAND'}},
      }, 400);
      expect(band.userMessage, contains("today's rate"));
      final other = ApiException.fromEnvelope({
        'success': false,
        'error': {'code': 'VALIDATION_ERROR', 'message': 'Currency mismatch'},
      }, 400);
      expect(other.errorCode, isNull);
      expect(other.userMessage, 'Currency mismatch');
    });
  });

  group('requests', () {
    late _Adapter adapter;
    TransactionsApi make(({int status, Object? body}) Function(RequestOptions) h) {
      adapter = _Adapter(h);
      return TransactionsApi(
        ReviewApi(
          auth: FixedAuth('https://money.example.com', 'etk_test'),
          dio: Dio()..httpClientAdapter = adapter,
          idempotencyKeys: () => 'auto-key',
        ),
      );
    }

    test('a foreign spend sends the original and never an amount', () async {
      final api = make((o) => ok({'id': 'x'}, status: 201));
      await api.create(
        accountId: 'a',
        type: 'expense',
        originalAmount: 1250,
        originalCurrency: 'usd',
        rate: 83.25,
        category: 'food',
        date: DateTime.utc(2026, 10, 20),
        idempotencyKey: 'k1',
      );
      final body = adapter.seen.single.body as Map;
      expect(body['originalAmount'], 1250);
      expect(body['originalCurrency'], 'USD');
      expect(body['rate'], 83.25);
      expect(body.containsKey('amount'), isFalse);
      expect(body.containsKey('currency'), isFalse);
    });

    test('without a typed rate none is sent, and a plain spend sends no original fields', () async {
      final api = make((o) => ok({'id': 'x'}, status: 201));
      await api.create(
        accountId: 'a',
        type: 'expense',
        originalAmount: 1500,
        originalCurrency: 'JPY',
        category: 'food',
        date: DateTime.utc(2026),
      );
      expect((adapter.seen.single.body as Map).containsKey('rate'), isFalse);
      await api.create(accountId: 'a', type: 'expense', amount: 100, category: 'food', date: DateTime.utc(2026));
      final plain = adapter.seen.last.body as Map;
      expect(plain['amount'], 100);
      for (final k in ['originalAmount', 'originalCurrency', 'rate', 'currency']) {
        expect(plain.containsKey(k), isFalse, reason: k);
      }
    });

    test('both forms at once, half a pair, or a rate on a plain spend never leave the phone', () async {
      final api = make((o) => ok({'id': 'x'}, status: 201));
      final d = DateTime.utc(2026);
      expect(() => api.create(accountId: 'a', type: 'expense', amount: 1, originalAmount: 1, originalCurrency: 'USD', category: 'f', date: d), throwsArgumentError);
      expect(() => api.create(accountId: 'a', type: 'expense', originalAmount: 1, category: 'f', date: d), throwsArgumentError);
      expect(() => api.create(accountId: 'a', type: 'expense', originalCurrency: 'USD', category: 'f', date: d), throwsArgumentError);
      expect(() => api.create(accountId: 'a', type: 'expense', amount: 1, rate: 80, category: 'f', date: d), throwsArgumentError);
      expect(() => api.create(accountId: 'a', type: 'expense', category: 'f', date: d), throwsArgumentError);
      expect(() => api.create(accountId: 'a', type: 'expense', originalAmount: 100, originalCurrency: 'USD', rate: 0, category: 'f', date: d), throwsArgumentError);
      expect(adapter.seen, isEmpty);
    });

    test('currencies reads the table, and setBase sends the code with a key', () async {
      final review = ReviewApi(
        auth: FixedAuth('https://money.example.com', 'etk_test'),
        dio: Dio()
          ..httpClientAdapter = (adapter = _Adapter(
            (o) => o.method == 'GET'
                ? ok({'base': 'INR', 'canChangeBase': true, 'currencies': [], 'rates': {}, 'rateDate': null, 'stale': false})
                : ok({'base': 'USD'}),
          )),
        idempotencyKeys: () => 'auto-key',
      );
      final api = CurrenciesApi(review);
      expect((await api.get()).canChangeBase, isTrue);
      await api.setBase('usd', idempotencyKey: 'base-1');
      final r = adapter.seen.last;
      expect(r.options.method, 'PATCH');
      expect(r.options.uri.path, '/api/integrations/currencies');
      expect(r.options.headers['Idempotency-Key'], 'base-1');
      expect(r.body, {'base': 'USD'});
    });

    test('an older server (404) is single-currency, any other failure is an error', () async {
      ProviderContainer container(int status) => ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(() => Session(true)),
          currenciesApiProvider.overrideWithValue(
            CurrenciesApi(
              ReviewApi(
                auth: FixedAuth('https://money.example.com', 'etk_test'),
                dio: Dio()
                  ..httpClientAdapter = _Adapter(
                    (o) => (
                      status: status,
                      body: {
                        'success': false,
                        'error': {'code': status == 404 ? 'API_NOT_FOUND' : 'INTERNAL_ERROR', 'message': 'x'},
                      },
                    ),
                  ),
              ),
            ),
          ),
        ],
      );
      final old = container(404);
      addTearDown(old.dispose);
      expect(await old.read(currenciesProvider.future), isNull);
      expect(old.read(baseCurrencyProvider), 'INR');
      final broken = container(500);
      addTearDown(broken.dispose);
      await expectLater(broken.read(currenciesProvider.future), throwsA(isA<ApiException>()));
    });

    test('a loaded table sets the base currency and remembers it for the next launch', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(() => Session(true)),
          prefsProvider.overrideWithValue(prefs),
          currenciesApiProvider.overrideWithValue(
            CurrenciesApi(
              ReviewApi(
                auth: FixedAuth('https://money.example.com', 'etk_test'),
                dio: Dio()
                  ..httpClientAdapter = _Adapter(
                    (o) => ok({'base': 'USD', 'canChangeBase': false, 'currencies': [], 'rates': {}, 'rateDate': null, 'stale': false}),
                  ),
              ),
            ),
          ),
        ],
      );
      addTearDown(c.dispose);
      c.listen(currenciesProvider, (_, _) {});
      await c.read(currenciesProvider.future);
      expect(baseCurrencyCode, 'USD');
      expect(prefs.getString(baseCurrencyPrefKey), 'USD');
      useBaseCurrency('INR');
      restoreBaseCurrency(prefs);
      expect(baseCurrencyCode, 'USD', reason: 'the next launch starts right');
      forgetBaseCurrency(prefs);
      expect(baseCurrencyCode, 'INR');
      expect(prefs.getString(baseCurrencyPrefKey), isNull);
    });
  });

  group('add form', () {
    late _FakeTx tx;

    Future<void> openAdd(
      WidgetTester tester, {
      CurrencyTable? t,
      Brightness brightness = Brightness.light,
      double textScale = 1,
      bool oldServer = false,
    }) async {
      usePhone(tester, logical: const Size(400, 1000));
      tx = _FakeTx();
      await tester.pumpWidget(
        harness(
          screen: withNewEntry(const ActivityScreen()),
          brightness: brightness,
          textScale: textScale,
          native: FakeNative(),
          defaultCurrencies: false,
          extra: [
            transactionsApiProvider.overrideWithValue(tx),
            reviewApiProvider.overrideWithValue(_ConfirmApi()),
            currenciesProvider.overrideWith((ref) async => oldServer ? null : (t ?? table())),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('New entry'));
      await tester.pumpAndSettle();
    }

    Finder cat(String name) => find.descendant(of: find.byType(AddTransactionSheet), matching: find.text(name));

    Future<void> typeAmount(WidgetTester tester, String keys) async {
      for (final d in keys.split('')) {
        await tester.tap(find.descendant(of: find.byType(AmountKeypad), matching: find.text(d)));
        await tester.pump();
      }
    }

    Future<void> pickCurrency(WidgetTester tester, String code) async {
      await tester.tap(find.byKey(const Key('currencyChip')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('currency-$code')));
      await tester.pumpAndSettle();
    }

    testWidgets('the base currency is the default and a plain spend is sent as before', (tester) async {
      await openAdd(tester);
      expect(find.byKey(const Key('currencyChip')), findsOneWidget);
      expect(find.text('₹ INR'), findsOneWidget);
      expect(find.byKey(const Key('rateChip')), findsNothing);
      await typeAmount(tester, '125');
      await tester.tap(cat('Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await closeSheet(tester);
      expect(tx.created.single['amount'], 12500);
      expect(tx.created.single['originalAmount'], isNull);
      expect(tx.created.single['originalCurrency'], isNull);
    });

    testWidgets('dollars: the figure shows the sign, the base amount follows live, the original is sent', (tester) async {
      await openAdd(tester);
      await pickCurrency(tester, 'USD');
      expect(find.text(r'$ USD'), findsOneWidget);
      await typeAmount(tester, '12.5');
      expect(find.text(r'$12.5'), findsOneWidget, reason: 'the hero uses the dollar sign');
      expect(find.text('≈ ₹1,041.67'), findsOneWidget);
      expect(find.text('1 USD = ₹83.33'), findsOneWidget);
      expect(find.byKey(const Key('rateChip')), findsOneWidget);
      await tester.tap(cat('Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await closeSheet(tester);
      expect(tx.created.single, {
        'type': 'expense',
        'amount': null,
        'originalAmount': 1250,
        'originalCurrency': 'USD',
        'rate': null,
        'category': 'food',
      });
      expect(find.text(r'Added $12.50'), findsOneWidget, reason: 'the toast says what was paid');
    });

    testWidgets('yen has no decimal point and sends whole units', (tester) async {
      await openAdd(tester);
      await pickCurrency(tester, 'JPY');
      await typeAmount(tester, '1500.5');
      expect(find.text('¥15005'), findsOneWidget, reason: 'the point does nothing for yen');
      await tester.tap(cat('Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await closeSheet(tester);
      expect(tx.created.single['originalAmount'], 15005);
      expect(tx.created.single['originalCurrency'], 'JPY');
    });

    testWidgets('dinar takes three decimals', (tester) async {
      await openAdd(tester);
      await pickCurrency(tester, 'KWD');
      await typeAmount(tester, '2.5059');
      expect(find.text('KWD 2.505'), findsOneWidget, reason: 'a fourth decimal is refused');
      await tester.tap(cat('Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await closeSheet(tester);
      expect(tx.created.single['originalAmount'], 2505);
    });

    testWidgets('switching to yen drops decimals already typed', (tester) async {
      await openAdd(tester);
      await pickCurrency(tester, 'USD');
      await typeAmount(tester, '12.5');
      await pickCurrency(tester, 'JPY');
      expect(find.text('¥12'), findsOneWidget);
    });

    testWidgets('with no rate at all the form says so and waits for a typed one', (tester) async {
      await openAdd(tester, t: table(rates: {}));
      await pickCurrency(tester, 'USD');
      await typeAmount(tester, '10');
      await tester.tap(cat('Food'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No rate for USD right now'), findsOneWidget);
      expect(find.textContaining('≈'), findsNothing);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add expense')).onPressed, isNull);

      await tester.tap(find.byKey(const Key('rateChip')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('rateField')), '83.25');
      await tester.pump();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('≈ ₹832.50'), findsOneWidget);
      expect(find.text('1 USD = ₹83.25 · your rate'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await closeSheet(tester);
      expect(tx.created.single['rate'], 83.25);
      expect(tx.created.single['originalAmount'], 1000);
    });

    testWidgets("your own rate replaces today's, and Use today's rate takes it back", (tester) async {
      await openAdd(tester);
      await pickCurrency(tester, 'USD');
      await typeAmount(tester, '10');
      await tester.tap(find.byKey(const Key('rateChip')));
      await tester.pumpAndSettle();
      expect(find.textContaining("Today's rate is 1 USD = ₹83.33"), findsOneWidget);
      await tester.enterText(find.byKey(const Key('rateField')), 'abc');
      await tester.pump();
      expect(find.text('Enter a rate like 83.25'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('rateField')), '84');
      await tester.pump();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('≈ ₹840.00'), findsOneWidget);
      expect(find.text('Your rate'), findsOneWidget);

      await tester.tap(find.byKey(const Key('rateChip')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('useServerRate')));
      await tester.pumpAndSettle();
      expect(find.text('≈ ₹833.33'), findsOneWidget);
      expect(find.text('Rate'), findsOneWidget);
    });

    testWidgets('an old rate says when it is from', (tester) async {
      await openAdd(tester, t: table(stale: true, rateDate: DateTime.utc(2026, 10, 20, 8)));
      await pickCurrency(tester, 'USD');
      await typeAmount(tester, '10');
      expect(find.text('1 USD = ₹83.33 · rate from 20 Oct'), findsOneWidget);
    });

    testWidgets('a failed save keeps everything and says why a rate is refused', (tester) async {
      await openAdd(tester);
      await pickCurrency(tester, 'USD');
      await typeAmount(tester, '10');
      await tester.tap(cat('Food'));
      await tester.pumpAndSettle();
      tx.failNext = const ApiException(
        code: 'VALIDATION_ERROR',
        message: 'No exchange rate is available for USD. Send rate.',
        status: 400,
        details: {'errorCode': 'RATE_UNAVAILABLE'},
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await closeSheet(tester);
      expect(find.textContaining('Type the rate yourself'), findsOneWidget);
      expect(find.text(r'$10'), findsOneWidget);
      expect(tx.created, isEmpty);
    });

    testWidgets('a currency picker lists the base first and searches by name', (tester) async {
      await openAdd(tester);
      await tester.tap(find.byKey(const Key('currencyChip')));
      await tester.pumpAndSettle();
      expect(find.text('Your currency'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'yen');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('currency-JPY')), findsOneWidget);
      expect(find.byKey(const ValueKey('currency-USD')), findsNothing);
      await tester.enterText(find.byType(TextField).last, 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('No currency matches that.'), findsOneWidget);
    });

    testWidgets('a transfer has no currency chip', (tester) async {
      await openAdd(tester);
      await pickCurrency(tester, 'USD');
      await tester.tap(cat('Moved'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('currencyChip')), findsNothing);
      await tester.tap(cat('Spent'));
      await tester.pumpAndSettle();
      expect(find.text('₹ INR'), findsOneWidget, reason: 'back on the base currency');
    });

    testWidgets('an older server has no currency chip and nothing else changes', (tester) async {
      await openAdd(tester, oldServer: true);
      expect(find.byKey(const Key('currencyChip')), findsNothing);
      await typeAmount(tester, '125');
      await tester.tap(cat('Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await closeSheet(tester);
      expect(tx.created.single['amount'], 12500);
    });

    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('a foreign spend fits in ${b.name} at ${scale}x text', (tester) async {
          await openAdd(tester, brightness: b, textScale: scale);
          await pickCurrency(tester, 'USD');
          await typeAmount(tester, '1250.55');
          expect(tester.takeException(), isNull);
          expect(find.byKey(const Key('rateNote')), findsOneWidget);
        });
      }
    }
  });

  group('ledger', () {
    testWidgets('a row shows what was paid with the converted amount under it', (tester) async {
      final handle = tester.ensureSemantics();
      usePhone(tester);
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: LedgerRow(txn: foreignTxn(), accountName: 'HDFC')),
          brightness: Brightness.light,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(r'−$12.50'), findsOneWidget);
      expect(find.text('≈ ₹1,041.67'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Debit, 12.50 USD, about 1,041 rupees 67 paise, Sushi Bar')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a credit in another currency is signed plus', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(screen: Scaffold(body: LedgerRow(txn: foreignTxn(type: 'income'))), brightness: Brightness.light),
      );
      await tester.pumpAndSettle();
      expect(find.text(r'+$12.50'), findsOneWidget);
    });

    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('the detail sheet shows both amounts, the rate and where it came from in ${b.name} at ${scale}x text', (tester) async {
          usePhone(tester, logical: const Size(360, 1100));
          await tester.pumpWidget(
            harness(
              screen: Scaffold(body: LedgerDetailSheet(txn: foreignTxn())),
              brightness: b,
              textScale: scale,
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text(r'−$12.50'), findsOneWidget);
          expect(find.textContaining('≈ ₹1,041.67'), findsOneWidget);
          expect(find.text('Paid in'), findsOneWidget);
          expect(find.text('USD · \$12.50'), findsOneWidget);
          expect(find.text('Converted'), findsOneWidget);
          expect(find.text('1 USD = ₹83.33'), findsOneWidget);
          expect(find.text('Server rate, 20 Oct'), findsOneWidget);
        });
      }
    }

    testWidgets('a typed rate is called yours', (tester) async {
      usePhone(tester, logical: const Size(360, 1100));
      final json = foreignJson()
        ..['rateSource'] = 'client'
        ..['rateDate'] = null;
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: LedgerDetailSheet(txn: LedgerTransaction.fromJson(json))),
          brightness: Brightness.light,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Your rate'), findsOneWidget);
    });

    testWidgets('a plain row looks exactly as before', (tester) async {
      usePhone(tester, logical: const Size(360, 1100));
      final plain = LedgerTransaction.fromJson({...foreignJson()..removeWhere((k, _) => k.startsWith('original') || k.startsWith('rate'))});
      await tester.pumpWidget(
        harness(screen: Scaffold(body: LedgerDetailSheet(txn: plain)), brightness: Brightness.light),
      );
      await tester.pumpAndSettle();
      expect(find.text('Paid in'), findsNothing);
      expect(find.text('Rate'), findsNothing);
      expect(find.text('−₹1,041.67'), findsWidgets);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('the edit form draws the original as the fixed amount at ${scale}x text', (tester) async {
        usePhone(tester, logical: const Size(400, 1000));
        await tester.pumpWidget(
          harness(
            screen: Scaffold(body: EditTransactionSheet(txn: foreignTxn())),
            brightness: Brightness.light,
            textScale: scale,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(r'$12.50'), findsOneWidget);
        expect(find.textContaining('≈ ₹1,041.67'), findsOneWidget);
        // The tag field sits above the note, so at large text the note is a scroll away.
        await tester.dragUntilVisible(
          find.textContaining("The amount, currency, rate, type and account can't be changed here"),
          find.byType(Scrollable).first,
          const Offset(0, -200),
        );
        expect(find.textContaining("The amount, currency, rate, type and account can't be changed here"), findsOneWidget);
      });
    }
  });

  group('settings', () {
    Future<void> openSettings(WidgetTester tester, CurrencyTable? t, {CurrenciesApi? api}) async {
      usePhone(tester, logical: const Size(400, 2400));
      await tester.pumpWidget(
        harness(
          screen: const SettingsScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          defaultCurrencies: false,
          extra: [
            currenciesProvider.overrideWith((ref) async => t),
            if (api != null) currenciesApiProvider.overrideWithValue(api),
          ],
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the currency is read-only text once money is stored', (tester) async {
      await openSettings(tester, table());
      expect(find.text('Currency'), findsOneWidget);
      expect(find.text('INR'), findsOneWidget);
      expect(find.text('Fixed once you have money in the app'), findsOneWidget);
    });

    testWidgets('an older server has no currency row', (tester) async {
      await openSettings(tester, null);
      expect(find.text('Currency'), findsNothing);
    });

    testWidgets('a fresh account can pick its currency', (tester) async {
      final adapter = _Adapter((o) => ok({'base': 'USD'}));
      final api = CurrenciesApi(
        ReviewApi(
          auth: FixedAuth('https://money.example.com', 'etk_test'),
          dio: Dio()..httpClientAdapter = adapter,
          idempotencyKeys: () => 'auto-key',
        ),
      );
      await openSettings(tester, table(canChangeBase: true), api: api);
      expect(find.text('Totals are counted in this currency'), findsOneWidget);
      await tester.tap(find.text('Currency'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('currency-USD')));
      await tester.pumpAndSettle();
      final r = adapter.seen.single;
      expect(r.options.method, 'PATCH');
      expect(r.body, {'base': 'USD'});
      expect(find.text('Currency set to USD'), findsOneWidget);
    });
  });
  group('a base currency that plain amounts cannot be kept in', () {
    test('the server flag decides, the digits when an older server sends none', () {
      final withFlags = table(flags: true);
      expect(withFlags.option('JPY')!.supportedAsBase, isFalse);
      expect(withFlags.option('USD')!.supportedAsBase, isTrue);
      final plain = table();
      expect(plain.option('JPY')!.supportedAsBase, isFalse, reason: 'no flag: zero digits');
      expect(plain.option('KWD')!.supportedAsBase, isFalse, reason: 'no flag: three digits');
      expect(plain.option('EUR')!.supportedAsBase, isTrue);
      expect(plain.baseChoices.map((c) => c.code), ['INR', 'USD', 'EUR']);
      expect(table(base: 'JPY').baseSupported, isFalse);
      expect(table(base: 'KWD', flags: true).baseSupported, isFalse);
      expect(table(base: 'USD').baseSupported, isTrue);
    });

    Future<void> openSettings(WidgetTester tester, CurrencyTable t) async {
      usePhone(tester, logical: const Size(400, 2400));
      await tester.pumpWidget(
        harness(
          screen: const SettingsScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          defaultCurrencies: false,
          extra: [currenciesProvider.overrideWith((ref) async => t)],
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the base picker leaves out yen and dinar', (tester) async {
      await openSettings(tester, table(canChangeBase: true, flags: true));
      await tester.tap(find.text('Currency'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('currency-USD')), findsOneWidget);
      expect(find.byKey(const ValueKey('currency-EUR')), findsOneWidget);
      expect(find.byKey(const ValueKey('currency-JPY')), findsNothing);
      expect(find.byKey(const ValueKey('currency-KWD')), findsNothing);
    });

    testWidgets('a yen base reads as text with a note, no picker', (tester) async {
      await openSettings(tester, table(base: 'JPY', canChangeBase: true, flags: true));
      expect(find.text('JPY'), findsOneWidget);
      expect(find.text('Not supported for amounts from the app yet'), findsOneWidget);
      await tester.tap(find.text('Currency'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('currency-USD')), findsNothing, reason: 'no picker opens');
    });

    for (final base in ['JPY', 'KWD']) {
      testWidgets('with $base as the base the add form saves nothing and says why', (tester) async {
        usePhone(tester, logical: const Size(400, 1000));
        final tx = _FakeTx();
        await tester.pumpWidget(
          harness(
            screen: withNewEntry(const ActivityScreen()),
            brightness: Brightness.light,
            native: FakeNative(),
            defaultCurrencies: false,
            extra: [
              transactionsApiProvider.overrideWithValue(tx),
              reviewApiProvider.overrideWithValue(_ConfirmApi()),
              currenciesProvider.overrideWith((ref) async => table(base: base, flags: true)),
            ],
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('New entry'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('baseBlocked')), findsOneWidget);
        expect(find.textContaining('cannot be used for amounts from the app yet'), findsOneWidget);
        expect(find.byKey(const Key('currencyChip')), findsNothing, reason: 'no foreign spend into this base either');
        for (final d in '125'.split('')) {
          await tester.tap(find.descendant(of: find.byType(AmountKeypad), matching: find.text(d)));
          await tester.pump();
        }
        await tester.tap(find.descendant(of: find.byType(AddTransactionSheet), matching: find.text('Food')));
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add expense')).onPressed, isNull);
        expect(tx.created, isEmpty);
      });
    }
  });

  group('the base currency across the app', () {
    testWidgets('the whole app redraws in the new currency once the base is known', (tester) async {
      usePhone(tester);
      final gate = Completer<void>();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...defaultOverrides(FakeNative(), defaultCurrencies: false),
            sessionProvider.overrideWith(() => Session(true)),
            currenciesProvider.overrideWith((ref) async {
              await gate.future;
              useBaseCurrency('USD');
              return table(base: 'USD');
            }),
          ],
          retry: (_, _) => null,
          child: const ExpenseCompanionApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('₹'), findsWidgets, reason: 'rupees until the server answers');
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('₹'), findsNothing);
      expect(find.textContaining(r'$'), findsWidgets);
    });

    testWidgets('an open add sheet and what was typed in it survive the base arriving', (tester) async {
      usePhone(tester, logical: const Size(400, 1000));
      final gate = Completer<void>();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...defaultOverrides(FakeNative(), defaultCurrencies: false),
            sessionProvider.overrideWith(() => Session(true)),
            transactionsApiProvider.overrideWithValue(_FakeTx()),
            currenciesProvider.overrideWith((ref) async {
              await gate.future;
              useBaseCurrency('USD');
              return table(base: 'USD');
            }),
          ],
          retry: (_, _) => null,
          child: const ExpenseCompanionApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byKey(const Key('tabBar')), matching: find.byTooltip('Transactions')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('newEntry')));
      await tester.pumpAndSettle();
      for (final d in '125'.split('')) {
        await tester.tap(find.descendant(of: find.byType(AmountKeypad), matching: find.text(d)));
        await tester.pump();
      }
      expect(find.text('₹125'), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AddTransactionSheet), findsOneWidget, reason: 'the sheet is still open');
      expect(find.text(r'$125'), findsOneWidget, reason: 'the typed figure is kept and now wears the new sign');
      expect(find.text('₹125'), findsNothing);
    });

    test('nothing is asked before Connect, and Disconnect cannot bring the base back', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final api = _CountingCurrenciesApi(table(base: 'USD'));
      final c = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(() => Session(false)),
          prefsProvider.overrideWithValue(prefs),
          currenciesApiProvider.overrideWithValue(api),
        ],
      );
      addTearDown(c.dispose);
      c.listen(currenciesProvider, (_, _) {});
      expect(await c.read(currenciesProvider.future), isNull, reason: 'not connected');
      expect(api.calls, 0, reason: 'no GET /currencies before Connect');
      expect(baseCurrencyCode, 'INR');

      c.read(sessionProvider.notifier).set(true);
      expect(await c.read(currenciesProvider.future), isNotNull);
      expect(api.calls, 1);
      expect(baseCurrencyCode, 'USD');
      expect(prefs.getString(baseCurrencyPrefKey), 'USD');

      // Disconnect, in the order the Settings screen runs it: session first, then the cached key and the client,
      // then forget the base, then drop the table.
      c.read(sessionProvider.notifier).set(false);
      c.invalidate(authSourceProvider);
      c.invalidate(reviewApiProvider);
      forgetBaseCurrency(prefs);
      c.invalidate(currenciesProvider);
      expect(await c.read(currenciesProvider.future), isNull);
      expect(api.calls, 1, reason: 'the real provider asked nothing after Disconnect');
      expect(baseCurrencyCode, 'INR');
      expect(prefs.getString(baseCurrencyPrefKey), isNull);
    });

    testWidgets('a remembered yen base blocks the form even before the table has loaded', (tester) async {
      usePhone(tester, logical: const Size(400, 1000));
      useBaseCurrency('JPY');
      final tx = _FakeTx();
      await tester.pumpWidget(
        harness(
          screen: withNewEntry(const ActivityScreen()),
          brightness: Brightness.light,
          native: FakeNative(),
          defaultCurrencies: false,
          extra: [
            transactionsApiProvider.overrideWithValue(tx),
            reviewApiProvider.overrideWithValue(_ConfirmApi()),
            // The table never arrives (offline).
            currenciesProvider.overrideWith((ref) => Completer<CurrencyTable?>().future),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('New entry'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('baseBlocked')), findsOneWidget);
      expect(find.textContaining('Your currency (JPY)'), findsOneWidget);
      for (final d in '125'.split('')) {
        await tester.tap(find.descendant(of: find.byType(AmountKeypad), matching: find.text(d)));
        await tester.pump();
      }
      await tester.tap(find.descendant(of: find.byType(AddTransactionSheet), matching: find.text('Food')));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add expense')).onPressed, isNull);
      expect(tx.created, isEmpty);
    });

    test('a fetch still in flight at Disconnect writes nothing back', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final gate = Completer<CurrencyTable>();
      final c = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(() => Session(true)),
          prefsProvider.overrideWithValue(prefs),
          currenciesApiProvider.overrideWithValue(_SlowCurrenciesApi(gate)),
        ],
      );
      addTearDown(c.dispose);
      c.listen(currenciesProvider, (_, _) {});
      final pending = c.read(currenciesProvider.future);
      forgetBaseCurrency(prefs); // Disconnect happens while the table is loading
      gate.complete(table(base: 'USD'));
      expect(await pending, isNull);
      expect(baseCurrencyCode, 'INR');
      expect(prefs.getString(baseCurrencyPrefKey), isNull);
    });

    testWidgets('Disconnect forgets the base currency and the real provider asks nothing more', (tester) async {
      usePhone(tester, logical: const Size(400, 2400));
      SharedPreferences.setMockInitialValues({baseCurrencyPrefKey: 'USD'});
      final prefs = await SharedPreferences.getInstance();
      useBaseCurrency('USD');
      final api = _CountingCurrenciesApi(table(base: 'USD'));
      await tester.pumpWidget(
        harness(
          screen: const SettingsScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          defaultCurrencies: false,
          extra: [
            sessionProvider.overrideWith(() => Session(true)),
            prefsProvider.overrideWithValue(prefs),
            currenciesApiProvider.overrideWithValue(api),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(api.calls, 1, reason: 'asked once while connected');
      await tester.scrollUntilVisible(find.widgetWithText(ListRow, 'Disconnect'), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.widgetWithText(ListRow, 'Disconnect'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: findDialog, matching: find.text('Disconnect')));
      await tester.pumpAndSettle();
      expect(baseCurrencyCode, 'INR');
      expect(prefs.getString(baseCurrencyPrefKey), isNull);
      expect(api.calls, 1, reason: 'no get() after Disconnect, so the old base cannot come back');
    });
  });

  group('amount limits', () {
    test('an amount over the most the server takes is refused', () {
      expect(parseToMinor('99999999999.99', 2), 9999999999999);
      expect(parseToMinor('100000000000.00', 2), 10000000000000, reason: 'exactly the most');
      expect(parseToMinor('100000000000.01', 2), isNull, reason: 'one minor unit over');
      expect(parseToMinor('100000000000.01', 2, capped: false), 10000000000001);
      expect(parseToMinor('10000000000000', 0), 10000000000000);
      expect(parseToMinor('10000000000001', 0), isNull);
      expect(parseToMinor('10000000000001', 0, capped: false), 10000000000001);
    });
  });
}

class _CountingCurrenciesApi extends CurrenciesApi {
  _CountingCurrenciesApi(this.answer) : super(ReviewApi(auth: _Auth()));
  final CurrencyTable answer;
  int calls = 0;
  @override
  Future<CurrencyTable> get() async {
    calls++;
    return answer;
  }
}

class _SlowCurrenciesApi extends CurrenciesApi {
  _SlowCurrenciesApi(this.gate) : super(ReviewApi(auth: _Auth()));
  final Completer<CurrencyTable> gate;
  @override
  Future<CurrencyTable> get() => gate.future;
}
