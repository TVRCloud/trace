import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/features/home/month_sheet.dart';
import 'package:trace_money/theme/app_theme.dart';

Account card(String id, int balance, {String? line}) => Account(
  id: id,
  name: id.toUpperCase(),
  type: 'credit_card',
  balance: balance,
  card: CardDetails(creditLimit: 3000000, creditLineId: line, billDay: 5, dueDay: 25),
);

Future<void> pump(WidgetTester tester, List<Account> accounts, {bool hidden = false}) => tester.pumpWidget(
  MaterialApp(
    theme: buildTheme(Brightness.light),
    home: Scaffold(
      body: MonthSheet(summary: Summary(accounts: accounts), byCategory: const [], hidden: hidden),
    ),
  ),
);

void main() {
  testWidgets('cards on a shared line show what the line owes, not one card in credit', (tester) async {
    // A paid the whole bill (own balance +5,000 in credit), B owes 12,190: the line owes 7,190.
    await pump(tester, [card('a', 500000, line: 'L'), card('b', -1219000, line: 'L')]);
    expect(find.text('₹7,190 owed'), findsNWidgets(2));
    expect(find.textContaining('in credit'), findsNothing);
  });

  testWidgets('a single card with no shared line is unchanged', (tester) async {
    await pump(tester, [card('a', 500000), card('b', -1219000)]);
    expect(find.text('₹5,000 in credit'), findsOneWidget);
    expect(find.text('₹12,190 owed'), findsOneWidget);
  });

  testWidgets('Hide balance masks the figures', (tester) async {
    await pump(tester, [card('a', 500000, line: 'L'), card('b', -1219000, line: 'L')], hidden: true);
    expect(find.text('••••'), findsWidgets);
    expect(find.textContaining('owed'), findsNothing);
  });
}
