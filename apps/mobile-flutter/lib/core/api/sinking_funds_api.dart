import 'api_error.dart';
import 'goals_api.dart' show ApiCall;

Map<String, dynamic> _map(Object? data) {
  if (data is Map<String, dynamic>) return data;
  if (data is Map) return data.cast<String, dynamic>();
  throw const ApiException(code: 'BAD_RESPONSE', message: '');
}

/// Where a fund stands against its due date, as the server judged it.
enum FundStatus { done, overdue, onTrack, behind }

FundStatus _statusOf(Object? raw) => switch (raw) {
  'done' => FundStatus.done,
  'overdue' => FundStatus.overdue,
  'behind' => FundStatus.behind,
  _ => FundStatus.onTrack,
};

/// One sinking fund from `/api/integrations/sinking-funds`: money set aside
/// month by month for a cost with a date (insurance, tax, a trip). Amounts
/// are paise. The progress fields come from the server, so the app shows
/// them as given and does no money maths of its own.
/// The most one fund can hold, in paise (1e14, the server's limit). A deposit past it is refused.
const maxFundPaise = 100000000000000;

class SinkingFund {
  const SinkingFund({
    required this.id,
    required this.name,
    required this.targetAmount,
    required this.savedAmount,
    required this.dueDate,
    required this.remaining,
    required this.percent,
    required this.monthsLeft,
    required this.suggestedMonthly,
    required this.status,
    this.monthlyAmount,
    this.icon,
    this.isCompleted = false,
  });

  final String id;
  final String name;
  final int targetAmount;
  final int savedAmount;
  final DateTime dueDate;

  /// What is still missing.
  final int remaining;

  /// 0 to 100 as the server rounds it.
  final int percent;
  final int monthsLeft;

  /// What setting aside each month would take to be ready on time.
  final int suggestedMonthly;
  final FundStatus status;

  /// What the person plans to set aside each month, if they said.
  final int? monthlyAmount;
  final String? icon;
  final bool isCompleted;

  bool get done => status == FundStatus.done || isCompleted;

  /// 0.0 to 1.0, for a ring.
  double get progress =>
      targetAmount <= 0 ? 0 : (savedAmount / targetAmount).clamp(0.0, 1.0);

  /// What to show as the month-by-month figure: the person's own plan when
  /// there is one, else what the server suggests.
  int get setAside => monthlyAmount ?? suggestedMonthly;

  factory SinkingFund.fromJson(Map<String, dynamic> j) {
    final id = j['_id'] ?? j['id'];
    final target = j['targetAmount'];
    final due = j['dueDate'];
    // The server keeps the due date as a UTC day, so read the day from the UTC parts: converting to local time
    // would show the day before in zones behind UTC. Kept as a plain calendar day (local midnight).
    final parsedUtc = due is String ? DateTime.tryParse(due)?.toUtc() : null;
    final parsedDue = parsedUtc == null
        ? null
        : DateTime(parsedUtc.year, parsedUtc.month, parsedUtc.day);
    if (id is! String ||
        j['name'] is! String ||
        target is! num ||
        parsedDue == null) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    int whole(String key, [int fallback = 0]) {
      final v = j[key];
      return v is num ? v.toInt() : fallback;
    }

    final saved = whole('savedAmount');
    final icon = j['icon'];
    final monthly = j['monthlyAmount'];
    return SinkingFund(
      id: id,
      name: j['name'] as String,
      targetAmount: target.toInt(),
      savedAmount: saved,
      dueDate: parsedDue,
      remaining: whole(
        'remaining',
        (target.toInt() - saved).clamp(0, target.toInt()),
      ),
      percent: whole('percent'),
      monthsLeft: whole('monthsLeft'),
      suggestedMonthly: whole('suggestedMonthly'),
      status: _statusOf(j['status']),
      monthlyAmount: monthly is num ? monthly.toInt() : null,
      icon: icon is String && icon.isNotEmpty ? icon : null,
      isCompleted: j['isCompleted'] == true,
    );
  }
}

