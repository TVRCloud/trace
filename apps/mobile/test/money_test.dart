import 'package:trace_money/core/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatPaise', () {
    test('rupees and paise with Indian grouping', () {
      expect(formatPaise(0), '₹0.00');
      expect(formatPaise(5), '₹0.05');
      expect(formatPaise(25000), '₹250.00');
      expect(formatPaise(125050), '₹1,250.50');
      expect(formatPaise(10000000), '₹1,00,000.00');
      expect(formatPaise(12345678901), '₹12,34,56,789.01');
    });

    test('negative', () => expect(formatPaise(-25099), '−₹250.99'));

    test('signed never relies on colour', () {
      expect(formatSignedPaise(25000, isCredit: true), '+₹250.00');
      expect(formatSignedPaise(25000, isCredit: false), '−₹250.00');
      expect(formatSignedPaise(-25000, isCredit: false), '−₹250.00');
    });
  });

  group('spoken', () {
    test('rupees and paise words', () {
      expect(spokenPaise(25000), '250 rupees');
      expect(spokenPaise(100), '1 rupee');
      expect(spokenPaise(25050), '250 rupees 50 paise');
      expect(spokenPaise(101), '1 rupee 1 paisa');
      expect(spokenPaise(10000000), '1,00,000 rupees');
    });

    test('TalkBack label', () {
      expect(amountSemantics(paise: 25000, isCredit: false, counterparty: 'Swiggy'), 'Spent, 250 rupees, Swiggy');
      expect(amountSemantics(paise: 5000000, isCredit: true), 'Received, 50,000 rupees');
    });
  });

  group('parseRupeesToPaise', () {
    test('valid input', () {
      expect(parseRupeesToPaise('250'), 25000);
      expect(parseRupeesToPaise('250.5'), 25050);
      expect(parseRupeesToPaise('250.05'), 25005);
      expect(parseRupeesToPaise('1,250.50'), 125050);
      expect(parseRupeesToPaise(' ₹ 99 '), 9900);
    });
    test('rejects bad input', () {
      for (final s in ['', 'abc', '0', '0.00', '-5', '1.234', '1e3', '12.']) {
        expect(parseRupeesToPaise(s), isNull, reason: s);
      }
    });
    test('round trip', () {
      for (final p in [1, 99, 100, 25050, 123456789]) {
        expect(parseRupeesToPaise(paiseToInput(p)), p);
      }
    });
  });
}
