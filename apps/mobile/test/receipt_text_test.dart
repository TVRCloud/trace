import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/api/overview_api.dart';
import 'package:trace_money/core/receipt_text.dart';

import 'helpers/fixtures.dart';

// The strings below are the ones in apps/web/src/features/transactions/utils/transaction-view.test.ts.
// 2026-12-12 09:02 UTC = 2:32 pm in Kolkata.
final at = DateTime.utc(2026, 12, 12, 9, 2).millisecondsSinceEpoch;

LedgerTransaction row({
  String type = 'expense',
  int amount = 25000,
  String? categoryId = 'food',
  String localDate = '2026-12-02',
  int createdAt = 0,
  int updatedAt = 0,
  String? payee,
}) => LedgerTransaction(
  id: 't',
  type: type,
  amount: amount,
  accountId: 'bank',
  categoryId: categoryId,
  occurredAt: at,
  localDate: localDate,
  createdAt: createdAt,
  updatedAt: updatedAt,
  payee: payee,
);

void main() {
  test('signedFigure says the direction with a sign, the U+2212 minus for spending', () {
    expect(signedFigure('expense', 265100), '−₹2,651.00');
    expect(signedFigure('income', 5000000), '+₹50,000.00');
    expect(signedFigure('transfer', 100), '₹1.00');
  });

  test('every direction is named in words', () {
    expect([for (final t in ['expense', 'income', 'transfer']) directionWord(t)], ['Spent', 'Received', 'Moved']);
    expect([for (final t in ['expense', 'income', 'transfer']) accountLabel(t)], ['Paid with', 'Received in', 'From']);
  });

  test('whenText puts the day first: Today, Yesterday, or the date', () {
    expect(whenText('2026-12-12', at, '2026-12-12', 'Asia/Kolkata'), 'Today, 2:32 pm');
    expect(whenText('2026-12-12', at, '2026-12-13', 'Asia/Kolkata'), 'Yesterday, 2:32 pm');
    expect(whenText('2026-11-28', at, '2026-12-13', 'Asia/Kolkata'), '28 November, 2:32 pm');
    expect(whenText('2025-11-28', at, '2026-12-13', 'Asia/Kolkata'), '28 November 2025, 2:32 pm');
    expect(whenText('2026-12-12', at, '2026-12-12', 'UTC'), 'Today, 9:02 am');
  });

  test('momentText reads a moment day first, in the person\'s zone', () {
    expect(momentText(at, '2026-12-12', 'Asia/Kolkata'), 'Today, 2:32 pm');
    final late = DateTime.utc(2026, 12, 12, 20).millisecondsSinceEpoch;
    expect(momentText(late, '2026-12-13', 'Asia/Kolkata'), 'Today, 1:30 am');
  });

  test('sourceText names the capture channel and the bank', () {
    expect(sourceText('sms', bank: 'HDFC'), 'Captured from SMS · HDFC');
    expect(sourceText('notification'), 'Captured from a bank notification');
    expect(sourceText('manual', bank: 'HDFC'), 'Added by you');
  });

  group('categoryMonthText', () {
    final overview = Overview.fromJson({
      ...overviewJson(),
      'today': '2026-12-13',
      'byCategory': [
        {'categoryId': 'food', 'spent': 421050},
      ],
    });
    test('gives the category\'s month so far from the loaded Overview', () {
      expect(categoryMonthText(overview, row(), 'Food'), '₹4,211 on Food this month');
    });
    test('says nothing without the Overview, for another month, income, or no spending', () {
      expect(categoryMonthText(null, row(), 'Food'), isNull);
      expect(categoryMonthText(overview, row(localDate: '2026-11-30'), 'Food'), isNull);
      expect(categoryMonthText(overview, row(type: 'income'), 'Food'), isNull);
      expect(categoryMonthText(overview, row(categoryId: 'fuel'), 'Fuel'), isNull);
    });
    test('hides the figure while Hide balance is on', () {
      expect(categoryMonthText(overview, row(), 'Food', hidden: true), '₹ •••• on Food this month');
    });
  });

  test('shortReference shows the id\'s last 8 characters; wasEdited counts a change after a minute', () {
    expect(shortReference('019b1f2e-7c4a-7d21-9a3b-5e6f8c9d0a1b'), '8c9d0a1b');
    expect(wasEdited(row(createdAt: 0, updatedAt: 30000)), isFalse);
    expect(wasEdited(row(createdAt: 0, updatedAt: 120000)), isTrue);
  });

  group('duplicatePreset', () {
    final accounts = {'bank', 'card'};
    final categories = {'food'};
    test('copies an expense\'s amount, account, category and payee', () {
      final p = duplicatePreset(row(payee: 'Swiggy'), accountIds: accounts, categoryIds: categories);
      expect((p.type, p.amount, p.accountId, p.toAccountId, p.categoryId, p.payee), ('expense', 25000, 'bank', null, 'food', 'Swiggy'));
    });
    test('copies both sides of a transfer and no category', () {
      final t = LedgerTransaction(
        id: 't', type: 'transfer', amount: 100, accountId: 'bank', toAccountId: 'card', occurredAt: at, localDate: '2026-12-02',
      );
      final p = duplicatePreset(t, accountIds: accounts, categoryIds: categories);
      expect((p.accountId, p.toAccountId, p.categoryId, p.payee), ('bank', 'card', null, null));
    });
    test('leaves out an archived account or category', () {
      final p = duplicatePreset(row(categoryId: 'gone'), accountIds: {'other'}, categoryIds: categories);
      expect((p.accountId, p.categoryId), (null, null));
    });
  });

  test('the grouped list rows say where it came from and what the account is for', () {
    expect(sourceRow('sms', bank: 'HDFC'), (label: 'Captured', value: 'SMS · HDFC'));
    expect(sourceRow('notification', bank: 'HDFC'), (label: 'Captured', value: 'Notification · HDFC'));
    expect(sourceRow('notification'), (label: 'Captured', value: 'Notification'));
    expect(sourceRow('manual'), (label: 'Added', value: 'Added by you'));
    expect(accountLine('Salary', bank: 'HDFC', digits: '2499'), 'HDFC •• 2499');
    expect(accountLine('Wallet'), 'Wallet');
    expect(accountLine('Visa', digits: '1832'), 'Visa •• 1832');
    expect(spokenFigure('expense', 34900), 'Spent ₹349.00');
    expect(spokenFigure('income', 5000000), 'Received ₹50,000.00');
    expect(spokenFigure('transfer', 200000), 'Moved ₹2,000.00');
    expect(waitingText, 'Waiting for review');
  });
}