/// What all the funds add up to, as the list answer reports it.
class FundTotals {
  const FundTotals({
    required this.count,
    required this.targetAmount,
    required this.savedAmount,
    required this.remaining,
    required this.monthlyNeeded,
  });
  final int count;
  final int targetAmount;
  final int savedAmount;
  final int remaining;
  final int monthlyNeeded;

  /// 0.0 to 1.0 across every fund together.
  double get progress =>
      targetAmount <= 0 ? 0 : (savedAmount / targetAmount).clamp(0.0, 1.0);

  factory FundTotals.fromJson(Map<String, dynamic> j) {
    int whole(String key) {
      final v = j[key];
      return v is num ? v.toInt() : 0;
    }

    return FundTotals(
      count: whole('count'),
      targetAmount: whole('targetAmount'),
      savedAmount: whole('savedAmount'),
      remaining: whole('remaining'),
      monthlyNeeded: whole('monthlyNeeded'),
    );
  }
}

/// The funds list with its totals.
class FundsResult {
  const FundsResult({required this.funds, required this.totals});
  final List<SinkingFund> funds;
  final FundTotals totals;

  factory FundsResult.fromJson(Map<String, dynamic> j) {
    final list = j['funds'];
    if (list is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final totals = j['totals'];
    return FundsResult(
      funds: [for (final e in list) SinkingFund.fromJson(_map(e))],
      totals: totals is Map
          ? FundTotals.fromJson(totals.cast<String, dynamic>())
          : _sum(list),
    );
  }

  /// Older shape without totals: add the funds up.
  static FundTotals _sum(List<dynamic> list) {
    final funds = [for (final e in list) SinkingFund.fromJson(_map(e))];
    return FundTotals(
      count: funds.length,
      targetAmount: funds.fold(0, (s, f) => s + f.targetAmount),
      savedAmount: funds.fold(0, (s, f) => s + f.savedAmount),
      remaining: funds.fold(0, (s, f) => s + f.remaining),
      monthlyNeeded: funds.fold(0, (s, f) => s + f.suggestedMonthly),
    );
  }
}

/// Which way the savings rate has been heading.
enum SavingsTrend { up, down, flat }

/// One month of income against spending. [rate] is the share of income kept
/// (0.25 is 25%), or null in a month with no income.
class SavingsMonth {
  const SavingsMonth({
    required this.year,
    required this.month,
    required this.income,
    required this.expense,
    required this.saved,
    required this.rate,
  });
  final int year;
  final int month;
  final int income;
  final int expense;
  final int saved;
  final double? rate;

  factory SavingsMonth.fromJson(Map<String, dynamic> j) {
    final year = j['year'];
    final month = j['month'];
    if (year is! num || month is! num) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    int whole(String key) {
      final v = j[key];
      return v is num ? v.toInt() : 0;
    }

    final rate = j['rate'];
    return SavingsMonth(
      year: year.toInt(),
      month: month.toInt(),
      income: whole('income'),
      expense: whole('expense'),
      saved: whole('saved'),
      rate: rate is num ? rate.toDouble() : null,
    );
  }
}

/// The average over the months asked for.
class SavingsAverage {
  const SavingsAverage({
    required this.income,
    required this.expense,
    required this.saved,
    required this.rate,
  });
  final int income;
  final int expense;
  final int saved;
  final double? rate;

  factory SavingsAverage.fromJson(Map<String, dynamic> j) {
    int whole(String key) {
      final v = j[key];
      return v is num ? v.toInt() : 0;
    }

    final rate = j['rate'];
    return SavingsAverage(
      income: whole('income'),
      expense: whole('expense'),
      saved: whole('saved'),
      rate: rate is num ? rate.toDouble() : null,
    );
  }
}

/// `GET /api/integrations/savings-rate`: the months oldest first, ending with
/// this one.
class SavingsRate {
  const SavingsRate({
    required this.months,
    required this.average,
    this.current,
    this.trend,
  });
  final List<SavingsMonth> months;
  final SavingsMonth? current;
  final SavingsAverage average;
  final SavingsTrend? trend;

  /// Whether any month had income, so a rate exists at all.
  bool get hasRate => months.any((m) => m.rate != null);

