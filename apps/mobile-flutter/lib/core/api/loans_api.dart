import 'api_error.dart';
import 'goals_api.dart' show ApiCall;

/// Which way the money went. The server calls them `given` and `received`.
enum LoanDirection {
  /// You lent it: the other person owes you.
  lent('given'),

  /// You borrowed it: you owe the other person.
  borrowed('received');

  const LoanDirection(this.wire);
  final String wire;

  static LoanDirection? parse(Object? v) {
    for (final d in values) {
      if (d.wire == v) return d;
    }
    return null;
  }
}

/// One loan from `/api/integrations/loans`. Amounts are paise.
class Loan {
  const Loan({
    required this.id,
    required this.direction,
    required this.counterparty,
    required this.principal,
    required this.remaining,
    required this.startDate,
    required this.isSettled,
    this.interestRate = 0,
    this.dueDate,
    this.description,
    this.settledAt,
    this.externalLoanId,
  });

  final String id;
  final LoanDirection direction;
  final String counterparty;
  final int principal;
  final int remaining;
  final DateTime startDate;
  final bool isSettled;

  /// Percent a year; 0 when there is no interest.
  final double interestRate;
  final DateTime? dueDate;
  final String? description;
  final DateTime? settledAt;
  final String? externalLoanId;

  /// What is still outstanding. A loan marked settled counts as nothing owed
  /// even when the server kept a remaining amount.
  int get owed => isSettled ? 0 : remaining;

  int get repaid => (principal - owed).clamp(0, principal);

  /// Share repaid, 0.0 to 1.0.
  double get progress =>
      principal <= 0 ? 0 : (repaid / principal).clamp(0.0, 1.0);

  bool get isLent => direction == LoanDirection.lent;

  /// Open and past its due date (the due day itself is not overdue).
  bool isOverdue(DateTime now) {
    final d = dueDate;
    if (d == null || isSettled) return false;
    final today = DateTime(now.year, now.month, now.day);
    return DateTime(d.year, d.month, d.day).isBefore(today);
  }

  Loan copyWith({int? remaining, bool? isSettled, DateTime? settledAt}) => Loan(
    id: id,
    direction: direction,
    counterparty: counterparty,
    principal: principal,
    remaining: remaining ?? this.remaining,
    startDate: startDate,
    isSettled: isSettled ?? this.isSettled,
    interestRate: interestRate,
    dueDate: dueDate,
    description: description,
    settledAt: settledAt ?? this.settledAt,
    externalLoanId: externalLoanId,
  );

  factory Loan.fromJson(Map<String, dynamic> j) {
    final id = j['_id'] ?? j['id'];
    final direction = LoanDirection.parse(j['direction']);
    final principal = j['principalAmount'];
    final start = j['startDate'];
    if (id is! String ||
        direction == null ||
        j['counterparty'] is! String ||
        principal is! num ||
        start is! String ||
        DateTime.tryParse(start) == null) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final remaining = j['remainingAmount'];
    final due = j['dueDate'];
    final settledAt = j['settledAt'];
    final rate = j['interestRate'];
    final desc = j['description'];
    final ext = j['externalLoanId'];
    return Loan(
      id: id,
      direction: direction,
      counterparty: j['counterparty'] as String,
      principal: principal.toInt(),
      remaining: remaining is num ? remaining.toInt() : principal.toInt(),
      startDate: DateTime.parse(start).toLocal(),
      isSettled: j['isSettled'] == true,
      interestRate: rate is num ? rate.toDouble() : 0,
      dueDate: due is String ? DateTime.tryParse(due)?.toLocal() : null,
      description: desc is String && desc.isNotEmpty ? desc : null,
      settledAt: settledAt is String
          ? DateTime.tryParse(settledAt)?.toLocal()
          : null,
      externalLoanId: ext is String && ext.isNotEmpty ? ext : null,
    );
  }
}

/// One payment toward a loan.
class Repayment {
  const Repayment({
    required this.id,
    required this.amount,
    required this.date,
    this.note,
    this.accountId,
  });

  final String id;
  final int amount;
  final DateTime date;
  final String? note;
  final String? accountId;

