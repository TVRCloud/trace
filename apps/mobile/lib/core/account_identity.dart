import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'api/models.dart';
import 'category_style.dart' show rowColorOf;
import 'institutions.dart';

/// How an account is told apart from its neighbours wherever one is picked or shown: its colour, its bank and its
/// last digits. One place, so the account picker, the sheet triggers and the Accounts tab say the same thing.

/// Row icon colour when the account has none of its own: the same families as its card (`AppGradients.account`), so
/// a bank is graphite, not blue.
Color accountTypeColor(String type) => switch (type) {
  'credit_card' || 'credit' => RowColors.purple,
  'cash' => RowColors.green,
  'wallet' => RowColors.amber,
  'savings' => RowColors.teal,
  'investment' => RowColors.yellow,
  _ => RowColors.graphite,
};

/// The account's own colour, else its type's.
Color accountRowColor(Account a) => a.color == null ? accountTypeColor(a.type) : rowColorOf(a.color);

/// The types that have a bank, card issuer or wallet provider behind them: the account sheet offers a Bank row for
/// these (the web's `BANK_TYPES`).
const institutionTypes = {'bank', 'savings', 'credit_card', 'wallet'};

/// The account's bank or provider, when set and known.
Institution? accountInstitution(Account a) => institutionById(a.institution);

/// The second line of an account in a picker or a trigger: "HDFC · •• 4321". Either part is left out when unknown;
/// null when both are.
String? accountIdentityLine(Account a) {
  final bank = accountInstitution(a)?.short;
  final last = a.lastFour;
  final parts = [?bank, if (last != null) '•• $last'];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// The same line for a screen reader: "HDFC, ending 4321".
String? accountIdentitySpoken(Account a) {
  final bank = accountInstitution(a)?.name;
  final last = a.lastFour;
  final parts = [?bank, if (last != null) 'ending $last'];
  return parts.isEmpty ? null : parts.join(', ');
}

/// The groups the account picker lists, in order.
enum AccountGroup {
  bank('Bank accounts'),
  cards('Cards'),
  cash('Cash and wallets'),
  other('Other');

  const AccountGroup(this.label);
  final String label;
}

AccountGroup accountGroupOf(String type) => switch (type) {
  'bank' || 'savings' => AccountGroup.bank,
  'credit_card' || 'credit' => AccountGroup.cards,
  'cash' || 'wallet' => AccountGroup.cash,
  _ => AccountGroup.other,
};

/// Whether [a] matches a typed search: every word typed is found in its name, its bank's short or full name, its
/// card's last digits or its message digits ("hdfc 43" finds HDFC Salary •• 4321). Same rule as the web's
/// `accountMatches` (`apps/web/src/utils/account-picker.ts`).
bool accountMatches(Account a, String query) {
  final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  if (words.isEmpty) return true;
  final bank = accountInstitution(a);
  final text = [a.name, ?bank?.short, ?bank?.name, ?a.card?.lastFour, ...a.matchDigits].join(' ').toLowerCase();
  return words.every(text.contains);
}

/// The other live credit cards a card could share its limit with (any card but [selfId]). With [byBank], only cards
/// of [institution] or of no known bank, since the API refuses two different banks (ADR 0028). Mirrors the TS
/// `shareableCards` in `packages/shared/src/accounts.ts` (`byBank: false` is its `institution` left out).
List<Account> shareableCards(List<Account> accounts, String? selfId, {bool byBank = false, String? institution}) => [
  for (final a in accounts)
    if (a.type == 'credit_card' &&
        a.archivedAt == null &&
        a.id != selfId &&
        (!byBank || sameInstitution(institution, a.institution)))
      a,
];
