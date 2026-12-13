/// The colour a new account gets without the person picking one. Mirror of
/// `packages/shared/src/account-colour.ts`; both read `account-colour-golden.json`. The bank list has no brand
/// colours, so only the palette rule applies: the first swatch the fewest active accounts wear (a swatch nobody wears
/// first; once every swatch is worn, the least worn, which cycles through them in order).
library;

import 'api/models.dart';


/// The swatch keys, in the order the form offers them (the web's `ACCOUNT_SWATCHES`).
const accountSwatchKeys = ['blue', 'green', 'indigo', 'teal', 'amber', 'red', 'purple', 'pink'];

/// The colour each type wears when the account has none of its own (the web's `ACCOUNT_TYPE_COLORS`).
const accountTypeColourKeys = {
  'bank': 'graphite',
  'cash': 'green',
  'wallet': 'amber',
  'savings': 'teal',
  'investment': 'yellow',
  'credit_card': 'purple',
};

/// The swatch key to give a new account, given the person's accounts. Archived accounts do not count.
String autoAccountColour(Iterable<({String type, String? color, bool archived})> accounts) {
  final worn = <String, int>{};
  for (final a in accounts) {
    if (a.archived) continue;
    final key = a.color ?? accountTypeColourKeys[a.type];
    if (key != null) worn[key] = (worn[key] ?? 0) + 1;
  }
  var best = accountSwatchKeys.first;
  var fewest = 1 << 30;
  for (final key in accountSwatchKeys) {
    final n = worn[key] ?? 0;
    if (n < fewest) {
      best = key;
      fewest = n;
    }
  }
  return best;
}

/// [autoAccountColour] over the app's accounts.
String autoColourFor(Iterable<Account> accounts) =>
    autoAccountColour(accounts.map((a) => (type: a.type, color: a.color, archived: a.isArchived)));
