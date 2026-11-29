import 'package:flutter/material.dart';

import '../../core/api/accounts_api.dart';
import '../../core/api/models.dart';
import '../../core/category_style.dart' show rowColorOf;
import '../../core/labels.dart';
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

/// Row icon and detail glow when the account has none of its own: the same
/// families as its card (`AppGradients.account`), so a bank is graphite, not
/// blue.
Color accountTypeColor(String type) => switch (type) {
  'credit_card' || 'credit' => RowColors.purple,
  'cash' => RowColors.green,
  'wallet' => RowColors.amber,
  'savings' => RowColors.teal,
  'investment' => RowColors.yellow,
  _ => RowColors.graphite,
};

Color accountRowColor(Account a) =>
    accountColorOf(a.color) ?? accountTypeColor(a.type);

IconData accountRowIcon(Account a) => accountIcon(a.type);

/// The kind in words, with the last digits when known: "Credit card ending 4242", "Cash".
String accountSubtitle(Account a) {
  final last = a.lastFour;
  final base = accountTypeLabel(a.type);
  return last == null ? base : '$base ending ${last.padLeft(4)}';
}

/// Whether an account sits under "What you owe": a card, or anything
/// that has gone below zero (an overdraft).
bool accountOwes(Account a) =>
    a.isCredit || a.balance < 0;
