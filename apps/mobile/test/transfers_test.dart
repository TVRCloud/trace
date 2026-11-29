import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/transfers_api.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/features/accounts/wallet.dart';
import 'package:trace_money/core/api/accounts_api.dart';
import 'package:trace_money/features/activity/txn_sheet_parts.dart';
import 'package:trace_money/features/activity/add_transaction_sheet.dart';
import 'package:trace_money/features/activity/ledger_detail_sheet.dart';
import 'package:trace_money/features/activity/ledger_row.dart';
import 'package:trace_money/shared/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.handler);
  final ({int status, Object? body}) Function(RequestOptions o) handler;
  final seen = <({RequestOptions options, Object? body})>[];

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
    seen.add((options: options, body: body));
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

({int status, Object? body}) ok(Object data, {int status = 200}) =>
    (status: status, body: {'success': true, 'data': data, 'requestId': 'r'});
({int status, Object? body}) serverError(
  int status,
  String code,
  String message,
) => (
  status: status,
  body: {
    'success': false,
    'error': {'code': code, 'message': message},
    'requestId': 'r',
  },
);

Map<String, Object?> transferJson({
  String id = 't1',
  String from = 'acc1',
  String to = 'acc2',
  int amount = 250000,
  String? description,
}) => {
  'id': id,
  'type': 'transfer',
  'amount': amount,
  'currency': 'INR',
  'fromAccountId': from,
  'toAccountId': to,
  'date': '2026-10-24T05:00:00.000Z',
  'note': null,
  'description': description,
};

class _NoAuth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => null;
}

/// Stands in for the server: records calls, can be told to fail.
class _FakeTransfers extends TransfersApi {
  _FakeTransfers() : super(ReviewApi(auth: _NoAuth()));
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
  Future<Transfer> create({
    required String fromAccountId,
    required String toAccountId,
    required int amount,
    required DateTime date,
    String? description,
    String? idempotencyKey,
  }) async {
    keys.add(idempotencyKey);
    _maybeFail();
    created.add({
      'from': fromAccountId,
      'to': toAccountId,
      'amount': amount,
      'description': description,
    });
    return Transfer(
      id: 'new1',
      fromAccountId: fromAccountId,
      toAccountId: toAccountId,
      amount: amount,
      date: date,
    );
  }

  @override
  Future<Transfer> update(
    String id, {
    String? fromAccountId,
    String? toAccountId,
    int? amount,
    DateTime? date,
    String? description,
    String? idempotencyKey,
  }) async {
    keys.add(idempotencyKey);
    _maybeFail();
    updated.add({
      'id': id,
      'from': fromAccountId,
      'to': toAccountId,
      'amount': amount,
      'description': description,
    });
    return Transfer(
      id: id,
      fromAccountId: fromAccountId ?? 'acc1',
      toAccountId: toAccountId ?? 'acc2',
      amount: amount ?? 1,
      date: DateTime.now(),
    );
  }

  @override
  Future<void> delete(String id, {String? idempotencyKey}) async {
    keys.add(idempotencyKey);
    _maybeFail();
    deleted.add(id);
  }
}

class _ConfirmApi extends ReviewApi {
  _ConfirmApi(this.confirmed) : super(auth: _NoAuth());
  final List<String> confirmed;
  @override
  Future<void> confirm(String transactionId, {String? idempotencyKey}) async =>
      confirmed.add(transactionId);
}

/// A save shows a check for half a second before the sheet closes.
Future<void> closeSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

LedgerTransaction transferRow({
  int amount = 250000,
  String description = '',
  String to = 'acc2',
}) => LedgerTransaction(
  id: 't1',
  account: 'acc1',
  type: 'transfer',
  amount: amount,
  description: description,
  date: DateTime(2026, 10, 24, 10),
  source: 'manual',
  transferTo: to,
);

