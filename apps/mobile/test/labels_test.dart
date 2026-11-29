import 'package:trace_money/core/balance_preview.dart';
import 'package:trace_money/core/labels.dart';
import 'package:trace_money/features/settings/battery_screen.dart';
import 'package:trace_money/features/settings/sender_allowlist_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_native.dart';

void main() {
  test('outcome chips', () {
    expect(outcomeFor(entry(id: 'a', local: 'held', server: null)).label, 'Waiting for SMS');
    expect(outcomeFor(entry(id: 'a', local: 'ready', server: null)).label, 'Waiting for network');
    expect(outcomeFor(entry(id: 'a', local: 'merged_into_sms', server: null)).label, 'Merged into SMS');
    expect(outcomeFor(entry(id: 'a', local: 'failed', server: null)).label, 'Not sent');
    expect(outcomeFor(entry(id: 'a', server: 'created')).label, 'Added');
    expect(outcomeFor(entry(id: 'a', server: 'updated')).label, 'Updated from SMS');
    expect(outcomeFor(entry(id: 'a', server: 'queued', reason: 'possible_duplicate')).label, 'Needs review');
    expect(outcomeFor(entry(id: 'a', server: 'queued', reason: 'source_conflict')).label, 'Needs review');
    expect(outcomeFor(entry(id: 'a', server: 'queued', reason: 'no_matching_account')).label, "Couldn't match");
    expect(outcomeFor(entry(id: 'a', server: 'queued', reason: 'unparsed')).label, "Couldn't match");
    expect(outcomeFor(entry(id: 'a', server: 'pending', reason: 'waiting_for_sms')).label, 'Waiting for SMS');
    expect(outcomeFor(entry(id: 'a', server: 'duplicate')).label, 'Duplicate');
    expect(outcomeFor(entry(id: 'a', server: 'ignored', reason: 'otp')).label, 'Ignored');
  });

  test('source banner copy', () {
    expect(sourceBanner('sms').text, 'Values from SMS (source of truth)');
    expect(sourceBanner('sms').primary, isTrue);
    expect(sourceBanner('notification').text, 'Values from app notification — SMS not received yet, please verify');
    expect(sourceBanner('notification').primary, isFalse);
  });

  group('balance preview', () {
    test('amount up on an expense lowers the balance by the difference', () {
      expect(
        previewBalance(oldAccountId: 'a', oldType: 'expense', oldAmount: 25000, newAccountId: 'a', newType: 'expense', newAmount: 45000),
        [const BalanceChange('a', -20000)],
      );
    });
    test('expense to income flips twice the amount', () {
      expect(
        previewBalance(oldAccountId: 'a', oldType: 'expense', oldAmount: 25000, newAccountId: 'a', newType: 'income', newAmount: 25000),
        [const BalanceChange('a', 50000)],
      );
    });
    test('account move reverses on old, applies on new', () {
      expect(
        previewBalance(oldAccountId: 'a', oldType: 'expense', oldAmount: 25000, newAccountId: 'b', newType: 'expense', newAmount: 25000),
        [const BalanceChange('a', 25000), const BalanceChange('b', -25000)],
      );
    });
    test('no money change', () {
      expect(
        previewBalance(oldAccountId: 'a', oldType: 'expense', oldAmount: 25000, newAccountId: 'a', newType: 'expense', newAmount: 25000),
        isEmpty,
      );
    });
  });

  test('sender allowlist validation', () {
    expect(validateSender('hdfcbk'), isNull);
    expect(validateSender('VM-HDFCBK'), isNull);
    expect(validateSender('+919876543210'), isNotNull);
    expect(validateSender('9876543210'), isNotNull);
    expect(validateSender('ab'), isNotNull);
    expect(validateSender('HDFC BK'), isNotNull);
  });

  test('OEM battery guidance', () {
    expect(oemSteps('Xiaomi').first, contains('Autostart'));
    expect(oemSteps('samsung').first, contains('Sleeping apps'));
    expect(oemSteps('google'), hasLength(1));
  });
}
