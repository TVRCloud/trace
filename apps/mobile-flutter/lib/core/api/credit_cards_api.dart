import 'api_error.dart';
import 'review_api.dart';

/// One credit card as `GET /api/integrations/credit-cards/summary` lists it.
/// Amounts are paise.
class CardSummary {
  const CardSummary({
    required this.accountId,
    required this.name,
    required this.balance,
    required this.unbilledUsage,
    required this.payableStatementDue,
    required this.creditLimit,
    required this.utilization,
    required this.nextDueDate,
    required this.daysUntilDue,
    required this.isOverdue,
    required this.configured,
    this.network,
    this.lastFourDigits,
  });

  final String accountId;
  final String name;

  /// Unbilled spend plus closed statements still unpaid.
  final int balance;

  /// Spent in the open cycle, not billed yet.
  final int unbilledUsage;

  /// Closed statements that are still unpaid.
  final int payableStatementDue;
  final int creditLimit;

  /// Percent of the limit used, 0 to 100.
  final double utilization;
  final DateTime? nextDueDate;
  final int? daysUntilDue;
  final bool isOverdue;

  /// False when the card has no billing or due day set, so the server cannot
  /// work out dues (they are set on the web).
  final bool configured;
  final String? network;
  final String? lastFourDigits;

  int get available => (creditLimit - balance).clamp(0, creditLimit);
  bool get hasDue => payableStatementDue > 0;

  /// Throws [ApiException] `BAD_RESPONSE` for a row that is not a card.
  factory CardSummary.fromJson(Object? json) {
    if (json is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final id = json['accountId'];
    final name = json['name'];
    if (id is! String || name is! String) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    int int_(String k) {
      final v = json[k];
      return v is num ? v.toInt() : 0;
    }

    final due = json['nextDueDate'];
    final days = json['daysUntilDue'];
    final util = json['utilization'];
    return CardSummary(
      accountId: id,
      name: name,
      balance: int_('balance'),
      unbilledUsage: int_('unbilledUsage'),
      payableStatementDue: int_('payableStatementDue'),
      creditLimit: int_('creditLimit'),
      utilization: util is num
          ? util.toDouble().clamp(0.0, 100.0).toDouble()
          : 0,
      nextDueDate: due is String ? DateTime.tryParse(due)?.toLocal() : null,
      daysUntilDue: days is num ? days.toInt() : null,
      isOverdue: json['isOverdue'] == true,
      configured: json['status'] != 'unconfigured',
      network: json['network'] is String ? json['network'] as String : null,
      lastFourDigits: json['lastFourDigits'] is String
          ? json['lastFourDigits'] as String
          : null,
    );
  }
}

/// All cards plus the totals the server worked out.
class CreditSummary {
  const CreditSummary({
    required this.totalPayableStatementDue,
    required this.totalUnbilledUsage,
    required this.totalCreditExposure,
    required this.totalAvailableCredit,
    required this.cards,
  });

  final int totalPayableStatementDue;
  final int totalUnbilledUsage;
  final int totalCreditExposure;
  final int totalAvailableCredit;
  final List<CardSummary> cards;

  int get totalLimit => cards.fold(0, (s, c) => s + c.creditLimit);

  /// Overall percent of every limit in use, 0 to 1.
  double get used =>
      totalLimit <= 0 ? 0 : (totalCreditExposure / totalLimit).clamp(0.0, 1.0);

  bool get anyOverdue => cards.any((c) => c.isOverdue);

  /// The card whose payment is due first, if any is owed.
  CardSummary? get nextDue {
    final owed = cards.where((c) => c.hasDue && c.nextDueDate != null).toList()
      ..sort((a, b) => a.nextDueDate!.compareTo(b.nextDueDate!));
    return owed.isEmpty ? null : owed.first;
  }

  factory CreditSummary.fromJson(Object? json) {
    if (json is! Map || json['cards'] is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    int int_(String k) {
      final v = json[k];
      return v is num ? v.toInt() : 0;
    }

    return CreditSummary(
      totalPayableStatementDue: int_('totalPayableStatementDue'),
      totalUnbilledUsage: int_('totalUnbilledUsage'),
      totalCreditExposure: int_('totalCreditExposure'),
      totalAvailableCredit: int_('totalAvailableCredit'),
      cards: [for (final c in json['cards'] as List) CardSummary.fromJson(c)],
    );
  }
}

enum StatementState { paid, overdue, due, closed }

/// One closed billing cycle of a card.
class Statement {
  const Statement({
    required this.id,
    required this.periodStart,
    required this.periodEnd,
    required this.dueDate,
    required this.statementBalance,
    required this.paidAmount,
    required this.remainingDue,
    required this.minPayment,
    required this.state,
  });

