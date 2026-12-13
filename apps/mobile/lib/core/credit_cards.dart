import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'accounts.dart';
import 'api/models.dart';
import 'percent.dart';
import 'dates.dart';

/// One credit card as the Credit cards screen shows it, worked out from its Trace account (ADR 0024): the balance
/// below zero is what is owed, the card details give the limit and the billing and due days. Trace keeps no
/// statements, so there is no "statement due" figure: only what is owed now and when the due day next falls.
///
/// Cards on one credit line share a limit (ADR 0028): what they use and what is left is worked out for the whole
/// line ([lineOwed]), while [owed] stays what this card itself owes.
class CardSummary {
  // ignore: prefer_initializing_formals
  const CardSummary({required this.account, required this.today, int? lineOwed, this.sharedWith = const []}) : _lineOwed = lineOwed;
  final Account account;

  /// The local day the dates below are counted from.
  final DateTime today;
  final int? _lineOwed;

  /// The names of the other live cards on the same limit.
  final List<String> sharedWith;

  String get accountId => account.id;
  String get name => account.name;
  String? get network => account.card?.network;
  String? get lastFour => account.lastFour;
  String? get lineId => account.card?.creditLineId;

  /// Paise owed now (0 when the card is paid up or in credit).
  int get owed => account.balance < 0 ? -account.balance : 0;

  /// What every card on this limit owes together (just [owed] when the limit is not shared).
  int get lineOwed => _lineOwed ?? owed;
  bool get shared => sharedWith.isNotEmpty;
  int get creditLimit => account.card?.creditLimit ?? 0;

  /// Share of the limit in use, 0 to 100 (can pass 100 when over the limit). For colour only; labels use
  /// [usedLabel], the bar [barFill].
  double get utilization => creditLimit > 0 ? lineOwed / creditLimit * 100 : 0;

  /// "37%", "<1%" when something is owed but under one percent, "112%" over the limit (`lib/core/percent.dart`).
  String get usedLabel => usedPercentLabel(lineOwed, creditLimit);
  String get usedSpoken => usedPercentSpoken(lineOwed, creditLimit);

  /// The bar's fill, 0 to 1 (full once over the limit; the label says how far over).
  double get barFill => usedFill(lineOwed, creditLimit);
  int get available => creditLimit > 0 ? (creditLimit - lineOwed).clamp(0, creditLimit) : 0;
  int? get billDay => account.card?.billDay;
  int? get dueDay => account.card?.dueDay;

  /// The card comes on one bill with the other cards on its limit.
  bool get billTogether => account.card?.billTogether ?? false;

  /// The due day is known, so "when" can be said.
  bool get configured => dueDay != null;
  bool get hasOwed => owed > 0;

  /// The next date the due day falls on (today counts); a day past the month's end lands on its last day.
  DateTime? get nextDueDate {
    final day = dueDay;
    if (day == null) return null;
    DateTime inMonth(int y, int m) {
      final last = DateTime(y, m + 1, 0).day;
      return DateTime(y, m, day > last ? last : day);
    }

    final here = inMonth(today.year, today.month);
    return here.isBefore(today) ? inMonth(today.year, today.month + 1) : here;
  }

  int? get daysUntilDue => nextDueDate?.difference(today).inDays;
}

/// Every live credit card.
class CreditSummary {
  const CreditSummary(this.cards);
  final List<CardSummary> cards;

  /// One entry per credit limit, so cards that share a limit are counted once.
  List<CardSummary> get _lines {
    final seen = <String>{};
    return [
      for (final c in cards)
        if (c.lineId == null || seen.add(c.lineId!)) c,
    ];
  }

  int get totalOwed => cards.fold(0, (s, c) => s + c.owed);
  int get totalLimit => _lines.fold(0, (s, c) => s + c.creditLimit);
  int get totalAvailable => _lines.fold(0, (s, c) => s + c.available);

  /// What the limited lines owe together: the part of [totalLimit] in use.
  int get _limitedOwed => _lines.where((c) => c.creditLimit > 0).fold(0, (s, c) => s + c.lineOwed);

  /// Share of every limit in use, 0 to 1, for the ring (full once over). The label is [usedLabel], never clamped.
  double get used => usedFill(_limitedOwed, totalLimit);

  /// "37%", "<1%", "112%" of every limit together.
  String get usedLabel => usedPercentLabel(_limitedOwed, totalLimit);
  String get usedSpoken => usedPercentSpoken(_limitedOwed, totalLimit);

  /// The card with something owed whose due day comes first.
  CardSummary? get nextDue {
    final owing = cards.where((c) => c.hasOwed && c.nextDueDate != null).toList()
      ..sort((a, b) => a.nextDueDate!.compareTo(b.nextDueDate!));
    return owing.firstOrNull;
  }
}

/// The credit cards among the live accounts. Invalidated with the accounts (`managedAccountsProvider`).
final creditSummaryProvider = FutureProvider.autoDispose<CreditSummary>((ref) async {
  final now = ref.watch(zonedNowProvider);
  final accounts = await ref.watch(managedAccountsProvider.future);
  final today = DateTime(now.year, now.month, now.day);
  final credit = [
    for (final a in accounts)
      if (a.isCredit) a,
  ];
  // What each credit line owes: every card on it, archived ones too (the money is still owed). Netted like
  // `creditLines()` in the shared package: a card in credit reduces what the line owes.
  final balanceByLine = <String, int>{};
  for (final a in credit) {
    final line = a.card?.creditLineId;
    if (line != null) balanceByLine[line] = (balanceByLine[line] ?? 0) + a.balance;
  }
  int owedOf(String line) {
    final sum = balanceByLine[line] ?? 0;
    return sum < 0 ? -sum : 0;
  }
  return CreditSummary([
    for (final a in credit)
      if (!a.isArchived)
        CardSummary(
          account: a,
          today: today,
          lineOwed: a.card?.creditLineId == null ? null : owedOf(a.card!.creditLineId!),
          sharedWith: [
            for (final o in credit)
              if (o.id != a.id && !o.isArchived && a.card?.creditLineId != null && o.card?.creditLineId == a.card!.creditLineId) o.name,
          ],
        ),
  ]);
});
