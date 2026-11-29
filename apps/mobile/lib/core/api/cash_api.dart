import 'api_error.dart';
import 'goals_api.dart' show ApiCall;

/// The cash account as `/api/integrations/cash` reports it. Paise.
class CashAccount {
  const CashAccount({
    required this.id,
    required this.name,
    required this.balance,
    this.lowBalanceAt,
  });
  final String id;
  final String name;
  final int balance;

  /// The line this account set itself, or null when it uses the default.
  final int? lowBalanceAt;

  factory CashAccount.fromJson(Map<String, dynamic> j) {
    final id = j['_id'] ?? j['id'];
    final name = j['name'];
    final balance = j['balance'];
    if (id is! String || name is! String || balance is! num) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final low = j['lowBalanceAt'];
    return CashAccount(
      id: id,
      name: name,
      balance: balance.toInt(),
      lowBalanceAt: low is num ? low.toInt() : null,
    );
  }
}

/// One ATM withdrawal: a transfer from a bank account into cash.
class CashWithdrawal {
  const CashWithdrawal({
    required this.id,
    required this.amount,
    required this.date,
    this.fromAccountId,
    this.description,
  });
  final String id;
  final int amount;
  final DateTime date;
  final String? fromAccountId;
  final String? description;

  factory CashWithdrawal.fromJson(Map<String, dynamic> j) {
    final id = j['_id'] ?? j['id'];
    final amount = j['amount'];
    final date = j['date'];
    if (id is! String ||
        amount is! num ||
        date is! String ||
        DateTime.tryParse(date) == null) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final from = j['fromAccountId'];
    final desc = j['description'];
    return CashWithdrawal(
      id: id,
      amount: amount.toInt(),
      date: DateTime.parse(date).toLocal(),
      fromAccountId: from is String ? from : null,
      description: desc is String && desc.isNotEmpty ? desc : null,
    );
  }
}

/// The whole answer of `GET` and `POST /api/integrations/cash`.
class CashSummary {
  const CashSummary({
    required this.account,
    required this.lowBalanceAt,
    required this.lowBalanceIsDefault,
    required this.isLow,
    required this.withdrawn,
    required this.withdrawals,
    required this.spent,
    required this.recent,
  });

  /// Null until the person has a cash account.
  final CashAccount? account;

  /// The line in force: the one they set, or the server's default.
  final int lowBalanceAt;
  final bool lowBalanceIsDefault;
  final bool isLow;

  /// Last 30 days: money taken out of banks into cash, how many times, and
  /// what was spent from cash.
  final int withdrawn;
  final int withdrawals;
  final int spent;
  final List<CashWithdrawal> recent;

  bool get hasAccount => account != null;

  /// 0.0 to 1.0 for the bar: the low line sits at the half way mark, so a
  /// balance at the line reads as half full and double the line as full.
  double get level {
    final a = account;
    if (a == null || lowBalanceAt <= 0) {
      return a != null && a.balance > 0 ? 1 : 0;
    }
    return (a.balance / (lowBalanceAt * 2)).clamp(0.0, 1.0);
  }

  factory CashSummary.fromJson(Map<String, dynamic> j) {
    final account = j['account'];
    final low = j['lowBalanceAt'];
    final last = j['last30Days'];
    final recent = j['recentWithdrawals'];
    if (low is! num || last is! Map || (account != null && account is! Map)) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    int n(Object? v) => v is num ? v.toInt() : 0;
    return CashSummary(
      account: account == null
          ? null
          : CashAccount.fromJson((account as Map).cast<String, dynamic>()),
      lowBalanceAt: low.toInt(),
      lowBalanceIsDefault: j['lowBalanceIsDefault'] == true,
      isLow: j['isLow'] == true,
      withdrawn: n(last['withdrawn']),
      withdrawals: n(last['withdrawals']),
      spent: n(last['spent']),
      recent: [
        if (recent is List)
          for (final e in recent)
            if (e is Map) CashWithdrawal.fromJson(e.cast<String, dynamic>()),
      ],
    );
  }
}

/// The cash account over `/api/integrations/cash`: `GET` reads it, `POST`
/// creates it (first call) or changes its name and low-cash line (later
/// calls). An older server answers 404, shown as "update the server".
class CashApi {
  CashApi(this._call);
  final ApiCall _call;

  static const _path = '/api/integrations/cash';

  Future<CashSummary> summary() async => _parse(await _call('GET', _path));

  /// Makes sure a cash account exists. [openingBalance] only counts when it
  /// is created. Pass [useDefaultLine] to drop a custom low-cash line.
  Future<CashSummary> save({
    String? name,
    int? openingBalance,
    int? lowBalanceAt,
    bool useDefaultLine = false,
    String? idempotencyKey,
  }) async {
    final body = <String, Object?>{
      'name': ?name,
      'openingBalance': ?openingBalance,
      if (useDefaultLine)
        'lowBalanceAt': null
      else
        'lowBalanceAt': ?lowBalanceAt,
    };
    return _parse(
      await _call('POST', _path, body: body, idempotencyKey: idempotencyKey),
    );
  }

  static CashSummary _parse(Object? data) {
    if (data is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return CashSummary.fromJson(data.cast<String, dynamic>());
  }
}
