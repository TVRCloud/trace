import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/shared/app_shell.dart' show NewEntryButton;
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/transactions_api.dart';
import 'package:trace_money/core/api/txn_extras_api.dart' show SplitLine;
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/loans/loan_sheets.dart';
import 'package:trace_money/features/activity/txn_sheet_parts.dart';
import 'package:trace_money/features/activity/activity_screen.dart';
import 'package:trace_money/features/activity/add_transaction_sheet.dart';
import 'package:trace_money/features/activity/edit_transaction_sheet.dart';
import 'package:trace_money/features/activity/ledger_detail_sheet.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/shared/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

/// Records every request and answers from a handler.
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

class _NoAuth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => null;
}

/// Stands in for the server: records calls, can be told to fail.
class _FakeTx extends TransactionsApi {
  _FakeTx() : super(ReviewApi(auth: _NoAuth()));
  final created = <Map<String, Object?>>[];
  final updated = <Map<String, Object?>>[];
  final deleted = <String>[];
  final keys = <String?>[];
  ApiException? failNext;

  void _maybeFail() {
    final f = failNext;
    if (f != null) {
      failNext = null;
      throw f;
    }
  }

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
    keys.add(idempotencyKey);
    _maybeFail();
    created.add({
      'accountId': accountId,
      'type': type,
      'amount': amount,
      'originalAmount': ?originalAmount,
      'originalCurrency': ?originalCurrency,
      'rate': ?rate,
      'category': category,
      'description': description,
      if (tags != null && tags.isNotEmpty) 'tags': tags,
      'splits': ?splits,
    });
    return 'new1';
  }

  @override
  Future<void> update(String id, {String? description, String? category, DateTime? date, List<String>? tags, String? idempotencyKey}) async {
    _maybeFail();
    updated.add({'id': id, 'description': description, 'category': category, 'date': date, 'tags': ?tags});
  }

  @override
  Future<void> delete(String id, {String? idempotencyKey}) async {
    keys.add(idempotencyKey);
    _maybeFail();
    deleted.add(id);
  }
}

class _ConfirmApi extends ReviewApi {
  _ConfirmApi(this.confirmed, {this.failConfirm = false}) : super(auth: _NoAuth());
  final List<String> confirmed;
  final bool failConfirm;
  @override
  Future<void> confirm(String transactionId, {String? idempotencyKey}) async {
    if (failConfirm) throw const ApiException(code: 'INTERNAL_ERROR', message: '');
    confirmed.add(transactionId);
  }
}

/// A save shows a check for half a second before the sheet closes.
Future<void> closeSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

LedgerTransaction txnRow(String id) => LedgerTransaction.fromJson(ledgerJson().firstWhere((m) => m['_id'] == id));


/// The Transactions tab with the shell's round New entry button over it, as the app shows it.
Widget withNewEntry(Widget screen) =>
    Stack(children: [screen, const Positioned(right: 16, bottom: 24, child: NewEntryButton())]);

