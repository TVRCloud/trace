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

/// The one way every screen shows a credit card's figure (the web's `cardFigure` gives the same strings, checked by
/// `test/money_golden_test.dart`). [balance] is the card's balance in paise, below zero when owed. [whole] rounds to
/// rupees (half away from zero); a figure that shows as zero is settled ("₹0"), never "−₹0" or "₹0 owed".
CardFigure cardFigure(int balance, {bool whole = false}) {
  final shown = whole ? roundHalfAway(balance, 100) * 100 : balance;
  if (shown == 0) return CardFigure(whole ? formatRupees(0) : formatPaise(0), CardFigureState.settled);
  final amount = whole ? formatRupees(shown.abs()) : formatPaise(shown.abs());
  return CardFigure(amount, shown < 0 ? CardFigureState.owed : CardFigureState.inCredit);
}

/// [cardFigure] for TalkBack: "22,601 rupees owed", "500 rupees in credit", "0 rupees".
String spokenCardFigure(int balance, {bool whole = false}) {
  final f = cardFigure(balance, whole: whole);
  final shown = whole ? roundHalfAway(balance, 100) * 100 : balance;
  final words = spokenPaise(shown.abs());
  return f.note == null ? words : '$words ${f.note}';
}

/// An account's balance for a row or a line: a credit card through [cardFigure] ("₹22,601 owed"), anything else as
/// [formatPaise] ("₹51,820.00", "−₹100.00").
String balanceText(int balance, {required bool credit}) =>
    credit ? cardFigure(balance).text : formatPaise(balance);

/// [balanceText] for TalkBack: "22,601 rupees owed", or "balance 51,820 rupees".
String spokenBalance(int balance, {required bool credit}) =>
    credit ? spokenCardFigure(balance) : 'balance ${spokenPaise(balance)}';
