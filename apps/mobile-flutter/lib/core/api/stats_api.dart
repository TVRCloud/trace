import 'api_error.dart';
import 'review_api.dart';

/// A calendar month, as `GET /api/integrations/stats` names one.
class MonthRef {
  const MonthRef(this.year, this.month);
  final int year;
  final int month;

  /// This month moved by [by] months (negative for earlier), year rolled over.
  MonthRef shift(int by) {
    final index = year * 12 + (month - 1) + by;
    return MonthRef(index ~/ 12, index % 12 + 1);
  }

  /// The wire form the `months` query uses: "2026-9".
  String get wire => '$year-$month';

  int get daysIn => DateTime(year, month + 1, 0).day;

  @override
  bool operator ==(Object other) => other is MonthRef && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => wire;
}

/// One category's spend in paise.
class CategoryTotal {
  const CategoryTotal(this.category, this.total);
  final String category;
  final int total;
}

/// Income, spend and the top categories for one month, all in paise.
class MonthStats {
  const MonthStats({required this.income, required this.expense, required this.byCategory});
  final int income;
  final int expense;
  final List<CategoryTotal> byCategory;

  int get net => income - expense;

  static const empty = MonthStats(income: 0, expense: 0, byCategory: []);

  factory MonthStats.fromJson(Object? json) {
    if (json is! Map) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    int paise(Object? v) => v is num ? v.toInt() : 0;
    final cats = json['byCategory'];
    return MonthStats(
      income: paise(json['income']),
      expense: paise(json['expense']),
      byCategory: [
        if (cats is List)
          for (final c in cats)
            if (c is Map && c['category'] is String) CategoryTotal(c['category'] as String, paise(c['total'])),
      ],
    );
  }
}

/// Spend and income on one day of the anchor month.
class DayTotal {
  const DayTotal({required this.day, required this.income, required this.expense});
  final int day;
  final int income;
  final int expense;
}

/// The anchor month's own stats and days, plus one entry per month asked for
/// in `months`.
class StatsResult {
  const StatsResult({required this.anchor, required this.stats, required this.daily, required this.history});
  final MonthRef anchor;
  final MonthStats stats;
  final List<DayTotal> daily;
  final Map<MonthRef, MonthStats> history;
}

/// An older server has no `history` or `daily` in its stats answer. This is
/// reported the same way as a missing route, so screens show "Update the
/// server" through `isOldServer`.
const _tooOld = ApiException(code: 'SERVER_TOO_OLD', message: '', status: 404);

/// `GET /api/integrations/stats` (month totals, a day by day list and a run of
/// months, from the same pipeline as the web analytics page).
class StatsApi {
  const StatsApi(this._api);
  final ReviewApi _api;

  /// [anchor] picks the month whose `daily` and categories come back at the
  /// top level; [months] (at most 24) fills `history`.
  Future<StatsResult> fetch({required MonthRef anchor, List<MonthRef> months = const []}) async {
    final q = StringBuffer('/api/integrations/stats?month=${anchor.month}&year=${anchor.year}');
    if (months.isNotEmpty) q.write('&months=${months.map((m) => m.wire).join(',')}');
    final data = await _api.getJson(q.toString());
    return parseStats(data, anchor: anchor, wantHistory: months.isNotEmpty);
  }
}

/// Reads a stats answer. Throws [ApiException] `BAD_RESPONSE` for something that
/// is not one, and the old-server error when `daily` (or `history`, when asked
/// for) is missing.
StatsResult parseStats(Object? data, {required MonthRef anchor, bool wantHistory = false}) {
  if (data is! Map) throw const ApiException(code: 'BAD_RESPONSE', message: '');
  final daily = data['daily'];
  final history = data['history'];
  if (daily is! List || (wantHistory && history is! List)) throw _tooOld;
  return StatsResult(
    anchor: anchor,
    stats: MonthStats.fromJson(data),
    daily: [
      for (final d in daily)
        if (d is Map)
          DayTotal(
            day: (d['day'] as num?)?.toInt() ?? 0,
            income: (d['income'] as num?)?.toInt() ?? 0,
            expense: (d['expense'] as num?)?.toInt() ?? 0,
          ),
    ],
    history: {
      if (history is List)
        for (final h in history)
          if (h is Map && h['year'] is num && h['month'] is num)
            MonthRef((h['year'] as num).toInt(), (h['month'] as num).toInt()): MonthStats.fromJson(h['stats']),
    },
  );
}
