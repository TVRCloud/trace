// ignore_for_file: invalid_use_of_protected_member
// Part of the account sheet's State: it calls setState from an extension on that State.
part of 'account_sheet.dart';

extension _AccountFormValues on _AccountFormState {
  /// A card that already has transactions: its field is the opening owed only ("Amount you owed when you added it"),
  /// so the available switch, which is about today, is not offered (one meaning per field, as on the web).
  bool get _hasMoved => _editing && a!.balance != a!.openingBalance;

  /// [_byAvailable] as it applies: never on a shared limit, where the bank's available figure covers every card, and
  /// never on a card with transactions.
  bool get _useAvailable => _credit && _byAvailable && _shareWith == null && !_hasMoved;

  /// What the opening balance comes to as the form stands; null when what was typed is not an amount (or, from the
  /// available figure, when there is no limit or it is more than the limit). A card stores what is owed below zero.
  int? _openingNow() {
    if (!_credit) return _parseSigned(_opening.text);
    if (!_useAvailable) {
      final owed = _parseSigned(_opening.text);
      return owed == null ? null : -owed;
    }
    final owed = _owedFromAvailable();
    return owed == null ? null : -owed;
  }

  /// The credit limit as typed (a whole limit, never a shared line's), or null.
  int? get _typedLimit => _limit.text.trim().isEmpty ? null : parseRupeesToPaise(_limit.text);

  /// The available figure as typed: 0 is allowed (a card used to the limit); null when it is not an amount.
  int? get _typedAvailable {
    final t = _available.text.trim();
    if (t.isEmpty) return null;
    if (RegExp(r'^0+(\.0{1,2})?$').hasMatch(t.replaceAll(',', ''))) return 0;
    return parseRupeesToPaise(t);
  }

  /// Limit minus available; null without a limit, without an amount, or when available is more than the limit.
  int? _owedFromAvailable() {
    final limit = _typedLimit;
    final available = _typedAvailable;
    if (limit == null || available == null || available > limit) return null;
    return limit - available;
  }

  /// What the card will owe today once saved (below zero is owed), for the live line under the field; null when the
  /// figure is not an amount yet.
  int? _cardBalanceAfter() {
    final opening = _openingNow();
    if (opening == null) return null;
    return _editing ? a!.balance - a!.openingBalance + opening : opening;
  }


  int? _day(String s) {
    final v = int.tryParse(s.trim());
    return v != null && v >= 1 && v <= 31 ? v : null;
  }

  /// Card details as typed.
  CardDetails _cardNow() => CardDetails(
    creditLimit: _limitNow(),
    billDay: _day(_billing.text),
    dueDay: _day(_due.text),
    network: _network,
    lastFour: _fourDigits.hasMatch(_last4.text.trim()) ? _last4.text.trim() : null,
    nameOnCard: _holder.text.trim().isEmpty ? null : _holder.text.trim(),
    creditLineId: a?.card?.creditLineId,
    shareLimitWith: _shareWith,
    billTogether: _shareWith != null && _together,
  );

  /// The limit as typed. Staying on the same shared limit with the field emptied keeps the line's saved limit: a
  /// null there would wipe the limit of every card on the line.
  int? _limitNow() {
    final typed = _limit.text.trim().isEmpty ? null : parseRupeesToPaise(_limit.text);
    final share = _shareWith;
    if (typed == null && share != null && share == _initialShare) return a?.card?.creditLimit;
    return typed;
  }

  /// The limit to show when the card goes back to a limit of its own: the one typed before, else the line's limit
  /// that was showing (never blank when there was one).
  void _restoreOwnLimit() {
    if (_ownLimit.trim().isNotEmpty) _limit.text = _ownLimit;
  }

  /// The saved card as the form would show it untouched, to tell whether anything changed.
  CardDetails _baselineCard() => (a!.card ?? const CardDetails()).copyWith(
    shareLimitWith: _initialShare,
    billTogether: _initialShare != null && (a!.card?.billTogether ?? false),
  );

