import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/money.dart';
import 'package:trace_money/core/money_display.dart';

/// The web and the app must show every amount the same way: `packages/shared/src/money-golden.json` lists inputs and
/// the strings the web's `formatMoney` and `cardFigure` give, and the Dart helpers must give the very same strings.
void main() {
  final golden = jsonDecode(File('../../packages/shared/src/money-golden.json').readAsStringSync()) as Map<String, dynamic>;

  setUp(() => useBaseCurrency(golden['currency'] as String));

  String stateName(CardFigureState s) => switch (s) {
    CardFigureState.owed => 'owed',
    CardFigureState.inCredit => 'in_credit',
    CardFigureState.settled => 'settled',
  };

  test('the golden file has cases for both helpers', () {
    expect((golden['formatMoney'] as List).length, greaterThan(20));
    expect((golden['cardFigure'] as List).length, greaterThan(20));
  });

  group('formatMoney', () {
    for (final c in (golden['formatMoney'] as List).cast<Map<String, dynamic>>()) {
      final paise = (c['paise'] as num).toInt();
      final whole = c['whole'] as bool;
      test('$paise, whole $whole is ${c['expected']}', () {
        expect(whole ? formatRupees(paise) : formatPaise(paise), c['expected']);
      });
    }
  });

  group('cardFigure', () {
    for (final c in (golden['cardFigure'] as List).cast<Map<String, dynamic>>()) {
      final balance = (c['balance'] as num).toInt();
      final whole = c['whole'] as bool;
      // The app deliberately differs from the shared golden for a non-zero card balance that would round to ₹0: it keeps
      // its paise and is never settled (`wholeOrSmall`, covered in test/formats_type_test.dart). The web follows later.
      if (whole && balance != 0 && balance.abs() < 50) continue;
      test('$balance, whole $whole is ${c['text']}', () {
        final f = cardFigure(balance, whole: whole);
        expect(f.amount, c['amount']);
        expect(stateName(f.state), c['state']);
        expect(f.text, c['text']);
      });
    }
  });
}
