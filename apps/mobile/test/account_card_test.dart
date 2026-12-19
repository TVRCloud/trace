import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/features/home/account_card.dart';
import 'package:trace_money/features/home/account_card_art.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/harness.dart';

const _visa = Account(
  id: 'c',
  name: 'Travel card',
  type: 'credit_card',
  balance: -450000,
  card: CardDetails(network: 'visa', lastFour: '4821'),
);
const _bank = Account(
  id: 'b',
  name: 'HDFC Bank',
  type: 'bank',
  balance: 12345600,
  matchDigits: ['1234'],
);
const _all = [
  _visa,
  _bank,
  Account(id: 's', name: 'Savings', type: 'savings', balance: 100),
  Account(id: 'x', name: 'Cash', type: 'cash', balance: 100),
  Account(id: 'w', name: 'Wallet', type: 'wallet', balance: 100),
  Account(id: 'i', name: 'Stocks', type: 'investment', balance: 100),
  Account(id: 'l', name: 'Loan', type: 'loan', balance: -100),
];

void main() {
  test('type picks a face; plastic faces get chip and contactless', () {
    expect(cardFaceOf('credit_card'), CardFace.credit);
    expect(cardFaceOf('credit'), CardFace.credit);
    expect(cardFaceOf('bank'), CardFace.debit);
    expect(cardFaceOf('loan'), CardFace.plain);
    expect(
      CardFace.credit.isPlastic &&
          CardFace.debit.isPlastic &&
          CardFace.savings.isPlastic,
      isTrue,
    );
    expect(CardFace.cash.isPlastic, isFalse);
  });

  test(
    'last four comes from creditMeta first, then smsLastFour, else null',
    () {
      expect(_visa.lastFour, '4821');
      expect(_bank.lastFour, '1234');
      expect(const Account(id: 'z', name: 'n', type: 'cash').lastFour, isNull);
    },
  );

  test('a card on a shared limit draws the line figure instead of its own balance', () {
    const own = AccountCard(account: _visa, hidden: false, balance: -71900);
    expect(own.semanticsLabel, contains('₹719'));
    expect(own.semanticsLabel, isNot(contains('₹4,500')));
    expect(const AccountCard(account: _visa, hidden: false).semanticsLabel, contains('₹4,500'));
  });

  test('semantics label shows last four but never hides the type', () {
    const card = AccountCard(account: _visa, hidden: true);
    expect(
      card.semanticsLabel,
      'Credit card Travel card ending 4821, balance hidden',
    );
  });

  for (final b in Brightness.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'every face renders without overflow · ${b.name} · text x$scale',
        (tester) async {
          usePhone(tester);
          await tester.pumpWidget(
            harness(
              screen: Scaffold(
                body: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final a in _all)
                      AccountCard(account: a, hidden: false),
                  ],
                ),
              ),
              brightness: b,
              textScale: scale,
            ),
          );
          await tester.pump(const Duration(milliseconds: 600));
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('hide masks balance and card number', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(
      harness(
        screen: const Scaffold(body: AccountCard(account: _visa, hidden: true)),
        brightness: Brightness.dark,
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('•••• ••••'), findsOneWidget);
    expect(find.textContaining('4821'), findsNothing);
    await tester.pumpWidget(
      harness(
        screen: const Scaffold(
          body: AccountCard(account: _visa, hidden: false),
        ),
        brightness: Brightness.dark,
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('•••• 4821'), findsOneWidget);
  });

  testWidgets('showBalance: false leaves the figure off the art and keeps the network mark (card detail, audit H14)', (tester) async {
    usePhone(tester);
    Future<void> show(bool balance) async {
      await tester.pumpWidget(
        harness(
          screen: Scaffold(body: AccountCard(account: _visa, hidden: false, showBalance: balance)),
          brightness: Brightness.light,
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
    }

    await show(true);
    expect(find.textContaining('4,500'), findsOneWidget);
    expect(find.byType(NetworkMark), findsOneWidget);
    await show(false);
    expect(find.textContaining('4,500'), findsNothing);
    expect(find.byType(NetworkMark), findsOneWidget);
    expect(find.text('Travel card'), findsOneWidget);
    const quiet = AccountCard(account: _visa, hidden: false, showBalance: false);
    expect(quiet.semanticsLabel, 'Credit card Travel card ending 4821');
    expect(const AccountCard(account: _visa, hidden: false).semanticsLabel, contains('4,500'));
  });
}
