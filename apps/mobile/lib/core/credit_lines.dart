import 'api/models.dart';

/// Credit lines, the pure part (ADR 0028, amendment 2026-12-14 "owed follows the line"): cards on one credit line
/// share the limit and net their balances. Mirrors `lineBalances`, `creditLines` and `atLineBalance` in
/// `packages/shared/src/accounts.ts`.

/// The key of the line a credit card sits on: its line id, or its own account id for a card saved with no card
/// details (it is its own line, with no limit).
String creditLineKey(Account a) => a.card?.creditLineId ?? a.id;

/// What each line holds: the sum of the balances of the credit cards passed (negative owes, positive is in credit),
/// by line key. The caller chooses which cards count: live cards for totals, every card for a line's own figure.
Map<String, int> lineBalances(Iterable<Account> accounts) {
  final out = <String, int>{};
  for (final a in accounts) {
    if (!a.isCredit) continue;
    final key = creditLineKey(a);
    out[key] = (out[key] ?? 0) + a.balance;
  }
  return out;
}

/// What a line shows as owed, in paise: nothing when it is settled or in credit.
int lineOwedOf(int balance) => balance < 0 ? -balance : 0;

/// The credit lines of a list of accounts (archived ones included): the net balance per line, archived cards counted
/// (the money is still owed), and which lines are shared (more than one live card).
class CreditLines {
  CreditLines._(this._balances, this._live);
  factory CreditLines.of(Iterable<Account> accounts) {
    final credit = [
      for (final a in accounts)
        if (a.isCredit) a,
    ];
    final live = <String, int>{};
    for (final a in credit) {
      if (!a.isArchived) live[creditLineKey(a)] = (live[creditLineKey(a)] ?? 0) + 1;
    }
    return CreditLines._(lineBalances(credit), live);
  }
  final Map<String, int> _balances;
  final Map<String, int> _live;

  /// The line's net balance (the card's own for a card with no line mates).
  int balanceOf(Account a) => _balances[creditLineKey(a)] ?? a.balance;

  /// More than one live card draws on this card's limit.
  bool isShared(Account a) => (_live[creditLineKey(a)] ?? 0) > 1;
}

/// The balance a card row, face and status show: the line's on a shared line (so a bill paid from one card does not
/// read "in credit" there and "owed" on its sibling), the card's own otherwise.
int balanceAtLine(Account a, CreditLines lines) => a.isCredit && lines.isShared(a) ? lines.balanceOf(a) : a.balance;

/// The card as its row and face show it (see [balanceAtLine]); any other account is returned as is. Its own balance
/// stays on the original account for a detail's secondary line.
Account atLineBalance(Account a, CreditLines lines) {
  final b = balanceAtLine(a, lines);
  return b == a.balance ? a : a.copyWith(balance: b);
}
