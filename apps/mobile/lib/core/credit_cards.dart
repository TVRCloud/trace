import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'accounts.dart';
import 'api/models.dart';

/// One credit card as the Credit cards screen shows it, worked out from its Trace account (ADR 0024): the balance
/// below zero is what is owed, the card details give the limit and the billing and due days. Trace keeps no
/// statements, so there is no "statement due" figure: only what is owed now and when the due day next falls.
class CardSummary {
  const CardSummary({required this.account, required this.today});
  final Account account;

  /// The local day the dates below are counted from.
  final DateTime today;

  String get accountId => account.id;
  String get name => account.name;
  String? get network => account.card?.network;
  String? get lastFour => account.lastFour;

  /// Paise owed now (0 when the card is paid up or in credit).
  int get owed => account.balance < 0 ? -account.balance : 0;
  int get creditLimit => account.card?.creditLimit ?? 0;

  /// Share of the limit in use, 0 to 100 (can pass 100 when over the limit).
  double get utilization => creditLimit > 0 ? owed / creditLimit * 100 : 0;
  int get available => creditLimit > 0 ? (creditLimit - owed).clamp(0, creditLimit) : 0;
  int? get billDay => account.card?.billDay;
  int? get dueDay => account.card?.dueDay;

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

  int get totalOwed => cards.fold(0, (s, c) => s + c.owed);
  int get totalLimit => cards.fold(0, (s, c) => s + c.creditLimit);
  int get totalAvailable => cards.fold(0, (s, c) => s + c.available);

  /// Share of every limit in use, 0 to 1.
  double get used => totalLimit <= 0 ? 0 : (totalOwed / totalLimit).clamp(0.0, 1.0);

  /// The card with something owed whose due day comes first.
  CardSummary? get nextDue {
    final owing = cards.where((c) => c.hasOwed && c.nextDueDate != null).toList()
      ..sort((a, b) => a.nextDueDate!.compareTo(b.nextDueDate!));
    return owing.firstOrNull;
  }
}

/// The credit cards among the live accounts. Invalidated with the accounts (`managedAccountsProvider`).
final creditSummaryProvider = FutureProvider.autoDispose<CreditSummary>((ref) async {
  final accounts = await ref.watch(managedAccountsProvider.future);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return CreditSummary([
    for (final a in accounts)
      if (a.isCredit && !a.isArchived) CardSummary(account: a, today: today),
  ]);
});