  factory SavingsRate.fromJson(Map<String, dynamic> j) {
    final months = j['months'];
    if (months is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final list = [for (final e in months) SavingsMonth.fromJson(_map(e))];
    final current = j['current'];
    final average = j['average'];
    return SavingsRate(
      months: list,
      current: current is Map
          ? SavingsMonth.fromJson(current.cast<String, dynamic>())
          : (list.isEmpty ? null : list.last),
      average: average is Map
          ? SavingsAverage.fromJson(average.cast<String, dynamic>())
          : const SavingsAverage(income: 0, expense: 0, saved: 0, rate: null),
      trend: switch (j['trend']) {
        'up' => SavingsTrend.up,
        'down' => SavingsTrend.down,
        'flat' => SavingsTrend.flat,
        _ => null,
      },
    );
  }
}

/// Sinking funds and the savings rate. Server routes under
/// `/api/integrations`: GET and POST `/sinking-funds`, GET, PATCH and DELETE
/// `/sinking-funds/{id}`, POST `/sinking-funds/{id}/contribute`, and GET
/// `/savings-rate`. An older server answers 404, which callers show as
/// "update the server".
class SinkingFundsApi {
  SinkingFundsApi(this._call);
  final ApiCall _call;

  static const _base = '/api/integrations/sinking-funds';

  /// Soonest due first, with the totals.
  Future<FundsResult> list() async =>
      FundsResult.fromJson(_map(await _call('GET', _base)));

  Future<SinkingFund> create({
    required String name,
    required int targetAmount,
    required DateTime dueDate,
    int? monthlyAmount,
    String? icon,
    String? idempotencyKey,
  }) async {
    final body = <String, Object>{
      'name': name,
      'targetAmount': targetAmount,
      'dueDate': _date(dueDate),
      'monthlyAmount': ?monthlyAmount,
      'icon': ?icon,
    };
    return SinkingFund.fromJson(
      _map(
        await _call('POST', _base, body: body, idempotencyKey: idempotencyKey),
      ),
    );
  }

  /// Only what is given changes. [clearMonthly] sends `null`, which removes
  /// the person's own monthly figure so the server's suggestion shows again.
  Future<SinkingFund> update(
    String id, {
    String? name,
    int? targetAmount,
    DateTime? dueDate,
    int? monthlyAmount,
    bool clearMonthly = false,
    String? icon,
    String? idempotencyKey,
  }) async {
    final body = <String, Object?>{
      'name': ?name,
      'targetAmount': ?targetAmount,
      'dueDate': ?(dueDate == null ? null : _date(dueDate)),
      if (clearMonthly)
        'monthlyAmount': null
      else
        'monthlyAmount': ?monthlyAmount,
      'icon': ?icon,
    };
    final data = await _call(
      'PATCH',
      '$_base/$id',
      body: body,
      idempotencyKey: idempotencyKey,
    );
    return SinkingFund.fromJson(_map(data));
  }

  Future<void> delete(String id, {String? idempotencyKey}) async {
    await _call('DELETE', '$_base/$id', idempotencyKey: idempotencyKey);
  }

  /// Puts [paise] in (positive) or takes it out (negative). The server never
  /// lets the saved amount go below zero and applies one key once.
  Future<SinkingFund> contribute(
    String id,
    int paise, {
    String? idempotencyKey,
  }) async {
    final data = await _call(
      'POST',
      '$_base/$id/contribute',
      body: {'amount': paise},
      idempotencyKey: idempotencyKey,
    );
    return SinkingFund.fromJson(_map(data));
  }

  /// [months] is 1 to 24.
  Future<SavingsRate> savingsRate({int months = 6}) async =>
      SavingsRate.fromJson(
        _map(
          await _call('GET', '/api/integrations/savings-rate?months=$months'),
        ),
      );

  /// The chosen calendar day as the instant that day starts in UTC. The server counts months in UTC, so the day
  /// must not shift with the phone's offset (1 Dec in India is not 30 Nov).
  static String _date(DateTime d) =>
      DateTime.utc(d.year, d.month, d.day).toIso8601String();
}