  final String id;
  final DateTime periodStart;
  final DateTime periodEnd;
  final DateTime dueDate;

  /// What the cycle added up to, in paise.
  final int statementBalance;
  final int paidAmount;
  final int remainingDue;
  final int minPayment;
  final StatementState state;

  /// Share of the statement already paid, 0 to 1.
  double get paidShare => statementBalance <= 0
      ? 1
      : (paidAmount / statementBalance).clamp(0.0, 1.0);

  factory Statement.fromJson(Object? json) {
    if (json is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final id = json['_id'] ?? json['id'];
    final start = _date(json['periodStart']);
    final end = _date(json['periodEnd']);
    final due = _date(json['dueDate']);
    if (id is! String || start == null || end == null || due == null) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    int int_(String k) {
      final v = json[k];
      return v is num ? v.toInt() : 0;
    }

    final remaining = int_('remainingDue');
    final state = switch (json['status']) {
      _ when remaining == 0 => StatementState.paid,
      'overdue' => StatementState.overdue,
      'paid' => StatementState.paid,
      'closed' => StatementState.closed,
      _ => StatementState.due,
    };
    return Statement(
      id: id,
      periodStart: start,
      periodEnd: end,
      dueDate: due,
      statementBalance: int_('statementBalance') != 0
          ? int_('statementBalance')
          : int_('balance'),
      paidAmount: int_('paidAmount'),
      remainingDue: remaining,
      minPayment: int_('minPayment'),
      state: state,
    );
  }
}

DateTime? _date(Object? v) =>
    v is String ? DateTime.tryParse(v)?.toLocal() : null;

/// The cycle that is still open: spend that has not been billed.
class OpenCycle {
  const OpenCycle({
    required this.unbilledUsage,
    required this.payableStatementDue,
    required this.totalOutstanding,
    required this.periodStart,
    required this.periodEnd,
    required this.dueDate,
    required this.label,
  });

  final int unbilledUsage;
  final int payableStatementDue;
  final int totalOutstanding;
  final DateTime periodStart;
  final DateTime periodEnd;
  final DateTime dueDate;
  final String label;

  static OpenCycle? fromJson(Object? json) {
    if (json is! Map) return null;
    final start = _date(json['periodStart']);
    final end = _date(json['periodEnd']);
    final due = _date(json['dueDate']);
    if (start == null || end == null || due == null) return null;
    int int_(String k) {
      final v = json[k];
      return v is num ? v.toInt() : 0;
    }

    return OpenCycle(
      unbilledUsage: int_('unbilledUsage'),
      payableStatementDue: int_('payableStatementDue'),
      totalOutstanding: int_('totalOutstanding'),
      periodStart: start,
      periodEnd: end,
      dueDate: due,
      label: json['label'] is String ? json['label'] as String : '',
    );
  }
}

/// A card's statements and its open cycle. [message] is the server's note
/// when it has nothing to show (billing dates not set).
class CardStatements {
  const CardStatements({
    required this.statements,
    required this.cycle,
    this.message,
  });
  final List<Statement> statements;
  final OpenCycle? cycle;
  final String? message;

  factory CardStatements.fromJson(Object? json) {
    if (json is! Map || json['statements'] is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return CardStatements(
      statements: [
        for (final s in json['statements'] as List) Statement.fromJson(s),
      ],
      cycle: OpenCycle.fromJson(json['currentCycle']),
      message: json['message'] is String ? json['message'] as String : null,
    );
  }
}

/// Read-only credit card dues over `/api/integrations/credit-cards/*`.
/// Asking for a card's statements makes the server create the record of any
/// closed cycle that lacks one, which is why the screens only ask when a card
/// is opened.
class CreditCardsApi {
  const CreditCardsApi(this._api);
  final ReviewApi _api;

  Future<CreditSummary> summary() async => CreditSummary.fromJson(
    await _api.getJson('/api/integrations/credit-cards/summary'),
  );

  Future<CardStatements> statements(String accountId) async =>
      CardStatements.fromJson(
        await _api.getJson(
          '/api/integrations/credit-cards/$accountId/statements',
        ),
      );
}
