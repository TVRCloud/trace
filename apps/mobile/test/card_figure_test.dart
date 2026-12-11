import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/credit_cards.dart';
import 'package:trace_money/core/money.dart';
import 'package:trace_money/core/money_display.dart';
import 'package:trace_money/features/credit_cards/credit_cards_screen.dart' show CardTile;
import 'package:trace_money/features/home/account_card.dart';
import 'package:trace_money/shared/account_picker.dart';

import 'helpers/harness.dart';

/// Every card figure goes through `cardFigure`: a plain amount and "owed" / "in credit", never a minus or "−₹0".
void main() {
  setUp(() => useBaseCurrency('INR'));

  Account card(int balance) => Account(
    id: 'c',
    name: 'HDFC Regalia',
    type: 'credit_card',
    balance: balance,
    card: const CardDetails(network: 'visa', lastFour: '4242', creditLimit: 3000000),
  );

  test('balanceText reads a card as owed and anything else signed', () {
    expect(balanceText(-2260100, credit: true), '₹22,601.00 owed');
    expect(balanceText(50000, credit: true), '₹500.00 in credit');
    expect(balanceText(0, credit: true), '₹0.00');
    expect(balanceText(-10000, credit: false), '−₹100.00');
    expect(spokenBalance(-2260100, credit: true), '22,601 rupees owed');
  });

  for (final (b, scale) in variants) {
    testWidgets('the card face says owed, with no minus (${b.name}, ${scale}x)', (tester) async {
      usePhone(tester);
      final face = AccountCard(account: card(-2260100), hidden: false);
      await tester.pumpWidget(harness(screen: Scaffold(body: Center(child: face)), brightness: b, textScale: scale));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('₹22,601.00', findRichText: true), findsOneWidget);
      expect(find.textContaining('owed', findRichText: true), findsOneWidget);
      expect(find.textContaining('−', findRichText: true), findsNothing);
      expect(face.semanticsLabel, contains('₹22,601.00 owed'));
    });

    testWidgets('the picker row and the cards tile say owed (${b.name}, ${scale}x)', (tester) async {
      usePhone(tester);
      await tester.pumpWidget(
        harness(
          screen: Scaffold(
            body: ListView(
              children: [
                AccountPickRow(account: card(-2260100), hidden: false, selected: false, onTap: () {}),
                CardTile(
                  card: CardSummary(account: card(-2260100), today: DateTime(2026, 12, 11)),
                  hidden: false,
                  onTap: () {},
                ),
              ],
            ),
          ),
          brightness: b,
          textScale: scale,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('₹22,601.00 owed'), findsOneWidget);
      expect(find.text('₹22,601'), findsOneWidget, reason: 'the tile shows whole rupees');
      expect(find.text('owed'), findsOneWidget);
      expect(find.textContaining('75% of ₹30,000 used'), findsOneWidget);
    });
  }

  testWidgets('a card in credit and a settled card', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(
      harness(
        screen: Scaffold(
          body: ListView(
            children: [
              AccountPickRow(account: card(50000), hidden: false, selected: false, onTap: () {}),
              AccountPickRow(account: card(-0), hidden: false, selected: false, onTap: () {}),
            ],
          ),
        ),
        brightness: Brightness.light,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('₹500.00 in credit'), findsOneWidget);
    expect(find.text('₹0.00'), findsOneWidget);
  });
}
