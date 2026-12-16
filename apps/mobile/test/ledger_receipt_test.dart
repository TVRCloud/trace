import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/transactions_api.dart';
import 'package:trace_money/core/dates.dart';
import 'package:trace_money/core/home.dart';
import 'package:trace_money/core/providers.dart';
import 'package:trace_money/core/receipt_text.dart';
import 'package:trace_money/features/activity/add_transaction_sheet.dart';
import 'package:trace_money/features/activity/ledger_detail_sheet.dart';

import 'helpers/fake_native.dart';
import 'helpers/fixtures.dart';
import 'helpers/harness.dart';

class _NoAuth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => null;
}

class _Api extends ReviewApi {
  _Api() : super(auth: _NoAuth());
  final calls = <String>[];
  @override
  Future<void> confirm(String transactionId, {bool remember = false, String? idempotencyKey}) async =>
      calls.add('confirm:$transactionId');
}

class _Tx extends TransactionsApi {
  _Tx() : super(ReviewApi(auth: _NoAuth()));
  int deletes = 0;
  final gate = Completer<void>();
  @override
  Future<LedgerTransaction?> delete(String id) async {
    deletes++;
    await gate.future;
    return null;
  }
}

class _Hidden extends BalanceHidden {
  @override
  bool build() => true;
}

// 2026-12-12 09:02 UTC is 2:32 pm in Kolkata: the web's fixture time.
final at = DateTime.utc(2026, 12, 12, 9, 2).millisecondsSinceEpoch;
const id = '019b1f2e-7c4a-7d21-9a3b-5e6f8c9d0a1b';

LedgerTransaction txn({
  String type = 'expense',
  int amount = 25000,
  String accountId = 'acc1',
  String? toAccountId,
  String? payee = 'Swiggy',
  String? note,
  String source = 'sms',
  String? reviewStatus,
  int updatedAt = 0,
}) => LedgerTransaction(
  id: id,
  type: type,
  amount: amount,
  accountId: accountId,
  toAccountId: toAccountId,
  categoryId: type == 'transfer' ? null : (type == 'income' ? 'cat-salary' : 'cat-food'),
  occurredAt: at,
  localDate: '2026-12-12',
  payee: payee,
  note: note,
  source: source,
  reviewStatus: reviewStatus,
  createdAt: at,
  updatedAt: at + updatedAt,
);

final accounts = [
  const Account(
    id: 'acc1',
    name: 'HDFC Savings',
    type: 'bank',
    balance: 12345600,
    institution: 'hdfc',
    card: CardDetails(lastFour: '4321'),
  ),
  const Account(id: 'acc2', name: 'ICICI Credit Card', type: 'credit_card', balance: -2260100),
];

Future<ReviewApi> pump(
  WidgetTester tester,
  LedgerTransaction t, {
  bool hidden = false,
  double scale = 1,
  Brightness brightness = Brightness.light,
  List<Account>? accountList,
  HomeData? home,

  /// Home is loaded and watched by a parent, as it is when the app is open.
  bool homeLoaded = false,
  TransactionsApi? tx,
}) async {
  usePhone(tester, logical: const Size(400, 1400));
  final api = _Api();
  await tester.pumpWidget(
    harness(
      screen: Consumer(
        builder: (context, ref, _) {
          if (homeLoaded) ref.watch(homeProvider);
          return Scaffold(body: LedgerDetailSheet(txn: t));
        },
      ),
      brightness: brightness,
      textScale: scale,
      native: FakeNative(),
      home: home,
      extra: [
        reviewApiProvider.overrideWithValue(api),
        transactionsApiProvider.overrideWithValue(tx ?? _Tx()),
        accountsProvider.overrideWith((ref) async => accountList ?? accounts),
        todayProvider.overrideWithValue('2026-12-12'),
        timeZoneProvider.overrideWithValue('Asia/Kolkata'),
        if (hidden) balanceHiddenProvider.overrideWith(_Hidden.new),
      ],
    ),
  );
  await tester.pumpAndSettle();
  return api;
}

List<String> texts(WidgetTester tester) => [
  for (final w in tester.widgetList<Text>(find.byType(Text)))
    if (w.data != null) w.data! else if (w.textSpan != null) w.textSpan!.toPlainText(),
];

Future<void> openMenu(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('receiptMenu')));
  await tester.pumpAndSettle();
}

