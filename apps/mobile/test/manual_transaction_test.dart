import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:trace_money/shared/dock/new_entry_button.dart';
import 'package:trace_money/core/api/api_error.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/offline/connectivity.dart';
import 'package:trace_money/core/offline/pending_writes.dart';
import 'package:trace_money/core/api/transactions_api.dart';
import 'package:trace_money/core/api/uuid.dart';
import 'package:trace_money/core/dates.dart';
import 'package:trace_money/features/activity/txn_kind_switch.dart';
import 'package:trace_money/features/activity/txn_category_grid.dart';
import 'package:trace_money/features/activity/txn_entry_panel.dart';
import 'package:trace_money/features/activity/txn_submit_button.dart';
import 'package:trace_money/features/activity/activity_screen.dart';
import 'package:trace_money/features/activity/add_transaction_flow.dart';
import 'package:trace_money/features/activity/add_transaction_sheet.dart';
import 'package:trace_money/features/activity/ledger_detail_sheet.dart';
import 'package:trace_money/features/home/home_screen.dart';
import 'package:trace_money/shared/widgets/keypad.dart';
import 'package:trace_money/theme/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

/// Records every request and answers from a handler.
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
  final restored = <String>[];
  ApiException? failNext;

  /// How many calls in a row [failNext] fails (1: only the next one).
  int failTimes = 1;

  /// The id of every create try, failed ones too.
  final tries = <String?>[];

  /// The `occurredAt` and `localDate` of every create try.
  final instants = <int>[];
  final days = <String?>[];

  void _maybeFail() {
    final f = failNext;
    if (f != null) {
      if (--failTimes <= 0) failNext = null;
      throw f;
    }
  }

  /// When set, a create answers a row with this amount (the first, timed-out try landed with older values).
  int? answerAmount;

  LedgerTransaction _row(String id, String type, int amount) =>
      LedgerTransaction.fromJson({
        'id': id,
        'type': type,
        'amount': amount,
        'accountId': 'acc1',
        'occurredAt': 1788000000000,
        'localDate': '2026-09-01',
      });

  @override
  Future<LedgerTransaction> create({
    required String type,
    required int amount,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    required DateTime date,
    String? localDate,
    String? payee,
    String? note,
    String? id,
  }) async {
    tries.add(id);
    instants.add(date.millisecondsSinceEpoch);
    days.add(localDate);
    _maybeFail();
    created.add({
      'id': id,
      'type': type,
      'amount': amount,
      'accountId': accountId,
      'toAccountId': toAccountId,
      'categoryId': categoryId,
      'payee': payee,
      'note': note,
    });
    return _row('new1', type, answerAmount ?? amount);
  }

  @override
  Future<LedgerTransaction> update(
    String id,
    Map<String, Object?> changes, {
    int? baseUpdatedAt,
  }) async {
    _maybeFail();
    updated.add({'id': id, ...changes});
    return _row(id, 'expense', 100);
  }

  @override
  Future<LedgerTransaction?> delete(String id) async {
    _maybeFail();
    deleted.add(id);
    return _row(id, 'expense', 100);
  }

  @override
  Future<LedgerTransaction> restore(String id) async {
    restored.add(id);
    return _row(id, 'expense', 100);
  }
}

/// A save shows a check for half a second before the sheet closes.
Future<void> closeSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

LedgerTransaction txnRow(String id) =>
    LedgerTransaction.fromJson(ledgerJson().firstWhere((m) => m['id'] == id));

/// The Transactions tab with the shell's round New entry button over it, as the app shows it.
Widget withNewEntry(Widget screen) => Stack(
  children: [
    screen,
    const Positioned(right: 16, bottom: 24, child: NewEntryButton()),
  ],
);

