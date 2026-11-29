// Overview (`GET /api/overview`, issue #21): everything the Overview tab shows in one request. Plain Dart.
// Amounts are integer paise; days are YYYY-MM-DD in the person's time zone.
import 'api_error.dart';
import 'review_api.dart';

int _int(Object? v) => v is num ? v.toInt() : 0;

Map<String, dynamic> _map(Object? v) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return v.cast<String, dynamic>();
  throw const ApiException(code: 'BAD_RESPONSE', message: '');
}

/// One day of a period.
class OverviewDay {
  const OverviewDay({required this.date, required this.spent, required this.future});

  factory OverviewDay.fromJson(Object? json) {
    final m = _map(json);
    final date = m['date'];
    if (date is! String) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    return OverviewDay(date: date, spent: _int(m['spent']), future: m['future'] == true);
  }

  final String date;
  final int spent;

  /// After today: drawn as an empty stub, never as zero spend.
  final bool future;
}

/// This week or this month so far.
class OverviewPeriod {
  const OverviewPeriod({
    required this.from,
    required this.spent,
    required this.income,
    required this.previousSpent,
    required this.days,
    this.usualDay,
  });

  factory OverviewPeriod.fromJson(Object? json) {
    final m = _map(json);
    final days = m['days'];
    return OverviewPeriod(
      from: (m['from'] as String?) ?? '',
      spent: _int(m['spent']),
      income: _int(m['income']),
      previousSpent: _int(m['previousSpent']),
      days: [
        if (days is List)
          for (final d in days) OverviewDay.fromJson(d),
      ],
      usualDay: m['usualDay'] is num ? _int(m['usualDay']) : null,
    );
  }

  /// First day of the period.
  final String from;
  final int spent;
  final int income;

  /// Spent over the same stretch of the previous week or month ("by now last week").
  final int previousSpent;

  /// Every day of the period up to today (the week: all 7, later ones 0 and [OverviewDay.future]).
  final List<OverviewDay> days;

  /// The month only: what a usual day costs so far.
  final int? usualDay;
}

/// A category's spending this month.
class CategorySpend {
  const CategorySpend({required this.categoryId, required this.spent});
  final String categoryId;
  final int spent;
}

/// The month's active budgets in total (the count includes paused ones).
class OverviewBudgets {
  const OverviewBudgets({this.count = 0, this.limit = 0, this.spent = 0});
  final int count;
  final int limit;
  final int spent;
}

class Overview {
  const Overview({
    required this.today,
    required this.week,
    required this.month,
    this.byCategory = const [],
    this.recent = const [],
    this.budgets = const OverviewBudgets(),
    this.reviewCount = 0,
  });

  factory Overview.fromJson(Object? json) {
    final m = _map(json);
    final today = m['today'];
    if (today is! String || m['week'] is! Map || m['month'] is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final cats = m['byCategory'];
    final recent = m['recent'];
    final b = m['budgets'];
    return Overview(
      today: today,
      week: OverviewPeriod.fromJson(m['week']),
      month: OverviewPeriod.fromJson(m['month']),
      byCategory: [
        if (cats is List)
          for (final c in cats)
            if (c is Map && c['categoryId'] is String)
              CategorySpend(categoryId: c['categoryId'] as String, spent: _int(c['spent'])),
      ],
      recent: [
        if (recent is List)
          for (final r in recent) _map(r),
      ],
      budgets: b is Map
          ? OverviewBudgets(count: _int(b['count']), limit: _int(b['limit']), spent: _int(b['spent']))
          : const OverviewBudgets(),
      reviewCount: _int(m['reviewCount']),
    );
  }

  /// Today in the person's time zone.
  final String today;
  final OverviewPeriod week;
  final OverviewPeriod month;
  final List<CategorySpend> byCategory;

  /// The latest 3 transactions, as raw rows (the shape of `GET /api/transactions` items).
  final List<Map<String, dynamic>> recent;
  final OverviewBudgets budgets;

  /// Captured payments to confirm plus messages that could not be matched.
  final int reviewCount;
}

/// `GET /api/overview`.
class OverviewApi {
  const OverviewApi(this._api);
  final ReviewApi _api;

  Future<Overview> get() async => Overview.fromJson(await _api.getJson('/api/overview'));
}