void main() {
  group('TransactionsApi', () {
    late _Adapter adapter;
    late TransactionsApi api;

    TransactionsApi make(({int status, Object? body}) Function(RequestOptions) h) {
      adapter = _Adapter(h);
      final review = ReviewApi(
        auth: FixedAuth('https://money.example.com', 'etk_test'),
        dio: Dio()..httpClientAdapter = adapter,
        idempotencyKeys: () => 'auto-key',
      );
      return TransactionsApi(review);
    }

    test('create posts paise, category, trimmed merchant and a UTC date, with the given key', () async {
      api = make((o) => ok({'id': 'abc123'}, status: 201));
      final id = await api.create(
        accountId: 'acc1',
        type: 'expense',
        amount: 25050,
        category: ' food ',
        description: ' Chai ',
        date: DateTime.utc(2026, 10, 23, 8, 30),
        idempotencyKey: 'mob-1',
      );
      expect(id, 'abc123');
      final r = adapter.seen.single;
      expect(r.options.method, 'POST');
      expect(r.options.uri.path, '/api/integrations/transactions');
      expect(r.options.headers['Idempotency-Key'], 'mob-1');
      expect(r.options.headers['Authorization'], 'Bearer etk_test');
      expect(r.body, {
        'accountId': 'acc1',
        'type': 'expense',
        'amount': 25050,
        'category': 'food',
        'description': 'Chai',
        'date': '2026-10-23T08:30:00.000Z',
      });
    });

    test('create leaves the merchant out when empty, and makes a key when none is given', () async {
      api = make((o) => ok({'id': 'x'}, status: 201));
      await api.create(accountId: 'a', type: 'income', amount: 100, category: 'salary', description: '  ', date: DateTime.utc(2026));
      final r = adapter.seen.single;
      expect((r.body as Map).containsKey('description'), isFalse);
      expect(r.options.headers['Idempotency-Key'], 'auto-key');
    });

    test('create without an id in the answer is a bad response', () async {
      api = make((o) => ok({'nope': 1}, status: 201));
      expect(
        api.create(accountId: 'a', type: 'expense', amount: 1, category: 'x', date: DateTime.utc(2026)),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'BAD_RESPONSE')),
      );
    });

    test('update patches only the fields given', () async {
      api = make((o) => ok({'ok': true}));
      await api.update('t/1', description: ' New ', date: DateTime.utc(2026, 1, 2), idempotencyKey: 'k');
      final r = adapter.seen.single;
      expect(r.options.method, 'PATCH');
      expect(r.options.uri.path, '/api/integrations/transactions/t%2F1');
      expect(r.body, {'description': 'New', 'date': '2026-01-02T00:00:00.000Z'});
    });

    test('delete sends DELETE with a key', () async {
      api = make((o) => ok({'id': 't1', 'deleted': true}));
      await api.delete('t1', idempotencyKey: 'del-1');
      final r = adapter.seen.single;
      expect(r.options.method, 'DELETE');
      expect(r.options.uri.path, '/api/integrations/transactions/t1');
      expect(r.options.headers['Idempotency-Key'], 'del-1');
    });

    test('a server refusal keeps its message', () async {
      api = make(
        (o) => (
          status: 400,
          body: {
            'success': false,
            'error': {'code': 'VALIDATION_ERROR', 'message': 'Linked to a card statement. Use the linked record flow to change it.'},
            'requestId': 'r',
          },
        ),
      );
      await expectLater(
        api.delete('t1'),
        throwsA(isA<ApiException>().having((e) => e.userMessage, 'message', contains('linked record flow'))),
      );
    });
  });

  group('add a transaction', () {
    late _FakeTx tx;
    late List<String> confirmed;

    Future<void> openAdd(WidgetTester tester, {bool failConfirm = false}) async {
      usePhone(tester, logical: const Size(400, 1000));
      tx = _FakeTx();
      confirmed = [];
      await tester.pumpWidget(
        harness(
          screen: withNewEntry(const ActivityScreen()),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            transactionsApiProvider.overrideWithValue(tx),
            reviewApiProvider.overrideWithValue(_ConfirmApi(confirmed, failConfirm: failConfirm)),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('New entry'));
      await tester.pumpAndSettle();
    }

    // A category tile in the sheet (the Activity list behind it can show the same word).
    Finder cat(String name) => find.descendant(of: find.byType(AddTransactionSheet), matching: find.text(name));

    Future<void> typeAmount(WidgetTester tester, String digits) async {
      for (final d in digits.split('')) {
        await tester.tap(find.descendant(of: find.byType(AmountKeypad), matching: find.text(d)));
        await tester.pump();
      }
    }

    testWidgets('Activity has an add button; amount, category and the first account are sent in paise', (tester) async {
      await openAdd(tester);
      expect(find.text('New entry'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add expense')).onPressed, isNull, reason: 'nothing typed yet');

      await typeAmount(tester, '125');
      await tester.tap(cat('Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await closeSheet(tester);

      expect(tx.created, [
        {'accountId': 'acc1', 'type': 'expense', 'amount': 12500, 'category': 'food', 'description': ''},
      ]);
      expect(confirmed, ['new1'], reason: 'values the person typed are marked reviewed');
      expect(find.text('New entry'), findsNothing, reason: 'sheet closed');
      expect(find.text('Added ₹125.00'), findsOneWidget);
    });

    testWidgets('a credit uses the income categories', (tester) async {
      await openAdd(tester);
      await tester.tap(find.descendant(of: find.byType(KindSwitch), matching: find.text('Received')));
      await tester.pumpAndSettle();
      expect(cat('Salary'), findsOneWidget);
      expect(cat('Food'), findsNothing);
      await typeAmount(tester, '5000');
      await tester.tap(cat('Salary'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add income'));
      await closeSheet(tester);
      expect(tx.created.single['type'], 'income');
      expect(tx.created.single['amount'], 500000);
    });

    testWidgets('a failed save keeps the form filled and says why; the retry reuses the same key', (tester) async {
      await openAdd(tester);
      await typeAmount(tester, '40');
      await tester.tap(cat('Transport'));
      await tester.pumpAndSettle();
      tx.failNext = const ApiException(code: 'NETWORK', message: '');
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await closeSheet(tester);

      expect(find.text("Couldn't reach the server. Check your connection."), findsOneWidget);
      expect(find.text('New entry'), findsOneWidget, reason: 'sheet stays open');
      expect(find.text('₹40'), findsOneWidget, reason: 'amount still there');
      expect(tx.created, isEmpty);

      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await closeSheet(tester);
      expect(tx.created.single['amount'], 4000);
      expect(tx.keys.length, 2);
      expect(tx.keys.first, tx.keys.last, reason: 'same values, same key: applied once');
    });

    testWidgets('changing a value after a failure uses a new key', (tester) async {
      await openAdd(tester);
      await typeAmount(tester, '40');
      await tester.tap(cat('Transport'));
      await tester.pumpAndSettle();
      tx.failNext = const ApiException(code: 'TIMEOUT', message: '');
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await closeSheet(tester);
      await typeAmount(tester, '5');
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await closeSheet(tester);
      expect(tx.keys.first, isNot(tx.keys.last));
      expect(tx.created.single['amount'], 40500, reason: '40 then 5 makes 405 rupees');
    });

    testWidgets('if marking it reviewed fails, the transaction is still added', (tester) async {
      await openAdd(tester, failConfirm: true);
      await typeAmount(tester, '10');
      await tester.tap(cat('Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await closeSheet(tester);
      expect(tx.created, hasLength(1));
      expect(find.text('New entry'), findsNothing);
      expect(find.text('Added ₹10.00'), findsOneWidget);
    });

    testWidgets('a custom category can be typed when none of the tiles fit', (tester) async {
      await openAdd(tester);
      await typeAmount(tester, '60');
      await tester.ensureVisible(cat('Custom'));
      await tester.pumpAndSettle();
      await tester.tap(cat('Custom'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Type a category'), 'Pets');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await closeSheet(tester);
      expect(tx.created.single['category'], 'Pets');
    });

    testWidgets('a save shows a check before the sheet closes', (tester) async {
      await openAdd(tester);
      await typeAmount(tester, '10');
      await tester.tap(cat('Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.byIcon(LucideIcons.check), findsOneWidget, reason: 'done state');
      expect(find.byType(AddTransactionSheet), findsOneWidget, reason: 'still open for a moment');
      await closeSheet(tester);
      expect(find.byType(AddTransactionSheet), findsNothing);
    });

    testWidgets('with animations removed the sheet closes without waiting', (tester) async {
      tx = _FakeTx();
      confirmed = [];
      usePhone(tester, logical: const Size(360, 1000));
      await tester.pumpWidget(
        harness(
          screen: withNewEntry(const ActivityScreen()),
          brightness: Brightness.light,
          disableAnimations: true,
          native: FakeNative(),
          extra: [transactionsApiProvider.overrideWithValue(tx), reviewApiProvider.overrideWithValue(_ConfirmApi(confirmed))],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('New entry'));
      await tester.pumpAndSettle();
      await typeAmount(tester, '10');
      await tester.tap(cat('Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await tester.pumpAndSettle();
      expect(find.byType(AddTransactionSheet), findsNothing);
      expect(tx.created, hasLength(1));
    });

    testWidgets('Lent hands over to the loan form instead of writing a transaction', (tester) async {
      await openAdd(tester);
      expect(find.text('New entry'), findsWidgets);
      await tester.tap(find.descendant(of: find.byType(KindSwitch), matching: find.text('Lent')));
      await tester.pumpAndSettle();
      expect(find.byType(AmountKeypad), findsNothing);
      expect(find.text('Lent money comes back'), findsOneWidget);
      await tester.tap(find.byKey(const Key('continueToLoan')));
      await tester.pumpAndSettle();
      expect(find.byType(AddTransactionSheet), findsNothing);
      expect(find.byType(LoanFormSheet), findsOneWidget);
      expect(tx.created, isEmpty);
    });

    testWidgets('going back from Lent finds the form as it was', (tester) async {
      await openAdd(tester);
      await typeAmount(tester, '75');
      await tester.tap(cat('Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(KindSwitch), matching: find.text('Lent')));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(KindSwitch), matching: find.text('Spent')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add expense'));
      await closeSheet(tester);
      expect(tx.created.single['amount'], 7500);
      expect(tx.created.single['category'], 'food');
    });

    testWidgets('the shell\'s New entry button opens the same form over Overview', (tester) async {
      usePhone(tester, logical: const Size(400, 1000));
      await tester.pumpWidget(
        harness(
          screen: withNewEntry(const HomeScreen()),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [transactionsApiProvider.overrideWithValue(_FakeTx())],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('New entry'));
      await tester.pumpAndSettle();
      expect(find.byType(AddTransactionSheet), findsOneWidget);
      expect(find.byType(AmountKeypad), findsOneWidget);
    });
  });

  group('edit and delete from the detail sheet', () {
    late _FakeTx tx;

    Future<void> openRow(WidgetTester tester, String name) async {
      usePhone(tester, logical: const Size(400, 1000));
      tx = _FakeTx();
      await tester.pumpWidget(
        harness(
          screen: const ActivityScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [transactionsApiProvider.overrideWithValue(tx)],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
    }

    testWidgets('the detail sheet offers Edit and Delete, and no longer sends people to the web app', (tester) async {
      await openRow(tester, 'Eva Novak');
      expect(find.widgetWithText(ListRow, 'Edit'), findsOneWidget);
      expect(find.widgetWithText(ListRow, 'Delete'), findsOneWidget);
      expect(find.textContaining('web app'), findsNothing);
    });

    testWidgets('editing sends only what changed and closes with a toast', (tester) async {
      await openRow(tester, 'Eva Novak');
      await tester.tap(find.widgetWithText(ListRow, 'Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Edit transaction'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save')).onPressed, isNull, reason: 'no change yet');

      await tester.enterText(find.widgetWithText(TextField, 'Eva Novak'), 'Eva N.');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await closeSheet(tester);

      expect(tx.updated, [
        {'id': 'l1', 'description': 'Eva N.', 'category': null, 'date': null},
      ]);
      expect(find.text('Edit transaction'), findsNothing);
      expect(find.text('Transaction'), findsNothing, reason: 'detail sheet closed too');
      expect(find.text('Saved'), findsOneWidget);
    });

    testWidgets('the edit form says amount, type and account are fixed', (tester) async {
      await openRow(tester, 'Eva Novak');
      await tester.tap(find.widgetWithText(ListRow, 'Edit'));
      await tester.pumpAndSettle();
      expect(find.textContaining("can't be changed here"), findsOneWidget);
      expect(find.byIcon(LucideIcons.lock), findsOneWidget, reason: 'the amount, type and account are drawn as fixed');
      expect(find.byKey(const Key('amountDisplay')), findsNothing, reason: 'the amount cannot be tapped to edit');
    });

    testWidgets('a failed edit keeps the sheet and says why', (tester) async {
      await openRow(tester, 'Eva Novak');
      await tester.tap(find.widgetWithText(ListRow, 'Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Eva Novak'), 'Eva N.');
      await tester.pump();
      tx.failNext = const ApiException(code: 'VALIDATION_ERROR', message: 'Linked to a card statement.', status: 400);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await closeSheet(tester);
      expect(find.text('Linked to a card statement.'), findsOneWidget);
      expect(find.text('Edit transaction'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Eva N.'), findsOneWidget, reason: 'what was typed is kept');
    });

    testWidgets('delete asks first, then deletes and says so', (tester) async {
      await openRow(tester, 'Eva Novak');
      await tester.tap(find.widgetWithText(ListRow, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this transaction?'), findsOneWidget);
      expect(tx.deleted, isEmpty, reason: 'nothing happens before the confirmation');

      await tester.tap(find.descendant(of: findDialog, matching: find.text('Delete')));
      await tester.pumpAndSettle();
      expect(tx.deleted, ['l1']);
      expect(find.text('Deleted'), findsOneWidget);
    });

    testWidgets('cancelling the confirmation deletes nothing', (tester) async {
      await openRow(tester, 'Eva Novak');
      await tester.tap(find.widgetWithText(ListRow, 'Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(tx.deleted, isEmpty);
    });

    testWidgets('a refused delete shows the server\'s reason and keeps the sheet', (tester) async {
      await openRow(tester, 'Eva Novak');
      await tester.tap(find.widgetWithText(ListRow, 'Delete'));
      await tester.pumpAndSettle();
      tx.failNext = const ApiException(code: 'VALIDATION_ERROR', message: 'Linked to a card statement.', status: 400);
      await tester.tap(find.descendant(of: findDialog, matching: find.text('Delete')));
      await tester.pumpAndSettle();
      expect(find.text('Linked to a card statement.'), findsOneWidget);
      expect(find.widgetWithText(ListRow, 'Delete'), findsOneWidget);
    });

    testWidgets('a transfer can be edited and deleted', (tester) async {
      usePhone(tester, logical: const Size(400, 1000));
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: LedgerDetailSheet(txn: txnRow('l4'))),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [transactionsApiProvider.overrideWithValue(_FakeTx())],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListRow, 'Edit'), findsOneWidget, reason: 'the server edits a transfer through /transfers');
      expect(find.widgetWithText(ListRow, 'Delete'), findsOneWidget);
    });
  });

  group('layout', () {
    final sheets = <String, Widget Function()>{
      'add sheet': () => const AddTransactionSheet(),
      'edit sheet': () => EditTransactionSheet(txn: txnRow('l3')),
      'detail sheet': () => LedgerDetailSheet(txn: txnRow('l3')),
    };
    for (final MapEntry(key: name, value: build) in sheets.entries) {
      for (final brightness in Brightness.values) {
        for (final scale in [1.0, 2.0]) {
          testWidgets('$name fits at ${scale}x text in ${brightness.name}', (tester) async {
            usePhone(tester);
            await tester.pumpWidget(
              harness(
                screen: Scaffold(body: build()),
                brightness: brightness,
                textScale: scale,
                native: FakeNative(),
                extra: [transactionsApiProvider.overrideWithValue(_FakeTx())],
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final scrollables = find.byType(Scrollable);
            if (scrollables.evaluate().isNotEmpty) {
              await tester.drag(scrollables.first, const Offset(0, -3000));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
            }
          });
        }
      }
    }
  });
}
