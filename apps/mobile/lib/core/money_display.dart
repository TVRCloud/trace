import 'money.dart';

/// What a credit card's balance means for the person (ADR 0024: below zero is owed, above zero is in credit).
enum CardFigureState { owed, inCredit, settled }

/// A credit card's balance as people read it: a plain amount, never a minus sign, and a word for what it is.
class CardFigure {
  const CardFigure(this.amount, this.state);

  /// The figure without a sign: "₹22,601"; "₹0" when [state] is settled.
  final String amount;
  final CardFigureState state;

  /// "owed", "in credit", or null for a settled card (it reads just "₹0").
  String? get note => switch (state) {
    CardFigureState.owed => 'owed',
    CardFigureState.inCredit => 'in credit',
    CardFigureState.settled => null,
  };

  /// The amount and its note in one line: "₹22,601 owed", "₹500 in credit", "₹0".
  String get text => note == null ? amount : '$amount $note';

  @override
  bool operator ==(Object other) => other is CardFigure && other.amount == amount && other.state == state;

  @override
  int get hashCode => Object.hash(amount, state);

  @override
  String toString() => 'CardFigure($text)';
}

/// The one whole-rupees rule: [paise] rounded to whole rupees (half away from zero), EXCEPT a non-zero value that
/// would round to 0, which keeps its paise (40 stays 40, -20 stays -20), so nothing non-zero ever reads "₹0", loses
/// its sign or reads settled. Every balance, total, budget, plan and weekly figure goes through this (or [formatWhole],
/// [spokenWhole]); sums are taken over these shown values so a screen adds up.
int wholeOrSmall(int paise) {
  final whole = roundHalfAway(paise, 100) * 100;
  return whole == 0 ? paise : whole;
}

/// [wholeOrSmall] as text: "₹1,251", "₹0.40", "−₹0.20", "₹0".
String formatWhole(int paise) => formatLimit(wholeOrSmall(paise));

/// [wholeOrSmall] for TalkBack: "1,251 rupees", "40 paise", "minus 20 paise".
String spokenWhole(int paise) => spokenShown(wholeOrSmall(paise));

/// A figure already through [wholeOrSmall] (or a sum or difference of such) in words, as its text reads: under a
/// rupee it is "40 paise", not "0 rupees 40 paise".
String spokenShown(int shown) {
  if (baseCurrencyCode != 'INR' || shown == 0 || shown.abs() >= 100) return spokenPaise(shown);
  // Under a rupee: "40 paise", not "0 rupees 40 paise".
  final p = shown.abs();
  return '${shown < 0 ? 'minus ' : ''}$p ${p == 1 ? 'paisa' : 'paise'}';
}

/// What is left of [limit] after [spent], built from the figures a screen shows: [wholeOrSmall] of the limit minus
/// [wholeOrSmall] of the spent, so "left" equals the limit shown minus the spent shown. Negative is over. If the two
/// shown figures are equal but the raw ones are not (both round to the same rupee), the raw difference is the figure,
/// so an overspend never reads "₹0 left". The result is already a shown figure: draw it with [formatLimit] and
/// [spokenPaise], not [formatWhole].
int shownLeft(int limit, int spent) {
  final left = wholeOrSmall(limit) - wholeOrSmall(spent);
  return left == 0 ? limit - spent : left;
}

/// A counting figure's formatter: [shown] (already through [wholeOrSmall] or a sum of such) reads exactly, every
/// value on the way there is whole rupees.
String Function(int) countingWhole(int shown) => (v) => v == shown ? formatLimit(shown) : formatWhole(v);

/// The one way every screen shows a credit card's figure (the web's `cardFigure` gives the same strings, checked by
/// `test/money_golden_test.dart`). [balance] is the card's balance in paise, below zero when owed. [whole] shows it
/// through [wholeOrSmall]. Settled only when the raw balance is 0: owed or in credit under ₹0.50 keeps its paise.
CardFigure cardFigure(int balance, {bool whole = false}) {
  if (balance == 0) return CardFigure(whole ? formatRupees(0) : formatPaise(0), CardFigureState.settled);
  final amount = whole ? formatWhole(balance.abs()) : formatPaise(balance.abs());
  return CardFigure(amount, balance < 0 ? CardFigureState.owed : CardFigureState.inCredit);
}

/// [cardFigure] for TalkBack: "22,601 rupees owed", "500 rupees in credit", "0 rupees".
String spokenCardFigure(int balance, {bool whole = false}) {
  final f = cardFigure(balance, whole: whole);
  final words = whole ? spokenWhole(balance.abs()) : spokenPaise(balance.abs());
  return f.note == null ? words : '$words ${f.note}';
}

/// The one money rule (audit T4): a balance, total, card figure, budget or plan figure is whole rupees ([formatRupees],
/// [cardBalance]); a single transaction's amount (a row, the receipt, review, New entry) keeps its paise
/// ([formatPaise]). Screens never pick between the two with a flag: a balance goes through the helpers below.

/// A credit card's balance for any screen: [cardFigure] in whole rupees ("₹22,601 owed").
CardFigure cardBalance(int balance) => cardFigure(balance, whole: true);

/// [cardBalance] for TalkBack: "22,601 rupees owed".
String spokenCardBalance(int balance) => spokenCardFigure(balance, whole: true);

/// A balance with no card wording, whole rupees: "₹51,820", "−₹100", and "−₹0.20" under 50 paise.
String balanceAmount(int balance) => formatWhole(balance);

/// An account's balance for a row or a line, the same string on every screen: a credit card through [cardBalance]
/// ("₹22,601 owed"), anything else whole rupees ("₹51,820", "−₹100").
String balanceText(int balance, {required bool credit}) =>
    credit ? cardBalance(balance).text : balanceAmount(balance);

/// [balanceText] for TalkBack: "22,601 rupees owed", or "balance 51,820 rupees".
String spokenBalance(int balance, {required bool credit}) =>
    credit ? spokenCardBalance(balance) : 'balance ${spokenWhole(balance)}';
