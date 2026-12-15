import 'package:flutter/material.dart';

import '../../core/account_identity.dart';
import '../../core/api/accounts_api.dart';
import '../../core/api/models.dart';
import '../../core/credit_lines.dart';
import '../../core/category_style.dart' show rowColorOf;
import '../../core/labels.dart';
import '../../core/money.dart' show roundHalfAway;
import '../../theme/tokens.dart';

/// The colours an account can wear: Trace's eight swatches by key (the same keys the web stores), drawn from
/// [RowColors].
const accountSwatches = <({String name, String key, Color color})>[
  (name: 'Blue', key: 'blue', color: RowColors.blue),
  (name: 'Green', key: 'green', color: RowColors.green),
  (name: 'Indigo', key: 'indigo', color: RowColors.indigo),
  (name: 'Teal', key: 'teal', color: RowColors.teal),
  (name: 'Orange', key: 'amber', color: RowColors.amber),
  (name: 'Red', key: 'red', color: RowColors.red),
  (name: 'Purple', key: 'purple', color: RowColors.purple),
  (name: 'Pink', key: 'pink', color: RowColors.pink),
];

/// The colour for a stored key, or null (use the type's default).
Color? accountColorOf(String? stored) => stored == null ? null : rowColorOf(stored);

/// Name of the stored colour for a screen reader.
String accountColorName(String? stored) {
  if (stored == null) return 'No colour';
  for (final w in accountSwatches) {
    if (w.key == stored) return w.name;
  }
  return stored[0].toUpperCase() + stored.substring(1);
}

IconData accountRowIcon(Account a) => accountIcon(a.type);

/// The kind in words, with the bank and the last digits when known: "HDFC credit card ending 4242", "Cash".
String accountSubtitle(Account a) {
  final last = a.lastFour;
  final bank = accountInstitution(a)?.short;
  final kind = accountTypeLabel(a.type);
  final base = bank == null ? kind : '$bank ${kind.toLowerCase()}';
  return last == null ? base : '$base ending ${last.padLeft(4)}';
}

/// The grey line of an Accounts row: only what the name does not already say. The kind and the last four
/// ("Bank account · 6390"); the bank's short name goes first only when the name lacks it (whole word, case-insensitive). The web's
/// `accountListSubtitle`; `packages/shared/src/account-subtitle-golden.json` pins both.
String accountListSubtitle(Account a) {
  final last = a.lastFour;
  final bank = accountInstitution(a)?.short;
  final showBank = bank != null && !_hasWholeWord(a.name, bank);
  return [if (showBank) bank, accountTypeLabel(a.type), ?last].join(' · ');
}

/// Whether [word] sits in [text] as a whole word (case-insensitive): not inside a longer run of letters or digits, so
/// "Taxi wallet" does not say "Axis".
bool _hasWholeWord(String text, String word) =>
    RegExp('(?<![\\p{L}\\p{N}])${RegExp.escape(word)}(?![\\p{L}\\p{N}])', caseSensitive: false, unicode: true).hasMatch(text);

/// Whether an account sits under "Cards": by type only, never by balance. A bank account below zero stays
/// in "Money you have" (see [accountBelowZero]).
bool accountOwes(Account a) => a.isCredit;

/// A non-card account under zero (an overdraft): drawn signed in the expense colour with a "Below zero" line.
bool accountBelowZero(Account a) => !a.isCredit && a.balance < 0;

/// What a card row shows as owed, whole rupees in paise (0 for a card in credit or settled): the Credit cards row adds
/// these, so its total is the sum of the rows.
int cardOwedShown(int balance) => balance < 0 ? roundHalfAway(-balance, 100) * 100 : 0;

/// The "Credit cards" row total: what each credit line shows as owed, every line counted once (cards on one line net
/// their balances, ADR 0028; a line in credit counts 0). Pass the live accounts.
int cardsOwedTotal(Iterable<Account> accounts) =>
    lineBalances(accounts).values.fold(0, (s, b) => s + cardOwedShown(b));
