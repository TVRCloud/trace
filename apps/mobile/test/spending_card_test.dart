import 'package:trace_money/features/home/spending_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';
import 'helpers/harness.dart';

const _rows = [
  (category: 'food', total: 1250000),
  (category: 'shopping', total: 820000),
  (category: 'transport', total: 410000),
  (category: 'bills', total: 260000),
  (category: 'health', total: 90000),
  (category: 'fuel', total: 40000),
];

Widget _card(Brightness b, double scale, {bool hidden = false, int maxRows = 4}) => harness(
  screen: Scaffold(
    body: SingleChildScrollView(
      child: SpendingCard(byCategory: _rows, hidden: hidden, maxRows: maxRows),
    ),
  ),
  brightness: b,
  textScale: scale,
  native: FakeNative(),
);

void main() {
  for (final b in Brightness.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('fits in ${b.name} at ${scale}x text', (tester) async {
        usePhone(tester, logical: const Size(360, 1600));
        await tester.pumpWidget(_card(b, scale));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Spent this month'), findsOneWidget);
        expect(find.text('Food'), findsOneWidget);
        expect(find.text('Everything else'), findsOneWidget);
      });
    }
  }

  testWidgets('amounts are right-aligned on one edge', (tester) async {
    usePhone(tester, logical: const Size(360, 1600));
    await tester.pumpWidget(_card(Brightness.light, 1));
    await tester.pumpAndSettle();
    final edges = [for (final t in ['₹12,500', '₹8,200', '₹4,100']) tester.getTopRight(find.text(t)).dx];
    expect(edges.every((e) => (e - edges.first).abs() < 0.5), isTrue, reason: '$edges');
  });

  testWidgets('hidden balance masks every amount', (tester) async {
    usePhone(tester, logical: const Size(360, 1600));
    await tester.pumpWidget(_card(Brightness.light, 1, hidden: true));
    await tester.pumpAndSettle();
    expect(find.textContaining('₹'), findsNothing);
    expect(find.text('••••'), findsWidgets);
  });

  testWidgets('no "Everything else" row when every category is shown', (tester) async {
    usePhone(tester, logical: const Size(360, 1600));
    await tester.pumpWidget(_card(Brightness.light, 1, maxRows: 12));
    await tester.pumpAndSettle();
    expect(find.text('Everything else'), findsNothing);
  });
}
