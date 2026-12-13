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
        transactionsApiProvider.overrideWithValue(_Tx()),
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
    if (w.data != null) w.data!,
];

void main() {
  group('the receipt says what the web\'s says, in the same order', () {
    testWidgets('an expense captured from an SMS', (tester) async {
      await pump(tester, txn(note: 'Dinner', reviewStatus: 'confirmed', updatedAt: 3 * 60000));
      expect(
        texts(tester).where((t) => t != 'Transaction' && t != 'Done').toList(),
        [
          'Swiggy', 'Food', 'Spent', signedFigure('expense', 25000), 'Today, 2:32 pm',
          'Paid from', 'HDFC Savings', 'HDFC · •• 4321', '₹1,23,456.00',
          'Category', 'Food', 'Note', 'Dinner',
          'Added', 'Captured from SMS · HDFC',
          'Review', 'Confirmed',
          'Last changed', 'Today, 2:35 pm',
          'Reference', shortReference(id),
          'Edit', 'Add again', 'Delete',
        ],
      );
      expect(signedFigure('expense', 25000), '−₹250.00');
    });

    testWidgets('an income says Received in and is signed +', (tester) async {
      await pump(tester, txn(type: 'income', amount: 5000000, payee: null, source: 'manual'));
      final t = texts(tester);
      expect(t, containsAll(['Salary', 'Received', '+₹50,000.00', 'Received in', 'Added by you']));
      expect(t, isNot(contains('Note')), reason: 'a line with nothing to say is left out');
      expect(t, isNot(contains('Review')));
      expect(t, isNot(contains('Last changed')));
    });

    testWidgets('a transfer shows From and To, the card as owed, and no sign', (tester) async {
      await pump(tester, txn(type: 'transfer', amount: 100000, toAccountId: 'acc2', payee: null, source: 'manual'));
      final t = texts(tester);
      expect(t, containsAll(['Transfer', 'Between your accounts', 'Moved', '₹1,000.00', 'Moved between', 'From', 'To']));
      expect(t, contains('₹22,601.00 owed'), reason: 'a card\'s balance is owed, never a minus');
      expect(t, isNot(contains('Category')));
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
  });

  group('Hide balance', () {
    testWidgets('masks every amount, in text and for TalkBack', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, txn(), hidden: true);
      final all = texts(tester).join(' | ');
      expect(all, isNot(contains('250')));
      expect(all, isNot(contains('1,23,456')));
      expect(all, contains('₹ ••••'));
      expect(all, contains('••••'));
      final labels = [
        for (final n in tester.allWidgets.whereType<Semantics>())
          if (n.properties.label != null) n.properties.label!,
      ].join(' | ');
      expect(labels, contains('amount hidden'));
      expect(labels, contains('balance hidden'));
      expect(labels, isNot(contains('250 rupees')));
      handle.dispose();
    });
  });

  group('actions', () {
    testWidgets('Edit leads, then Add again, with Delete quiet below', (tester) async {
      await pump(tester, txn());
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.descendant(of: find.byType(FilledButton), matching: find.text('Edit')), findsOneWidget);
      expect(find.byKey(const Key('receiptConfirm')), findsNothing);
      for (final k in ['receiptEdit', 'receiptAddAgain', 'receiptDelete']) {
        expect(tester.getSize(find.byKey(Key(k))).height, greaterThanOrEqualTo(48), reason: k);
      }
    });

    testWidgets('a capture waiting for review leads with Confirm and Edit is secondary', (tester) async {
      final api = await pump(tester, txn(reviewStatus: 'unreviewed')) as _Api;
      expect(find.text('Waiting for you to confirm'), findsOneWidget);
      expect(find.descendant(of: find.byType(FilledButton), matching: find.text('Confirm')), findsOneWidget);
      expect(find.descendant(of: find.byType(OutlinedButton), matching: find.text('Edit')), findsOneWidget);
      await tester.tap(find.byKey(const Key('receiptConfirm')));
      await tester.pumpAndSettle();
      expect(api.calls, ['confirm:$id']);
      expect(find.text('Confirmed'), findsWidgets);
      expect(find.text('Waiting for you to confirm'), findsNothing);
      expect(find.byKey(const Key('receiptConfirm')), findsNothing, reason: 'Edit leads once it is confirmed');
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

    testWidgets('the reference copies the whole id', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await pump(tester, txn());
      await tester.tap(find.byTooltip('Copy reference'));
      await tester.pump();
      expect(copied, id);
      expect(find.byTooltip('Reference copied'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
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
