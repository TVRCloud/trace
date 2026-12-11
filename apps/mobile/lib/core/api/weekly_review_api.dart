// Weekly review (`GET /api/insights/weekly?week=YYYY-MM-DD`, issue #42). Plain Dart. Amounts are integer paise;
// days are YYYY-MM-DD in the person's time zone.
import 'api_error.dart';
import 'review_api.dart';

int _int(Object? v) => v is num ? v.toInt() : 0;

Map<String, dynamic> _map(Object? v) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return v.cast<String, dynamic>();
  throw const ApiException(code: 'BAD_RESPONSE', message: '');
}

/// A category's spending in the week; [categoryId] is null for payments with no category.
class WeeklyCategory {
  const WeeklyCategory({required this.categoryId, required this.spent});
  final String? categoryId;
  final int spent;
}

/// One of the week's biggest payments.
class WeeklyPayment {
  const WeeklyPayment({
    required this.id,
    required this.payee,
    required this.categoryId,
    required this.amount,
    required this.localDate,
  });
  final String id;
  final String payee;
  final String? categoryId;
  final int amount;
  final String localDate;
}

/// A budget that is close to or past its limit this month.
class WeeklyBudgetNear {
  const WeeklyBudgetNear({
    required this.categoryId,
    required this.spent,
    required this.limit,
    required this.over,
  });
  final String categoryId;
  final int spent;
  final int limit;
  final bool over;
}

class WeeklyReview {
  const WeeklyReview({
    required this.from,
    required this.to,
    required this.running,
    required this.spent,
    required this.income,
    required this.previousSpent,
    this.topCategories = const [],
    this.biggest = const [],
    this.daysOverLimit,
    this.budgetsNearLimit = const [],
    this.split,
  });

  factory WeeklyReview.fromJson(Object? json) {
    final m = _map(json);
    final from = m['from'];
    final to = m['to'];
    if (from is! String || to is! String) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final top = m['topCategories'];
    final big = m['biggest'];
    final near = m['budgetsNearLimit'];
    return WeeklyReview(
      from: from,
      to: to,
      running: m['running'] == true,
      spent: _int(m['spent']),
      income: _int(m['income']),
      previousSpent: _int(m['previousSpent']),
      topCategories: [
        if (top is List)
          for (final c in top)
            if (c is Map)
              WeeklyCategory(
                categoryId: c['categoryId'] as String?,
                spent: _int(c['spent']),
              ),
      ],
      biggest: [
        if (big is List)
          for (final p in big)
            if (p is Map && p['id'] is String)
              WeeklyPayment(
                id: p['id'] as String,
                payee: (p['payee'] as String?) ?? '',
                categoryId: p['categoryId'] as String?,
                amount: _int(p['amount']),
                localDate: (p['localDate'] as String?) ?? '',
              ),
      ],
      daysOverLimit: m['daysOverLimit'] is num
          ? _int(m['daysOverLimit'])
          : null,
      budgetsNearLimit: [
        if (near is List)
          for (final b in near)
            if (b is Map && b['categoryId'] is String)
              WeeklyBudgetNear(
                categoryId: b['categoryId'] as String,
                spent: _int(b['spent']),
                limit: _int(b['limit']),
                over: b['over'] == true,
              ),
      ],
      split: WeeklySplit.tryParse(m['split']),
    );
  }

  /// First and last day of the week.
  final String from;
  final String to;

  /// True while the week has not ended.
  final bool running;
  final int spent;
  final int income;

  /// Spent in the week before (the same number of days while [running]).
  final int previousSpent;
  final List<WeeklyCategory> topCategories;
  final List<WeeklyPayment> biggest;

  /// Null when no daily limit is set.
  final int? daysOverLimit;
  final List<WeeklyBudgetNear> budgetsNearLimit;

  /// Needs and wants this week, while the split is on (ADR 0036); null otherwise and on an older server.
  final WeeklySplit? split;

  /// Nothing spent and nothing earned.
  bool get isEmpty => spent == 0 && income == 0 && biggest.isEmpty;
}

/// The weekly review's split line (ADR 0036): needs and wants spent this week, and the wants share of take-home pay
/// this month against the plan's.
class WeeklySplit {
  const WeeklySplit({required this.needs, required this.wants, this.wantsShare, this.wantsPlan});

  static WeeklySplit? tryParse(Object? json) {
    if (json is! Map) return null;
    int? pct(List<String> keys) {
      for (final k in keys) {
        if (json[k] is num) return (json[k] as num).round();
      }
      return null;
    }

    return WeeklySplit(
      needs: _int(json['needs']),
      wants: _int(json['wants']),
      wantsShare: pct(const ['wantsShare', 'wantsPercent', 'wantsMonthPercent']),
      wantsPlan: pct(const ['wantsPlan', 'wantsTarget', 'planWants', 'wantsPlanPercent']),
    );
  }

  final int needs;
  final int wants;

  /// Whole percent of take-home pay spent on wants this month.
  final int? wantsShare;

  /// The plan's wants percent.
  final int? wantsPlan;
}

/// `GET /api/insights/weekly`.
class WeeklyReviewApi {
  const WeeklyReviewApi(this._api);
  final ReviewApi _api;

  /// [week] is any day (YYYY-MM-DD) in the wanted week; null asks for the current one.
  Future<WeeklyReview> get({String? week}) async => WeeklyReview.fromJson(
    await _api.getJson(
      week == null ? '/api/insights/weekly' : '/api/insights/weekly?week=$week',
    ),
  );
}