  factory Repayment.fromJson(Map<String, dynamic> j) {
    final id = j['_id'] ?? j['id'];
    final amount = j['amount'];
    final date = j['date'];
    if (id is! String ||
        amount is! num ||
        date is! String ||
        DateTime.tryParse(date) == null) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final note = j['note'];
    final account = j['account'];
    return Repayment(
      id: id,
      amount: amount.toInt(),
      date: DateTime.parse(date).toLocal(),
      note: note is String && note.isNotEmpty ? note : null,
      accountId: account is String ? account : null,
    );
  }
}

/// What the server answered to a new repayment.
class RepaymentResult {
  const RepaymentResult({required this.repayment, required this.isSettled});
  final Repayment repayment;

  /// The loan is now fully repaid.
  final bool isSettled;
}

/// Loans and repayments. Server routes (all under `/api/integrations/loans`):
/// GET and POST the list, GET, PATCH and DELETE `{id}`, GET and POST
/// `{id}/repayments`. An older server answers 404, which the caller shows as
/// "update the server".
class LoansApi {
  LoansApi(this._call);
  final ApiCall _call;

  static const _base = '/api/integrations/loans';

  /// Newest first (the server's order); settled loans included.
  Future<List<Loan>> list() async {
    final data = await _call('GET', _base);
    if (data is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return [for (final e in data) Loan.fromJson(_map(e))];
  }

  /// With [accountId] the server also books the principal as a transaction on
  /// that account and moves its balance.
  Future<Loan> create({
    required LoanDirection direction,
    required String counterparty,
    required int principal,
    required DateTime startDate,
    DateTime? dueDate,
    double? interestRate,
    String? accountId,
    String? idempotencyKey,
  }) async {
    final body = <String, Object>{
      'direction': direction.wire,
      'counterparty': counterparty,
      'principalAmount': principal,
      'startDate': _day(startDate),
      'dueDate': ?(dueDate == null ? null : _day(dueDate)),
      'interestRate': ?interestRate,
      'accountId': ?accountId,
    };
    return Loan.fromJson(
      _map(
        await _call('POST', _base, body: body, idempotencyKey: idempotencyKey),
      ),
    );
  }

  /// Only the fields given change. The server cannot clear a due date, and
  /// the amount, direction and start date are fixed once a loan exists.
  Future<Loan> update(
    String id, {
    String? counterparty,
    DateTime? dueDate,
    bool? isSettled,
    String? description,
    double? interestRate,
    String? idempotencyKey,
  }) async {
    final body = <String, Object>{
      'counterparty': ?counterparty,
      'dueDate': ?(dueDate == null ? null : _day(dueDate)),
      'isSettled': ?isSettled,
      'description': ?description,
      'interestRate': ?interestRate,
    };
    return Loan.fromJson(
      _map(
        await _call(
          'PATCH',
          '$_base/$id',
          body: body,
          idempotencyKey: idempotencyKey,
        ),
      ),
    );
  }

  /// Also reverses the account effect of the loan and its repayments.
  Future<void> delete(String id, {String? idempotencyKey}) async {
    await _call('DELETE', '$_base/$id', idempotencyKey: idempotencyKey);
  }

  /// Newest first.
  Future<List<Repayment>> repayments(String loanId) async {
    final data = await _call('GET', '$_base/$loanId/repayments');
    if (data is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return [for (final e in data) Repayment.fromJson(_map(e))];
  }

  /// With [accountId] the server also books it as a transaction on that
  /// account (income for a loan you lent, expense for one you borrowed).
  Future<RepaymentResult> addRepayment(
    String loanId, {
    required int amount,
    required DateTime date,
    String? note,
    String? accountId,
    String? idempotencyKey,
  }) async {
    final body = <String, Object>{
      'amount': amount,
      'date': _day(date),
      'note': ?note,
      'accountId': ?accountId,
    };
    final m = _map(
      await _call(
        'POST',
        '$_base/$loanId/repayments',
        body: body,
        idempotencyKey: idempotencyKey,
      ),
    );
    return RepaymentResult(
      repayment: Repayment.fromJson(m),
      isSettled: m['isSettled'] == true,
    );
  }

  /// The chosen calendar day as the instant that day starts on this phone.
  static String _day(DateTime d) =>
      DateTime(d.year, d.month, d.day).toUtc().toIso8601String();

  static Map<String, dynamic> _map(Object? data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return data.cast<String, dynamic>();
    throw const ApiException(code: 'BAD_RESPONSE', message: '');
  }
}