void main() {
  group('TransfersApi', () {
    late _Adapter adapter;
    late TransfersApi api;

    TransfersApi make(({int status, Object? body}) Function(RequestOptions) h) {
      adapter = _Adapter(h);
      return TransfersApi(
        ReviewApi(
          auth: FixedAuth('https://money.example.com', 'etk_test'),
          dio: Dio()..httpClientAdapter = adapter,
          idempotencyKeys: () => 'auto-key',
        ),
      );
    }

    test('create posts the two accounts, paise, a UTC date and a trimmed note, with the given key', () async {
      api = make(
        (o) => ok(transferJson(description: 'Rent float'), status: 201),
      );
      final t = await api.create(
        fromAccountId: 'acc1',
        toAccountId: 'acc2',
        amount: 250000,
        date: DateTime.utc(2026, 10, 24, 5),
        description: '  Rent float ',
        idempotencyKey: 'mine',
      );
      final call = adapter.seen.single;
      expect(call.options.method, 'POST');
      expect(
        call.options.uri.toString(),
        'https://money.example.com/api/integrations/transfers',
      );
      expect(call.options.headers['Idempotency-Key'], 'mine');
      expect(call.body, {
        'fromAccountId': 'acc1',
        'toAccountId': 'acc2',
        'amount': 250000,
        'date': '2026-10-24T05:00:00.000Z',
        'description': 'Rent float',
      });
      expect(t.id, 't1');
      expect(t.amount, 250000);
      expect(t.description, 'Rent float');
    });

    test(
      'create leaves out an empty note and makes a key when none is given',
      () async {
        api = make((o) => ok(transferJson(), status: 201));
        await api.create(
          fromAccountId: 'a',
          toAccountId: 'b',
          amount: 100,
          date: DateTime.utc(2026, 1, 1),
          description: '   ',
        );
        expect(
          (adapter.seen.single.body as Map).containsKey('description'),
          isFalse,
        );
        expect(
          adapter.seen.single.options.headers['Idempotency-Key'],
          'auto-key',
        );
      },
    );

    test('update sends only what changed', () async {
      api = make((o) => ok(transferJson(amount: 300000)));
      await api.update('t1', amount: 300000, idempotencyKey: 'k');
      final call = adapter.seen.single;
      expect(call.options.method, 'PATCH');
      expect(call.options.uri.path, '/api/integrations/transfers/t1');
      expect(call.body, {'amount': 300000});
    });

    test('update can clear the note with an empty string', () async {
      api = make((o) => ok(transferJson()));
      await api.update('t1', description: '');
      expect(adapter.seen.single.body, {'description': ''});
    });

    test('delete calls DELETE with a key', () async {
      api = make((o) => ok({'id': 't1', 'deleted': true}));
      await api.delete('t1', idempotencyKey: 'del-key');
      final call = adapter.seen.single;
      expect(call.options.method, 'DELETE');
      expect(call.options.uri.path, '/api/integrations/transfers/t1');
      expect(call.options.headers['Idempotency-Key'], 'del-key');
    });

    test('a reply without the fields is a BAD_RESPONSE', () async {
      api = make((o) => ok({'id': 't1'}));
      await expectLater(
        api.create(
          fromAccountId: 'a',
          toAccountId: 'b',
          amount: 1,
          date: DateTime.utc(2026),
        ),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'BAD_RESPONSE'),
        ),
      );
    });

    test('an old server (no route) and a missing account are told apart', () {
      const oldServer = ApiException(
        code: 'BAD_RESPONSE',
        message: '',
        status: 404,
      );
      const noAccount = ApiException(
        code: 'NOT_FOUND',
        message: 'x',
        status: 404,
      );
      expect(transfersUnsupported(oldServer), isTrue);
      expect(
        transfersUnsupported(
          const ApiException(code: 'BAD_RESPONSE', message: '', status: 405),
        ),
        isTrue,
      );
      expect(transfersUnsupported(noAccount), isFalse);
      expect(
        transferErrorMessage(oldServer),
        'This server is too old for transfers. Update the server.',
      );
      expect(
        transferErrorMessage(noAccount),
        startsWith('One of the accounts no longer exists'),
      );
    });

    test('the server\'s own sentence is shown for a locked transfer', () async {
      api = make(
        (o) => serverError(
          400,
          'VALIDATION_ERROR',
          'This transfer pays a card statement. Use the linked record flow to change it.',
        ),
      );
      try {
        await api.delete('t1');
        fail('should throw');
      } on ApiException catch (e) {
        expect(
          transferErrorMessage(e),
          'This transfer pays a card statement. Use the linked record flow to change it.',
        );
      }
    });
  });

  test('an account\'s ledger asks for transfers into it too', () async {
    final adapter = _Adapter(
      (o) => ok({'transactions': <Object>[], 'total': 0, 'hasMore': false}),
    );
    final api = ReviewApi(
      auth: FixedAuth('https://money.example.com', 'etk_test'),
      dio: Dio()..httpClientAdapter = adapter,
    );
    await api.transactions(accountId: 'acc1');
    expect(
      adapter
          .seen
          .single
          .options
          .uri
          .queryParameters['includeIncomingTransfers'],
      'true',
    );
    await api.transactions();
    expect(
      adapter.seen.last.options.uri.queryParameters.containsKey(
        'includeIncomingTransfers',
      ),
      isFalse,
    );
  });

  group('ledger row and detail', () {
    Widget row(
      LedgerTransaction t, {
      double scale = 1,
      Brightness b = Brightness.light,
    }) => harness(
      screen: Scaffold(
        body: GroupedSection(
          children: [
            LedgerRow(
              txn: t,
              accountName: 'HDFC Savings',
              transferToName: 'ICICI Credit Card',
            ),
          ],
        ),
      ),
      brightness: b,
      textScale: scale,
      native: FakeNative(),
    );

    testWidgets(
      'a transfer row names both ends and shows the amount without a sign',
      (tester) async {
        usePhone(tester);
        await tester.pumpWidget(row(transferRow()));
        await tester.pumpAndSettle();
        expect(
          find.text('Transfer'),
          findsOneWidget,
          reason: 'the title when there is no note',
        );
        expect(find.text('HDFC Savings to ICICI Credit Card'), findsOneWidget);
        expect(
          find.text('₹2,500.00'),
          findsOneWidget,
          reason: 'no plus or minus on a transfer',
        );
        // The row reads as one item: direction and amount are in its spoken label.
        expect(
          tester.getSemantics(find.byType(LedgerRow)).label,
          contains('Transfer HDFC Savings to ICICI Credit Card, 2,500 rupees'),
        );
      },
    );

    testWidgets('a note becomes the title', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(row(transferRow(description: 'Rent float')));
      await tester.pumpAndSettle();
      expect(find.text('Rent float'), findsOneWidget);
      expect(
        find.text('Transfer · HDFC Savings to ICICI Credit Card'),
        findsOneWidget,
      );
    });

    for (final b in Brightness.values) {
      testWidgets('the row fits at 2x text in ${b.name}', (tester) async {
        usePhone(tester);
        await tester.pumpWidget(
          row(
            transferRow(
              description: 'A long note about the rent float for next month',
            ),
            scale: 2,
            b: b,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the detail sheet shows From, To and offers Edit and Delete', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 1000));
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: LedgerDetailSheet(txn: transferRow())),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [transfersApiProvider.overrideWithValue(_FakeTransfers())],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListRow, 'From'), findsOneWidget);
      expect(find.widgetWithText(ListRow, 'To'), findsOneWidget);
      expect(
        find.widgetWithText(ListRow, 'Category'),
        findsNothing,
        reason: 'a transfer has no category',
      );
      expect(find.widgetWithText(ListRow, 'Edit'), findsOneWidget);
      expect(find.widgetWithText(ListRow, 'Delete'), findsOneWidget);
    });

    testWidgets('deleting a transfer asks, then uses the transfers route', (
      tester,
    ) async {
      usePhone(tester, logical: const Size(400, 1000));
      final fake = _FakeTransfers();
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: LedgerDetailSheet(txn: transferRow())),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [transfersApiProvider.overrideWithValue(fake)],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListRow, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this transfer?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
      await tester.pumpAndSettle();
      expect(fake.deleted, ['t1']);
    });

    testWidgets('a locked transfer says why and stays open', (tester) async {
      usePhone(tester, logical: const Size(400, 1000));
      final fake = _FakeTransfers()
        ..failNext = const ApiException(
          code: 'VALIDATION_ERROR',
          status: 400,
          message: 'This transfer pays a card statement. Use the linked record flow to change it.',
        );
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: LedgerDetailSheet(txn: transferRow())),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [transfersApiProvider.overrideWithValue(fake)],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListRow, 'Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'This transfer pays a card statement. Use the linked record flow to change it.',
        ),
        findsOneWidget,
      );
      expect(fake.deleted, isEmpty);
    });
  });

  group('the add sheet in transfer mode', () {
    late _FakeTransfers fake;
    late List<String> confirmed;

    /// Opens the add flow from a button, the way Home and Activity do.
    Future<void> open(
      WidgetTester tester, {
      String kind = 'transfer',
      String? from,
      double scale = 1,
      Brightness b = Brightness.light,
    }) async {
      fake = _FakeTransfers();
      confirmed = [];
      await tester.pumpWidget(
        harness(
          screen: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => addTransactionFlow(
                    context,
                    kind: kind,
                    fromAccountId: from,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
          brightness: b,
          textScale: scale,
          native: FakeNative(),
          extra: [
            transfersApiProvider.overrideWithValue(fake),
            reviewApiProvider.overrideWithValue(_ConfirmApi(confirmed)),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    Future<void> typeAmount(WidgetTester tester, String digits) async {
      for (final d in digits.split('')) {
        await tester.tap(
          find.descendant(
            of: find.byType(AmountKeypad),
            matching: find.text(d),
          ),
        );
        await tester.pump();
      }
    }

    Finder inSheet(String text) => find.descendant(
      of: find.byType(AddTransactionSheet),
      matching: find.text(text),
    );

    testWidgets(
      'the switch has a Transfer segment that swaps the form for From and To',
      (tester) async {
        usePhone(tester);
        await open(tester, kind: 'expense');
        expect(
          find.widgetWithText(FilledButton, 'Add expense'),
          findsOneWidget,
        );
        await tester.tap(inSheet('Moved'));
        await tester.pumpAndSettle();
        expect(inSheet('From'), findsOneWidget);
        expect(inSheet('To'), findsOneWidget);
        expect(
          inSheet('Food'),
          findsNothing,
          reason: 'no categories on a transfer',
        );
        expect(find.widgetWithText(FilledButton, 'Move money'), findsOneWidget);
        await tester.tap(inSheet('Spent'));
        await tester.pumpAndSettle();
        expect(inSheet('Food'), findsOneWidget);
        expect(
          find.widgetWithText(FilledButton, 'Add expense'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'it starts with the first account as From and the next as To, and sends paise with one key',
      (tester) async {
        usePhone(tester);
        await open(tester);
        expect(find.text('New entry'), findsOneWidget);
        expect(inSheet('HDFC Savings'), findsOneWidget);
        expect(inSheet('ICICI Credit Card'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Move money'),
              )
              .onPressed,
          isNull,
          reason: 'nothing typed yet',
        );

        await typeAmount(tester, '2500');
        await tester.tap(find.widgetWithText(FilledButton, 'Move money'));
        await closeSheet(tester);

        expect(fake.created, [
          {'from': 'acc1', 'to': 'acc2', 'amount': 250000, 'description': ''},
        ]);
        expect(fake.keys.single, isNotNull);
        expect(confirmed, [
          'new1',
        ], reason: 'typed by the person, so filed as reviewed');
        expect(
          find.text('New entry'),
          findsNothing,
          reason: 'sheet closed',
        );
        expect(
          find.text('Moved ₹2,500.00 to ICICI Credit Card'),
          findsOneWidget,
        );
      },
    );

    testWidgets('the toast has Undo, which deletes the transfer again', (
      tester,
    ) async {
      usePhone(tester);
      await open(tester);
      await typeAmount(tester, '75');
      await tester.tap(find.widgetWithText(FilledButton, 'Move money'));
      await closeSheet(tester);
      expect(find.text('Undo'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(fake.deleted, ['new1']);
    });

    testWidgets('swap trades the two accounts and the sent values follow', (
      tester,
    ) async {
      usePhone(tester);
      await open(tester);
      await typeAmount(tester, '10');
      await tester.tap(find.bySemanticsLabel('Swap from and to'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Move money'));
      await closeSheet(tester);
      expect(fake.created.single['from'], 'acc2');
      expect(fake.created.single['to'], 'acc1');
    });

    testWidgets(
      'picking the account on the other end swaps instead of making both the same',
      (tester) async {
        usePhone(tester);
        await open(tester);
        await typeAmount(tester, '10');
        await tester.ensureVisible(find.bySemanticsLabel(RegExp('^To account')));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel(RegExp('^To account')));
        await tester.pumpAndSettle();
        await tester.tap(
          find
              .descendant(
                of: find.byType(ListRow),
                matching: find.text('HDFC Savings'),
              )
              .last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Move money'));
        await closeSheet(tester);
        expect(fake.created.single['from'], 'acc2');
        expect(fake.created.single['to'], 'acc1');
      },
    );

    testWidgets(
      'a transfer out of an account starts with that account as From',
      (tester) async {
        usePhone(tester);
        await open(tester, from: 'acc2');
        await typeAmount(tester, '10');
        await tester.tap(find.widgetWithText(FilledButton, 'Move money'));
        await closeSheet(tester);
        expect(fake.created.single['from'], 'acc2');
        expect(fake.created.single['to'], 'acc1');
      },
    );

    testWidgets(
      'a failed save keeps the form and says why; the retry reuses the key; a changed value gets a new one',
      (tester) async {
        usePhone(tester);
        await open(tester);
        await typeAmount(tester, '40');
        fake.failNext = const ApiException(code: 'NETWORK', message: '');
        await tester.tap(find.widgetWithText(FilledButton, 'Move money'));
        await closeSheet(tester);
        expect(
          find.text("Couldn't reach the server. Check your connection."),
          findsOneWidget,
        );
        expect(
          find.text('New entry'),
          findsOneWidget,
          reason: 'sheet stays open',
        );
        expect(fake.created, isEmpty);

        await tester.tap(find.widgetWithText(FilledButton, 'Move money'));
        await closeSheet(tester);
        expect(fake.created.single['amount'], 4000);
        expect(
          fake.keys.first,
          fake.keys.last,
          reason: 'same values, same key',
        );
      },
    );

    testWidgets('an old server says to update it and keeps the form', (
      tester,
    ) async {
      usePhone(tester);
      await open(tester);
      await typeAmount(tester, '40');
      fake.failNext = const ApiException(
        code: 'BAD_RESPONSE',
        message: '',
        status: 404,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Move money'));
      await closeSheet(tester);
      expect(
        find.text('This server is too old for transfers. Update the server.'),
        findsOneWidget,
      );
      expect(find.text('New entry'), findsOneWidget);
    });

    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('the transfer form fits at ${scale}x text in ${b.name}', (
          tester,
        ) async {
          usePhone(tester);
          await open(tester, scale: scale, b: b);
          await typeAmount(tester, '12345');
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(
            find.widgetWithText(FilledButton, 'Move money'),
            findsOneWidget,
          );
        });
      }
    }
  });

  group('the edit form of a transfer', () {
    late _FakeTransfers fake;

    Future<void> open(WidgetTester tester, LedgerTransaction t) async {
      fake = _FakeTransfers();
      await tester.pumpWidget(
        harness(
          screen: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showEditTransfer(context, t),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [transfersApiProvider.overrideWithValue(fake)],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'it opens filled in, with no type switch, and Save waits for a change',
      (tester) async {
        usePhone(tester);
        await open(tester, transferRow(description: 'Rent float'));
        expect(find.text('Edit transfer'), findsOneWidget);
        expect(find.byType(KindSwitch), findsNothing);
        expect(find.text('₹2500'), findsOneWidget);
        expect(find.text('Rent float'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Save changes'),
              )
              .onPressed,
          isNull,
        );
      },
    );

    testWidgets('changing the amount sends only the amount', (tester) async {
      usePhone(tester);
      await open(tester, transferRow());
      await tester.tap(
        find.descendant(
          of: find.byType(AmountKeypad),
          matching: find.byIcon(Icons.backspace_outlined),
        ),
      );
      await tester.pump();
      await tester.tap(
        find.descendant(
          of: find.byType(AmountKeypad),
          matching: find.byIcon(Icons.backspace_outlined),
        ),
      );
      await tester.pump();
      await tester.tap(
        find.descendant(
          of: find.byType(AmountKeypad),
          matching: find.text('0'),
        ),
      );
      await tester.pump();
      await tester.tap(
        find.descendant(
          of: find.byType(AmountKeypad),
          matching: find.text('9'),
        ),
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save changes'));
      await closeSheet(tester);
      expect(fake.updated, [
        {
          'id': 't1',
          'from': null,
          'to': null,
          'amount': 250900,
          'description': null,
        },
      ]);
    });

    testWidgets('a locked transfer shows the server\'s reason and stays open', (
      tester,
    ) async {
      usePhone(tester);
      await open(tester, transferRow());
      await tester.tap(
        find.descendant(
          of: find.byType(AmountKeypad),
          matching: find.text('1'),
        ),
      );
      await tester.pump();
      fake.failNext = const ApiException(
        code: 'VALIDATION_ERROR',
        status: 400,
        message: 'This transfer pays a card statement. Use the linked record flow to change it.',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save changes'));
      await closeSheet(tester);
      expect(
        find.text(
          'This transfer pays a card statement. Use the linked record flow to change it.',
        ),
        findsOneWidget,
      );
      expect(find.text('Edit transfer'), findsOneWidget);
    });
  });

  group('an account\'s detail', () {
    ManagedAccount account() => ManagedAccount.fromJson({
      '_id': 'a1',
      'name': 'HDFC Bank',
      'type': 'bank',
      'balance': 100000,
      'currency': 'INR',
    });

    Widget detail({VoidCallback? onTransfer}) => harness(
      screen: Scaffold(
        body: WalletDetail(
          account: account(),
          hidden: false,
          onEdit: () {},
          onArchive: () {},
          onTransfer: onTransfer,
        ),
      ),
      brightness: Brightness.light,
      native: FakeNative(),
    );

    testWidgets('has a Transfer button that calls back', (tester) async {
      usePhone(tester);
      var taps = 0;
      await tester.pumpWidget(detail(onTransfer: () => taps++));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transfer'));
      expect(taps, 1);
    });

    testWidgets('leaves the button out when there is nowhere to transfer to', (
      tester,
    ) async {
      usePhone(tester);
      await tester.pumpWidget(detail());
      await tester.pumpAndSettle();
      expect(find.text('Transfer'), findsNothing);
    });
  });

  test('the fixtures have two accounts for the transfer tests', () {
    expect(accountsFixture.length, 2);
  });
}