void main() {
  group('TransactionsApi', () {
    late _Adapter adapter;
    late TransactionsApi api;

    TransactionsApi make(
      ({int status, Object? body}) Function(RequestOptions) h,
    ) {
      adapter = _Adapter(h);
      return TransactionsApi(
        ReviewApi(
          auth: FixedAuth('https://trace.example.com', 'session=abc'),
          dio: Dio()..httpClientAdapter = adapter,
        ),
      );
    }

    ({int status, Object? body}) row({int status = 200}) =>
        (status: status, body: ledgerJson().first);

    test(
      'list sends the keyset cursor and filters, and reads {items, nextCursor}',
      () async {
        api = make(
          (o) => (
            status: 200,
            body: {'items': ledgerJson().take(2).toList(), 'nextCursor': 'l2'},
          ),
        );
        final page = await api.list(
          limit: 30,
          cursor: 'c1',
          type: 'expense',
          accountId: 'acc1',
          categoryId: 'cat-food',
          q: ' swiggy ',
          from: DateTime(2026, 9, 1),
          to: DateTime(2026, 9, 30),
        );
        final q = adapter.seen.single.options.uri.queryParameters;
        expect(adapter.seen.single.options.uri.path, '/api/transactions');
        expect(q, {
          'limit': '30',
          'cursor': 'c1',
          'type': 'expense',
          'accountId': 'acc1',
          'categoryId': 'cat-food',
          'q': 'swiggy',
          'from': '2026-09-01',
          'to': '2026-09-30',
        });
        expect(page.items.length, 2);
        expect(page.nextCursor, 'l2');
        expect(adapter.seen.single.options.headers['Cookie'], 'session=abc');
      },
    );

    test('create sends the app-made id, paise, category and the local date, and no Idempotency-Key', () async {
      api = make((o) => row(status: 201));
      final when = DateTime(2026, 9, 26, 14, 30);
      await api.create(
        type: 'expense',
        amount: 12500,
        accountId: 'acc1',
        categoryId: 'cat-food',
        date: when,
        payee: ' Swiggy ',
        note: '  ',
        id: '0195f3a0-0000-7000-8000-000000000000',
      );
      final r = adapter.seen.single;
      expect(r.options.method, 'POST');
      expect(r.options.uri.path, '/api/transactions');
      expect(r.options.headers.containsKey('Idempotency-Key'), isFalse);
      expect(r.body, {
        'id': '0195f3a0-0000-7000-8000-000000000000',
        'type': 'expense',
        'amount': 12500,
        'accountId': 'acc1',
        'toAccountId': null,
        'categoryId': 'cat-food',
        'occurredAt': when.millisecondsSinceEpoch,
        'localDate': '2026-09-26',
        'payee': 'Swiggy',
        'note': null,
      });
    });

    test('a transfer carries toAccountId and no category', () async {
      api = make((o) => row(status: 201));
      await api.create(
        type: 'transfer',
        amount: 100,
        accountId: 'a',
        toAccountId: 'b',
        categoryId: 'ignored',
        date: DateTime(2026, 9, 1),
      );
      expect(adapter.seen.single.body, containsPair('toAccountId', 'b'));
      expect(adapter.seen.single.body, containsPair('categoryId', null));
    });

    test('update patches only the given fields; delete and restore use their routes', () async {
      api = make((o) => row());
      await api.update('l1', {'payee': 'New'});
      expect(adapter.seen.last.options.method, 'PATCH');
      expect(adapter.seen.last.options.uri.path, '/api/transactions/l1');
      expect(adapter.seen.last.body, {'payee': 'New'});
      await api.delete('l1');
      expect(adapter.seen.last.options.method, 'DELETE');
      await api.restore('l1');
      expect(adapter.seen.last.options.method, 'POST');
      expect(
        adapter.seen.last.options.uri.path,
        '/api/transactions/l1/restore',
      );
    });

    test(
      'an error body {code, message, issues} maps to ApiException',
      () async {
        api = make(
          (o) => (
            status: 400,
            body: {
              'code': 'VALIDATION_ERROR',
              'message': 'Some details are missing or not valid.',
              'issues': [],
            },
          ),
        );
        await expectLater(
          api.update('l1', {'amount': 0}),
          throwsA(
            isA<ApiException>()
                .having((e) => e.code, 'code', 'VALIDATION_ERROR')
                .having((e) => e.status, 'status', 400),
          ),
        );
      },
    );

    test('a UUIDv7 id is made when none is given', () async {
      api = make((o) => row(status: 201));
      await api.create(
        type: 'income',
        amount: 1,
        accountId: 'a',
        categoryId: 'c',
        date: DateTime(2026, 9, 1),
      );
      expect(
        uuidPattern.hasMatch(
          (adapter.seen.single.body! as Map)['id'] as String,
        ),
        isTrue,
      );
    });
  });

  group('add a transaction', () {
    late _FakeTx tx;

    Future<void> openAdd(WidgetTester tester) async {
      usePhone(tester, logical: const Size(400, 1000));
      tx = _FakeTx();
      await tester.pumpWidget(
        harness(
          screen: withNewEntry(const ActivityScreen()),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [transactionsApiProvider.overrideWithValue(tx)],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('New entry'));
      await tester.pumpAndSettle();
    }

    // A category tile in the sheet (the Activity list behind it can show the same word).
    Finder cat(String name) => find.descendant(
      of: find.byType(AddTransactionSheet),
      matching: find.text(name),
    );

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

    testWidgets(
      'amount, category id and the first account are sent in paise with an app-made id',
      (tester) async {
        await openAdd(tester);
        expect(find.text('New entry'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Add spending'),
              )
              .onPressed,
          isNull,
          reason: 'nothing typed yet',
        );

        await typeAmount(tester, '125');
        await tester.tap(cat('Food'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Add spending'));
        await closeSheet(tester);

        expect(tx.created.single, {
          'id': tx.created.single['id'],
          'type': 'expense',
          'amount': 12500,
          'accountId': 'acc1',
          'toAccountId': null,
          'categoryId': 'cat-food',
          'payee': '',
          'note': '',
        });
        expect(
          uuidPattern.hasMatch(tx.created.single['id']! as String),
          isTrue,
        );
        expect(find.text('New entry'), findsNothing, reason: 'sheet closed');
        expect(find.text('Added ₹125.00'), findsOneWidget);
      },
    );

    testWidgets(
      'at today in a zone that is not the phone\'s: the day is the zone\'s, the instant is the real now',
      (tester) async {
        usePhone(tester, logical: const Size(400, 1000));
        tx = _FakeTx();
        // The settings zone is on another day than the phone (say Kolkata at 01:30 on the 9th, phone at 20:00Z on the
        // 8th): the clock the app reads for the person's day says 2031-03-09, the phone's own clock is the real now.
        await tester.pumpWidget(
          harness(
            screen: withNewEntry(const ActivityScreen()),
            brightness: Brightness.light,
            native: FakeNative(),
            extra: [
              transactionsApiProvider.overrideWithValue(tx),
              zonedNowProvider.overrideWith((ref) => DateTime(2031, 3, 9, 1, 30)),
            ],
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('New entry'));
        await tester.pumpAndSettle();
        expect(find.text('Today'), findsWidgets, reason: 'the chip reads the zone\'s day');
        await typeAmount(tester, '5');
        await tester.tap(cat('Food'));
        await tester.pumpAndSettle();
        final before = DateTime.now().millisecondsSinceEpoch;
        await tester.tap(find.widgetWithText(FilledButton, 'Add spending'));
        await closeSheet(tester);
        final after = DateTime.now().millisecondsSinceEpoch;
        expect(tx.days.single, '2031-03-09');
        expect(tx.instants.single, inInclusiveRange(before, after), reason: 'never shifted by the zone difference');
      },
    );

    testWidgets('the payee and note are sent', (tester) async {
      await openAdd(tester);
      await typeAmount(tester, '10');
      await tester.tap(cat('Food'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('entryPayee')), 'Swiggy');
      await tester.enterText(find.byKey(const Key('entryNote')), 'Dinner');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Add spending'));
      await closeSheet(tester);
      expect(tx.created.single['payee'], 'Swiggy');
      expect(tx.created.single['note'], 'Dinner');
    });

    testWidgets('a credit uses the income categories', (tester) async {
      await openAdd(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(KindSwitch),
          matching: find.text('Received'),
        ),
      );
      await tester.pumpAndSettle();
      expect(cat('Salary'), findsOneWidget);
      expect(cat('Food'), findsNothing);
      await typeAmount(tester, '5000');
      await tester.tap(cat('Salary'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add money in'));
      await closeSheet(tester);
      expect(tx.created.single['type'], 'income');
      expect(tx.created.single['amount'], 500000);
      expect(tx.created.single['categoryId'], 'cat-salary');
    });

    testWidgets('there is no Lent tab: loans are not part of Trace', (
      tester,
    ) async {
      await openAdd(tester);
      expect(find.text('Lent'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(KindSwitch),
          matching: find.text('Spent'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(KindSwitch),
          matching: find.text('Moved'),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'a transfer needs a different account and sends toAccountId with no category',
      (tester) async {
        await openAdd(tester);
        await tester.tap(
          find.descendant(
            of: find.byType(KindSwitch),
            matching: find.text('Moved'),
          ),
        );
        await tester.pumpAndSettle();
        await typeAmount(tester, '300');
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Move money'));
        await closeSheet(tester);
        expect(tx.created.single['type'], 'transfer');
        expect(tx.created.single['accountId'], 'acc1');
        expect(tx.created.single['toAccountId'], 'acc2');
        expect(tx.created.single['categoryId'], isNull);
        expect(
          find.textContaining('Moved ₹300.00 to ICICI Credit Card'),
          findsOneWidget,
        );
      },
    );

    testWidgets('the toast has Undo, which deletes the new row', (
      tester,
    ) async {
      await openAdd(tester);
      await typeAmount(tester, '50');
      await tester.tap(cat('Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add spending'));
      await closeSheet(tester);
      // The round New entry button sits over the toast's right end in this harness, so press the action directly.
      tester.widget<SnackBarAction>(find.byType(SnackBarAction)).onPressed();
      await tester.pumpAndSettle();
      expect(tx.deleted, ['new1']);
    });

    testWidgets(
      'a dropped connection is retried on its own with the same id, and the save goes through',
      (tester) async {
        await openAdd(tester);
        await typeAmount(tester, '40');
        await tester.tap(cat('Rent'));
        await tester.pumpAndSettle();
        tx.failNext = const ApiException(code: 'NETWORK', message: '');
        await tester.tap(find.widgetWithText(FilledButton, 'Add spending'));
        await tester.pump();
        // The first retry waits about a second.
        await tester.pump(const Duration(seconds: 2));
        await closeSheet(tester);
        expect(tx.tries, hasLength(2));
        expect(tx.tries.toSet(), hasLength(1), reason: 'the retry carries the same id');
        expect(tx.created.single['amount'], 4000);
        expect(find.text('New entry'), findsNothing);
      },
    );

    testWidgets(
      'still offline: the form stays, says so, and "Save when connection is back" keeps it on the phone',
      (tester) async {
        await openAdd(tester);
        await typeAmount(tester, '40');
        await tester.tap(cat('Rent'));
        await tester.pumpAndSettle();
        tx
          ..failNext = const ApiException(code: 'NETWORK', message: '')
          ..failTimes = 99;
        await tester.tap(find.widgetWithText(FilledButton, 'Add spending'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 4));
        expect(find.text('Weak connection, still saving…'), findsOneWidget);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(seconds: 4));
        }
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('saveOffline')), findsOneWidget);
        expect(find.text('New entry'), findsOneWidget, reason: 'sheet stays open');
        expect(find.text('₹40'), findsOneWidget, reason: 'amount still there');
        expect(tx.tries, hasLength(4), reason: 'the first try and three retries');
        expect(tx.tries.toSet(), hasLength(1));

        final link = tester.widget<TextButton>(find.byKey(const Key('saveWhenBack')));
        final ctx = tester.element(find.byKey(const Key('saveWhenBack')));
        expect(link.style?.foregroundColor?.resolve({}), ctx.colors.link, reason: 'the offline primary action is ember');
        expect(link.style?.textStyle?.resolve({})?.fontWeight, FontWeight.w600);

        final c = ProviderScope.containerOf(tester.element(find.byType(ActivityScreen)));
        await tester.tap(find.byKey(const Key('saveWhenBack')));
        await tester.pumpAndSettle();
        expect(find.text('New entry'), findsNothing);
        expect(find.text(queuedText), findsOneWidget);
        expect(c.read(pendingWritesProvider).single.label, 'Spent ₹40.00');
        expect(c.read(pendingWritesProvider).single.draft?['amount'], '40');
      },
    );

    testWidgets(
      'after a timeout the id is kept when a field changes, and an edit puts the new value on the row that may have landed (D9)',
      (tester) async {
        await openAdd(tester);
        await typeAmount(tester, '40');
        await tester.tap(cat('Rent'));
        await tester.pumpAndSettle();
        tx
          ..failNext = const ApiException(code: 'TIMEOUT', message: '')
          ..failTimes = 99;
        await tester.tap(find.widgetWithText(FilledButton, 'Add spending'));
        await tester.pump();
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(seconds: 4));
        }
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('saveOffline')), findsOneWidget);
        final firstId = tx.tries.first;
        expect(tx.tries.toSet(), {firstId});

        // The person changes the amount and saves again; the first try had landed with 40.
        tx
          ..failNext = null
          ..answerAmount = 4000;
        await typeAmount(tester, '5');
        await tester.tap(find.widgetWithText(FilledButton, 'Try again'));
        await closeSheet(tester);
        expect(tx.tries.toSet(), {firstId}, reason: 'the same id, so a second entry is never added');
        expect(tx.updated.single, containsPair('amount', 40500), reason: 'the row that landed with ₹40 gets ₹405');
      },
    );

    testWidgets('queuing after a timeout and an edit also queues the edit with every field, so the changes are not lost (D9)', (tester) async {
      await openAdd(tester);
      await typeAmount(tester, '40');
      await tester.tap(cat('Rent'));
      await tester.pumpAndSettle();
      tx
        ..failNext = const ApiException(code: 'TIMEOUT', message: '')
        ..failTimes = 99;
      await tester.tap(find.widgetWithText(FilledButton, 'Add spending'));
      await tester.pump();
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(seconds: 4));
      }
      await tester.pumpAndSettle();
      await typeAmount(tester, '5');
      await tester.tap(find.widgetWithText(FilledButton, 'Try again'));
      await tester.pump();
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(seconds: 4));
      }
      await tester.pumpAndSettle();
      final c = ProviderScope.containerOf(tester.element(find.byType(ActivityScreen)));
      await tester.tap(find.byKey(const Key('saveWhenBack')));
      await tester.pumpAndSettle();
      final writes = c.read(pendingWritesProvider).single.writes;
      // (The fake API records nothing, so the create itself is not in the list here; the real client's is.)
      expect(writes.last.method, 'PATCH');
      expect(writes.last.path, '/api/transactions/${tx.tries.first}');
      expect(writes.last.body, containsPair('amount', 40500));
    });

    testWidgets('a save shows a check before the sheet closes', (tester) async {
      await openAdd(tester);
      await typeAmount(tester, '9');
      await tester.tap(cat('Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add spending'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.byIcon(LucideIcons.check),
        findsOneWidget,
        reason: 'the check is a Lucide icon',
      );
      expect(
        find.text('New entry'),
        findsOneWidget,
        reason: 'still open while the check shows',
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('New entry'), findsNothing);
    });

    testWidgets(
      'the shell\'s New entry button opens the same form over Overview',
      (tester) async {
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
      },
    );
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

    testWidgets(
      'the detail sheet shows the category name and offers Edit and Delete',
      (tester) async {
        await openRow(tester, 'Eva Novak');
        await tester.tap(find.byKey(const Key('receiptMenu')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('receiptEdit')), findsOneWidget);
        expect(find.byKey(const Key('receiptDelete')), findsOneWidget);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(find.text('Category'), findsWidgets);
        expect(
          find.text('Salary'),
          findsWidgets,
          reason: 'the category id is looked up to its name',
        );
      },
    );

    testWidgets(
      'editing sends only what changed (any field can change) and closes with a toast',
      (tester) async {
        await openRow(tester, 'Eva Novak');
        await tester.tap(find.byKey(const Key('receiptMenu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('receiptEdit')));
        await tester.pumpAndSettle();
        expect(find.text('Edit transaction'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Save changes'),
              )
              .onPressed,
          isNull,
          reason: 'no change yet',
        );

        await tester.enterText(find.byKey(const Key('entryPayee')), 'Eva N.');
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, 'Save changes'));
        await closeSheet(tester);

        expect(tx.updated, [
          {'id': 'l1', 'payee': 'Eva N.'},
        ]);
        expect(find.text('Edit transaction'), findsNothing);
        expect(find.text('Saved'), findsOneWidget);
      },
    );

    testWidgets('the amount can be changed in an edit', (tester) async {
      await openRow(tester, 'Multiplex');
      await tester.tap(find.byKey(const Key('receiptMenu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('receiptEdit')));
      await tester.pumpAndSettle();
      // The amount was ₹124.55: clear it with Delete, then type 7.
      for (var i = 0; i < 6; i++) {
        await tester.tap(
          find.descendant(
            of: find.byType(AmountKeypad),
            matching: find.byIcon(LucideIcons.delete),
          ),
        );
        await tester.pump();
      }
      await tester.tap(
        find.descendant(
          of: find.byType(AmountKeypad),
          matching: find.text('7'),
        ),
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save changes'));
      await closeSheet(tester);
      expect(tx.updated.single, {'id': 'l2', 'amount': 700});
    });

    testWidgets('a failed edit keeps the sheet and says why', (tester) async {
      await openRow(tester, 'Eva Novak');
      await tester.tap(find.byKey(const Key('receiptMenu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('receiptEdit')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('entryPayee')), 'Eva N.');
      await tester.pump();
      tx.failNext = const ApiException(
        code: 'VALIDATION_ERROR',
        message: 'm',
        status: 400,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save changes'));
      await closeSheet(tester);
      expect(find.textContaining("didn't go through"), findsOneWidget);
      expect(find.text('Edit transaction'), findsOneWidget);
      expect(
        find.widgetWithText(TextField, 'Eva N.'),
        findsOneWidget,
        reason: 'what was typed is kept',
      );
    });

    testWidgets(
      'delete happens at once with no dialog, and the toast has Undo that restores',
      (tester) async {
        await openRow(tester, 'Eva Novak');
        await tester.tap(find.byKey(const Key('receiptMenu')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('receiptDelete')));
        await tester.pumpAndSettle();
        expect(find.text('Delete this transaction?'), findsNothing, reason: 'a reversible delete asks nothing (P5)');
        expect(findDialog, findsNothing);
        expect(tx.deleted, ['l1']);
        expect(find.text('Deleted'), findsOneWidget);
        expect(find.text('Undo'), findsOneWidget);
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(tx.restored, ['l1']);
      },
    );

    testWidgets('offline, Delete is disabled with the reason and asks nothing', (tester) async {
      await openRow(tester, 'Eva Novak');
      ProviderScope.containerOf(tester.element(find.byType(LedgerDetailSheet)))
          .read(connectivityProvider.notifier)
          .failed();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('receiptMenu')));
      await tester.pumpAndSettle();
      expect(find.text(deleteOfflineText), findsOneWidget);
      await tester.tap(find.byKey(const Key('receiptDelete')), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Delete this transaction?'), findsNothing);
      expect(tx.deleted, isEmpty);
    });

    testWidgets('Undo offline says why instead of a network error', (tester) async {
      await openRow(tester, 'Eva Novak');
      await tester.tap(find.byKey(const Key('receiptMenu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('receiptDelete')));
      await tester.pumpAndSettle();
      ProviderScope.containerOf(tester.element(find.byType(ActivityScreen)))
          .read(connectivityProvider.notifier)
          .failed();
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(tx.restored, isEmpty);
      expect(find.text(undoOfflineText), findsOneWidget);
    });

    testWidgets('a phone sheet always has a Close button that pops it', (tester) async {
      usePhone(tester, logical: const Size(400, 1000));
      await tester.pumpWidget(
        harness(
          screen: const ActivityScreen(),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [transactionsApiProvider.overrideWithValue(_FakeTx())],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eva Novak'));
      await tester.pumpAndSettle();
      final close = find.byKey(const Key('receiptClose'));
      expect(tester.getSize(close).height, greaterThanOrEqualTo(48));
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(find.byType(LedgerDetailSheet), findsNothing);
    });

    testWidgets('a transfer shows From and To and can be edited and deleted', (
      tester,
    ) async {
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
      expect(find.text('From'), findsOneWidget);
      expect(find.text('To'), findsOneWidget);
      await tester.tap(find.byKey(const Key('receiptMenu')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('receiptEdit')), findsOneWidget);
      expect(find.byKey(const Key('receiptDelete')), findsOneWidget);
    });
  });

  group('layout', () {
    final sheets = <String, Widget Function()>{
      'add sheet': () => const AddTransactionSheet(),
      'edit sheet': () => AddTransactionSheet(edit: txnRow('l3')),
      'detail sheet': () => LedgerDetailSheet(txn: txnRow('l3')),
    };
    for (final MapEntry(key: name, value: build) in sheets.entries) {
      for (final brightness in Brightness.values) {
        for (final scale in [1.0, 2.0]) {
          testWidgets('$name fits at ${scale}x text in ${brightness.name}', (
            tester,
          ) async {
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

  group('large text (C4)', () {
    Future<void> open(WidgetTester tester, double scale, {LedgerTransaction? edit}) async {
      usePhone(tester, logical: const Size(360, 780));
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: AddTransactionSheet(edit: edit)),
          brightness: Brightness.light,
          textScale: scale,
          native: FakeNative(),
          extra: [transactionsApiProvider.overrideWithValue(_FakeTx())],
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> reachable(WidgetTester tester, Finder f) async {
      await tester.scrollUntilVisible(f, 80, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(f.hitTestable(), findsOneWidget);
      final bar = tester.getTopLeft(find.byType(SheetPrimaryButton)).dy;
      expect(tester.getRect(f).bottom, lessThanOrEqualTo(bar + 0.5), reason: 'not under the pinned button');
    }

    testWidgets('2x: keypad is in the scroll, category grid and payee are reachable', (tester) async {
      await open(tester, 2);
      expect(find.byKey(const Key('scrollKeypad')), findsOneWidget);
      await reachable(tester, find.byType(CategoryGrid));
      await reachable(tester, find.byKey(const Key('entryPayee')));
    });

    testWidgets('2x: From and To are reachable on Moved', (tester) async {
      await open(tester, 2);
      await tester.scrollUntilVisible(find.text('Moved'), 80, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Moved'));
      await tester.pumpAndSettle();
      await reachable(tester, find.byType(TransferEnds));
    });

    testWidgets('2x: the kind switch stays on one row', (tester) async {
      await open(tester, 2);
      await tester.scrollUntilVisible(find.text('Moved'), 80, scrollable: find.byType(Scrollable).first);
      final ys = [for (final w in ['Spent', 'Received', 'Moved']) tester.getCenter(find.text(w)).dy.round()];
      expect(ys.toSet().length, 1, reason: 'one row: $ys');
    });

    testWidgets('2x: edit sheet reaches the payee field', (tester) async {
      await open(tester, 2, edit: txnRow('l3'));
      await reachable(tester, find.byKey(const Key('entryPayee')));
    });

    testWidgets('1x: the keypad is pinned, not in the scroll', (tester) async {
      await open(tester, 1);
      expect(find.byType(AmountKeypad), findsOneWidget);
      expect(find.byKey(const Key('scrollKeypad')), findsNothing);
      expect(find.descendant(of: find.byType(Scrollable).first, matching: find.byType(AmountKeypad)), findsNothing);
    });
  });
}
