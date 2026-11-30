import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/mask_message.dart';

void main() {
  test('hides the balance but keeps the amount of the payment', () {
    final out = maskMessage('Rs 250.00 debited from A/c XX1234 to swiggy. Avl Bal Rs 12,345.67');
    expect(out, contains('Rs 250.00'));
    expect(out, isNot(contains('12,345')));
    expect(out, contains('Avl Bal <hidden>'));
  });

  test('hides the digits after a masked account or card', () {
    expect(maskMessage('card ending 4821 used'), isNot(contains('4821')));
    expect(maskMessage('A/c XX1234 debited'), isNot(contains('1234')));
    expect(maskMessage('A/c ****9876 credited'), isNot(contains('9876')));
    expect(maskMessage('A/c XX1234 debited'), contains('XX••••'));
  });

  test('hides balances worded in other ways', () {
    expect(maskMessage('balance of Rs 12,345.67'), isNot(contains('12,345')));
    expect(maskMessage('balance in your account is INR 500'), isNot(contains('500')));
  });

  test('hides numbers written with spaces or dashes', () {
    final out = maskMessage('card 4111 1111 1111 1111 and +91 98765 43210 and 1234-5678-9012');
    expect(out, isNot(contains('4111')));
    expect(out, isNot(contains('98765')));
    expect(out, isNot(contains('5678')));
    expect(maskMessage('on 26-09-2026 paid Rs 4,200'), contains('26-09-2026'));
  });

  test('hides long numbers: references, phone numbers, account numbers', () {
    final out = maskMessage('UPI Ref 426912345678 to 9876543210, a/c 123456789012');
    expect(out, isNot(contains('426912345678')));
    expect(out, isNot(contains('9876543210')));
    expect(out, isNot(contains('123456789012')));
    expect(out, contains('<number>'));
  });

  test('hides one-time codes', () {
    expect(maskMessage('Your OTP is 482913. Do not share'), isNot(contains('482913')));
    expect(maskMessage('CVV 123 and PIN: 4455'), isNot(contains('4455')));
    expect(maskMessage('CVV 123 and PIN: 4455'), isNot(contains('123')));
    expect(maskMessage('OTP for txn of INR 500.00 at AMAZON is 123456'), isNot(contains('123456')));
  });

  test('leaves ordinary wording alone', () {
    const plain = 'Your statement is ready, total due Rs 4,200 by 05 Oct';
    expect(maskMessage(plain), plain);
  });
}