  /// Digit groups typed for matching bank messages ("1234, 5678").
  List<String> _digitsNow() => [
    for (final d in _digits.text.split(RegExp(r'[\s,]+')))
      if (d.trim().isNotEmpty) d.trim(),
  ];

  /// What differs from the saved account (edit), as the PATCH body.
  Map<String, Object?> _changes() {
    if (!_editing) return const {};
    final out = <String, Object?>{};
    if (_name.text.trim() != a!.name) out['name'] = _name.text.trim();
    if (_color != a!.color && _color != null) out['color'] = _color;
    if (_institution != a!.institution && institutionTypes.contains(_type)) out['institution'] = _institution;
    final opening = _openingNow();
    if (opening != null && opening != a!.openingBalance) out['openingBalance'] = opening;
    if (_credit && _cardNow() != _baselineCard()) out['card'] = cardToJson(_cardNow());
    final digits = _digitsNow();
    if (digits.join(',') != a!.matchDigits.join(',')) out['matchDigits'] = digits;
    if (_countsAsSavings != a!.countsAsSavings) out['countsAsSavings'] = _countsAsSavings;
    return out;
  }

  String? _validate() {
    if (_name.text.trim().isEmpty) return 'Give the account a name.';
    final opening = _openingProblem();
    if (opening != null) return opening;
    final last = _last4.text.trim();
    if (_credit && last.isNotEmpty && !_fourDigits.hasMatch(last)) {
      return 'Use exactly 4 digits for the last digits, like 1234.';
    }
    final digits = _digitsNow();
    if (digits.any((d) => !_fourDigits.hasMatch(d))) return 'Use exactly 4 digits for each of the message digits, like 1234.';
    if (digits.length > 10) return 'Add at most 10.';
    if (_credit) {
      if (_limit.text.trim().isNotEmpty && parseRupeesToPaise(_limit.text) == null) {
        return 'Enter the credit limit as an amount, like 150000.';
      }
      for (final (label, c) in [('billing', _billing), ('due', _due)]) {
        if (c.text.trim().isNotEmpty && _day(c.text) == null) {
          return 'The $label day is a day of the month, 1 to 31.';
        }
      }
    }
    return null;
  }

  /// What is wrong with the opening figure, in the words of the field it came from; null when it is fine.
  String? _openingProblem() {
    if (!_credit) {
      return _parseSigned(_opening.text) == null ? 'Enter the opening balance as an amount, like 5000.' : null;
    }
    if (!_useAvailable) {
      return _parseSigned(_opening.text) == null ? 'Enter what you owe as an amount, like 5000.' : null;
    }
    return _availableProblem() ?? (_available.text.trim().isEmpty ? 'Enter what is available to spend, like 25000.' : null);
  }

  /// The available figure's own problem, shown under that field as it is typed; null while it is fine or empty.
  String? _availableProblem() {
    if (!_useAvailable) return null;
    final limit = _typedLimit;
    if (limit == null) return 'Add the credit limit below to work out what you owe.';
    if (_available.text.trim().isEmpty) return null;
    final available = _typedAvailable;
    if (available == null) return 'Enter what is available to spend as an amount, like 25000.';
    if (available > limit) return "Available to spend can't be more than the credit limit.";
    return null;
  }
}

String _signedInput(int paise) => paise < 0 ? '-${paiseToInput(-paise)}' : paiseToInput(paise);

/// "1500", "-1500.50" as paise; empty is 0; null when it is not an amount.
int? _parseSigned(String text) {
  // A pasted display amount carries the U+2212 minus the app shows ("−1500"), as the web's parseAmount accepts.
  final t = text.trim().replaceAll(minusSign, '-');
  if (t.isEmpty) return 0;
  final neg = t.startsWith('-');
  final v = parseRupeesToPaise(neg ? t.substring(1) : t);
  return v == null ? null : (neg ? -v : v);
}

final _fourDigits = RegExp(r'^\d{4}$');