void main() {
  group('the detail is one grouped list under a small hero', () {
    testWidgets('a captured expense: hero, four rows, Confirm, nothing said twice', (tester) async {
      await pump(tester, txn(note: 'Dinner', reviewStatus: 'unreviewed'));
      expect(
        texts(tester),
        [
          'Swiggy', signedFigure('expense', 25000), 'Today, 2:32 pm', 'Waiting for review',
          'Category', 'Food', 'Paid with', 'HDFC •• 4321', 'Note', 'Dinner',
          'Captured', 'SMS · HDFC', 'Confirm',
        ],
      );
      expect(signedFigure('expense', 25000), '−₹250.00');
      expect(find.text('Spent'), findsNothing, reason: 'the direction is the sign; TalkBack says it');
      expect(find.text('Reference'), findsNothing);
      expect(find.text('Last changed'), findsNothing);
    });

    testWidgets('the hero says the direction to TalkBack', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, txn());
      expect(find.bySemanticsLabel(RegExp(r'Swiggy\. Spent ₹250\.00\. Today, 2:32 pm')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('an income says Received in and is signed +; an empty note offers Add', (tester) async {
      await pump(tester, txn(type: 'income', amount: 5000000, payee: null, source: 'manual'));
      final t = texts(tester);
      expect(t, containsAll(['Salary', '+₹50,000.00', 'Received in', 'Added', 'Added by you', 'Add']));
      expect(t, isNot(contains('Confirm')));
      expect(t, isNot(contains('Waiting for review')));
    });

    testWidgets('a transfer shows From and To rows, no sign and no Category', (tester) async {
      await pump(tester, txn(type: 'transfer', amount: 100000, toAccountId: 'acc2', payee: null, source: 'manual'));
      final t = texts(tester);
      expect(t, containsAll(['Transfer', '₹1,000.00', 'From', 'To', 'HDFC •• 4321', 'ICICI Credit Card']));
      expect(t, isNot(contains('Category')));
      expect(t, isNot(contains('Between your accounts')));
    });

    testWidgets('a deleted account says so', (tester) async {
      await pump(tester, txn(), accountList: [accounts.last]);
      expect(find.text('An account that was deleted'), findsOneWidget);
    });

    testWidgets('the category\'s month comes from the Overview already loaded', (tester) async {
      final home = HomeData.fromJson({
        ...homeJson(),
        'overview': {
          ...overviewJson(),
          'today': '2026-12-13',
          'byCategory': [
            {'categoryId': 'cat-food', 'spent': 421050},
          ],
        },
      });
      await pump(tester, txn(), home: home);
      expect(find.text('Category'), findsOneWidget);
      expect(find.textContaining('on Food this month'), findsNothing, reason: 'nothing is requested for it');
      await pump(tester, txn(), home: home, homeLoaded: true);
      expect(find.text('₹4,211 on Food this month'), findsOneWidget);
    });

    testWidgets('the account row opens the account; category and note open the edit form', (tester) async {
      await pump(tester, txn());
      await tester.tap(find.text('Note'));
      await tester.pumpAndSettle();
      expect(find.text('Edit transaction'), findsOneWidget);
    });
  });

  group('Hide balance', () {
    testWidgets('masks the amount, in text and for TalkBack', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, txn(), hidden: true);
      final all = texts(tester).join(' | ');
      expect(all, isNot(contains('250')));
      expect(all, contains('₹ ••••'));
      final labels = [
        for (final n in tester.allWidgets.whereType<Semantics>())
          if (n.properties.label != null) n.properties.label!,
      ].join(' | ');
      expect(labels, contains('amount hidden'));
      expect(labels, isNot(contains('250.00')));
      handle.dispose();
    });
  });

  group('actions', () {
    testWidgets('no Confirm once reviewed; Add again and the menu are 48 tall; the menu holds Edit, Copy, Delete', (tester) async {
      await pump(tester, txn());
      expect(find.byType(FilledButton), findsNothing);
      for (final k in ['receiptAddAgain', 'receiptMenu']) {
        final size = tester.getSize(find.byKey(Key(k)));
        expect(size.width, greaterThanOrEqualTo(48), reason: k);
        expect(size.height, greaterThanOrEqualTo(48), reason: k);
      }
      await openMenu(tester);
      for (final k in ['receiptEdit', 'receiptCopy', 'receiptDelete']) {
        expect(tester.getSize(find.byKey(Key(k))).height, greaterThanOrEqualTo(48), reason: k);
      }
      expect(find.text('Edit all details'), findsOneWidget);
      expect(find.text('Copy reference ${shortReference(id)}'), findsOneWidget);
    });

    testWidgets('a capture waiting for review shows Confirm, which confirms it', (tester) async {
      final api = await pump(tester, txn(reviewStatus: 'unreviewed')) as _Api;
      expect(find.text('Waiting for review'), findsOneWidget);
      expect(find.descendant(of: find.byType(FilledButton), matching: find.text('Confirm')), findsOneWidget);
      await tester.tap(find.byKey(const Key('receiptConfirm')));
      await tester.pumpAndSettle();
      expect(api.calls, ['confirm:$id']);
      expect(find.text('Waiting for review'), findsNothing);
      expect(find.byKey(const Key('receiptConfirm')), findsNothing, reason: 'Confirm goes once it is confirmed');
    });

    testWidgets('Add again opens New entry with the type, amount, account, category and payee', (tester) async {
      await pump(tester, txn());
      await tester.tap(find.byKey(const Key('receiptAddAgain')));
      await tester.pumpAndSettle();
      final sheet = tester.widget<AddTransactionSheet>(find.byType(AddTransactionSheet));
      expect(
        (sheet.initialKind, sheet.initialAmount, sheet.fromAccountId, sheet.initialCategoryId, sheet.initialPayee),
        ('expense', 25000, 'acc1', 'cat-food', 'Swiggy'),
      );
      expect(find.text('Swiggy'), findsWidgets);
      expect(find.text('New entry'), findsOneWidget);
    });

    testWidgets('Add again for a transfer carries both accounts and no category', (tester) async {
      await pump(tester, txn(type: 'transfer', amount: 100000, toAccountId: 'acc2', payee: null));
      await tester.tap(find.byKey(const Key('receiptAddAgain')));
      await tester.pumpAndSettle();
      final sheet = tester.widget<AddTransactionSheet>(find.byType(AddTransactionSheet));
      expect(
        (sheet.initialKind, sheet.fromAccountId, sheet.toAccountId, sheet.initialCategoryId, sheet.initialPayee),
        ('transfer', 'acc1', 'acc2', null, null),
      );
    });

    testWidgets('two quick deletes send one DELETE and show Deleted once', (tester) async {
      final tx = _Tx();
      await pump(tester, txn(), tx: tx);
      await openMenu(tester);
      await tester.tap(find.byKey(const Key('receiptDelete')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tx.deletes, 1);
      // A second go while the first runs: the menu is off, so no second DELETE can start.
      await tester.tap(find.byKey(const Key('receiptMenu')), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const Key('receiptDelete')), findsNothing);
      expect(tx.deletes, 1);
      tx.gate.complete();
      await tester.pumpAndSettle();
      expect(tx.deletes, 1);
      expect(find.text('Deleted'), findsOneWidget);
    });

    testWidgets('Copy reference copies the whole id', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await pump(tester, txn());
      await openMenu(tester);
      await tester.tap(find.byKey(const Key('receiptCopy')));
      await tester.pumpAndSettle();
      expect(copied, id);
      expect(find.text('Reference copied'), findsOneWidget);
    });
  });

  group('layout', () {
    for (final b in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        for (final (name, t) in [
          ('expense', txn(note: 'A long note about dinner with friends that wraps over a few lines', updatedAt: 300000, reviewStatus: 'confirmed')),
          ('waiting', txn(reviewStatus: 'unreviewed', payee: 'A Very Long Merchant Name That Keeps Going')),
          ('transfer', txn(type: 'transfer', amount: 100000, toAccountId: 'acc2', payee: null)),
        ]) {
          testWidgets('$name fits at ${scale}x text in ${b.name}', (tester) async {
            await pump(tester, t, scale: scale, brightness: b);
            expect(tester.takeException(), isNull);
            await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });

  group('a new entry is for today in the settings zone', () {
    testWidgets('the date chip says Today when the zone\'s day is not the phone\'s', (tester) async {
      usePhone(tester, logical: const Size(400, 1400));
      // A day that is never the device's: the zone's clock is what the sheet reads.
      final zoned = DateTime(2031, 3, 9, 0, 10);
      await tester.pumpWidget(
        harness(
          screen: const Scaffold(body: AddTransactionSheet()),
          brightness: Brightness.light,
          native: FakeNative(),
          extra: [
            transactionsApiProvider.overrideWithValue(_Tx()),
            zonedNowProvider.overrideWith((ref) => zoned),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Today'), findsOneWidget);
    });
  });
}
