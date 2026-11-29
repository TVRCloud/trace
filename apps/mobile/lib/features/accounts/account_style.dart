import 'package:flutter/material.dart';

import '../../core/api/accounts_api.dart';
import '../../core/labels.dart';
import '../../theme/tokens.dart';

/// The colours an account can wear. The server stores the hex text, so the web
/// and the app agree; the app draws them from [RowColors].
const accountSwatches = <({String name, String hex, Color color})>[
  (name: 'Blue', hex: '#007AFF', color: RowColors.blue),
  (name: 'Green', hex: '#34C759', color: RowColors.green),
  (name: 'Indigo', hex: '#5856D6', color: RowColors.indigo),
  (name: 'Teal', hex: '#30B0C7', color: RowColors.teal),
  (name: 'Orange', hex: '#FF9500', color: RowColors.amber),
  (name: 'Red', hex: '#FF3B30', color: RowColors.red),
  (name: 'Purple', hex: '#AF52DE', color: RowColors.purple),
  (name: 'Pink', hex: '#FF2D55', color: RowColors.pink),
];

/// The colour for the stored text: one of ours, any other `#RRGGBB` from the
/// web, or null (use the type's default).
Color? accountColorOf(String? stored) {
  if (stored == null) return null;
  final s = stored.trim();
  for (final w in accountSwatches) {
    if (w.hex.toLowerCase() == s.toLowerCase()) return w.color;
  }
  final m = RegExp(r'^#([0-9a-fA-F]{2})([0-9a-fA-F]{2})([0-9a-fA-F]{2})$')
      .firstMatch(s);
  if (m == null) return null;
  return Color.fromARGB(
    255,
    int.parse(m.group(1)!, radix: 16),
    int.parse(m.group(2)!, radix: 16),
    int.parse(m.group(3)!, radix: 16),
  );
}

/// Name of the stored colour for a screen reader.
String accountColorName(String? stored) {
  if (stored == null) return 'No colour';
  for (final w in accountSwatches) {
    if (w.hex.toLowerCase() == stored.trim().toLowerCase()) return w.name;
  }
  return 'Custom colour';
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
  'loan' => RowColors.pink,
  _ => RowColors.graphite,
};

Color accountRowColor(ManagedAccount a) =>
    accountColorOf(a.color) ?? accountTypeColor(a.type);

IconData accountRowIcon(ManagedAccount a) => accountIcon(a.type);

/// The kind in words, with the last digits when known: "Credit card ending 4242", "Cash".
String accountSubtitle(ManagedAccount a) {
  final last =
      a.card?.lastFourDigits ??
      (a.smsLastFour.isEmpty ? null : a.smsLastFour.first);
  final base = accountTypeLabel(a.type);
  return last == null ? base : '$base ending ${last.padLeft(4)}';
}

/// Whether an account sits under "What you owe": a card, a loan, or anything
/// that has gone below zero (an overdraft).
bool accountOwes(ManagedAccount a) =>
    a.isCredit || a.type == 'loan' || a.balance < 0;
