import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trace_money/core/accounts.dart';
import 'package:trace_money/core/api/models.dart';
import 'package:trace_money/core/credit_cards.dart';
import 'package:trace_money/core/credit_lines.dart';
import 'package:trace_money/features/accounts/accounts_hero.dart';
import 'package:trace_money/features/accounts/account_style.dart';

// Owed follows the line (ADR 0028 amendment 2026-12-14). Mirrors packages/shared/src/accounts.test.ts.
Account card(String id, int balance, {String? line, bool archived = false, bool details = true, String type = 'credit_card'}) => Account(
  id: id,
  name: id.toUpperCase(),
  type: type,
  balance: balance,
  archivedAt: archived ? 1700000000000 : null,
  card: !details ? null : CardDetails(creditLimit: 3000000, creditLineId: line, billDay: 5, dueDay: 25),
);

Future<CreditSummary> summary(List<Account> accounts) async {
  final c = ProviderContainer(overrides: [managedAccountsProvider.overrideWith((ref) async => accounts)]);
  addTearDown(c.dispose);
  return c.read(creditSummaryProvider.future);
}

void main() {
  group('lineBalances', () {
    test('sums the cards on one line; a card with no line is its own line', () {
      final b = lineBalances([card('a', 500000, line: 'L'), card('b', -1219000, line: 'L'), card('c', -100, details: false), card('d', -200, line: 'M')]);
      expect(b, {'L': -719000, 'c': -100, 'M': -200});
    });

    test('ignores accounts that are not credit cards', () {
      expect(lineBalances([card('a', -500, type: 'bank'), card('b', -100, line: 'L')]), {'L': -100});
    });

    test('atLineBalance shows the line on a shared line only', () {
      final a = card('a', 500000, line: 'L'), b = card('b', -1219000, line: 'L'), solo = card('s', -300, line: 'S');
      final lines = CreditLines.of([a, b, solo]);
      expect(atLineBalance(a, lines).balance, -719000);
      expect(atLineBalance(a, lines).id, 'a');
      expect(atLineBalance(solo, lines).balance, -300);
      // The line figure counts an archived card, but a line with one live card is not shared.
      final lone = CreditLines.of([card('x', -100, line: 'Z'), card('y', -50, line: 'Z', archived: true)]);
      expect(lone.isShared(card('x', -100, line: 'Z')), isFalse);
      expect(lone.balanceOf(card('x', -100, line: 'Z')), -150);
    });
  });

  group('owed on a shared line', () {
    test('A in credit and B owed netting to 0: nothing owed anywhere', () async {
      final s = await summary([card('a', 1219000, line: 'L'), card('b', -1219000, line: 'L')]);
      expect(s.cards.map((c) => c.owed), [0, 0]);
      expect(s.cards.map((c) => c.hasOwed), [false, false]);
      expect(s.totalOwed, 0);
      expect(s.nextDue, isNull, reason: 'a card is due only when its line owes');
      expect(cardsOwedTotal([card('a', 1219000, line: 'L'), card('b', -1219000, line: 'L')]), 0);
    });

    test('partial netting: both cards show what the line owes, totals count it once', () async {
      final list = [card('a', 500000, line: 'L'), card('b', -1219000, line: 'L')];
      final s = await summary(list);
      expect(s.cards.map((c) => c.owed), [719000, 719000]);
      expect(s.cards.map((c) => c.balance), [-719000, -719000]);
      expect(s.cards.map((c) => c.ownBalance), [500000, -1219000]);
      expect(s.totalOwed, 719000);
      expect(s.nextDue, isNotNull);
      expect(cardsOwedTotal(list), 719000);
      final parts = splitFromAccounts(list);
      expect(parts.map((p) => (p.kind, p.amount)), [(SplitKind.owed, 719000)]);
    });

    test('a line in credit counts 0 owed and the credit counts as other money, as the web', () async {
      final list = [card('a', 900000, line: 'L'), card('b', -200000, line: 'L')];
      final s = await summary(list);
      expect(s.cards.map((c) => c.owed), [0, 0]);
      expect(s.cards.map((c) => c.balance), [700000, 700000]);
      expect(s.totalOwed, 0);
      expect(cardsOwedTotal(list), 0);
      expect(splitFromAccounts(list).map((p) => (p.kind, p.amount)), [(SplitKind.other, 700000)]);
    });

    test('single cards are unchanged', () async {
      final s = await summary([card('a', -1000, line: 'A'), card('b', 500, line: 'B')]);
      expect(s.cards.map((c) => c.owed), [1000, 0]);
      expect(s.cards.map((c) => c.balance), [-1000, 500]);
      expect(s.totalOwed, 1000);
    });

    test('the Credit cards screen counts live cards only: an archived card on the line is left out', () async {
      final s = await summary([card('a', -500000, line: 'L'), card('old', 200000, line: 'L', archived: true), card('b', -100000, line: 'L')]);
      expect(s.cards, hasLength(2));
      expect(s.cards.first.lineOwed, 600000);
      expect(s.cards.first.owed, 600000);
      expect(s.totalOwed, 600000);
    });

    test('the Accounts rows count the archived card in the line figure (the web mixes the rules)', () {
      final live = card('a', -500000, line: 'L'), other = card('b', -100000, line: 'L');
      final lines = CreditLines.of([live, other, card('old', 200000, line: 'L', archived: true)]);
      expect(balanceAtLine(live, lines), -400000);
      // A card whose only sibling is archived is not shared: it keeps its own balance.
      final lone = CreditLines.of([live, card('old', 200000, line: 'L', archived: true)]);
      expect(balanceAtLine(live, lone), -500000);
    });
  });

  group('a card saved with no card details', () {
    test('is its own line, with no limit', () async {
      final s = await summary([card('n', -250000, details: false), card('b', -100, line: 'L')]);
      expect(s.cards.map((c) => c.accountId), ['n', 'b']);
      final n = s.cards.first;
      expect(n.lineId, 'n');
      expect(n.creditLimit, 0);
      expect(n.owed, 250000);
      expect(n.shared, isFalse);
      expect(s.totalOwed, 250100);
      expect(s.totalLimit, 3000000, reason: 'a line with no limit adds none');
    });

    test('two cards with no details are two lines, not one', () async {
      final s = await summary([card('n', -100, details: false), card('m', -200, details: false)]);
      expect(s.totalOwed, 300);
      expect(s.cards.map((c) => c.shared), [false, false]);
    });
  });
}
