import 'api_error.dart';
import 'review_api.dart';

int _int(Object? v, [int fallback = 0]) => v is num ? v.toInt() : fallback;

Never _bad() => throw const ApiException(code: 'BAD_RESPONSE', message: '');

/// The week a review covers, Monday to Sunday on the person's clock.
class WeekInfo {
  const WeekInfo({
    required this.start,
    required this.startDate,
    required this.endDate,
    required this.timeZone,
    required this.isComplete,
  });

  /// The first instant of the week.
  final DateTime start;

  /// First and last day as the server writes them, `yyyy-mm-dd`. The phone
  /// never works the week out again, it only moves by whole weeks.
  final String startDate;
  final String endDate;
  final String timeZone;

  /// False while the week is still going: only finished days are judged.
  final bool isComplete;

  DateTime get first => parseDay(startDate);
  DateTime get last => parseDay(endDate);

  factory WeekInfo.fromJson(Object? json) {
    if (json is! Map) _bad();
    final startDate = json['startDate'];
    final endDate = json['endDate'];
    if (startDate is! String ||
        endDate is! String ||
        DateTime.tryParse(startDate) == null ||
        DateTime.tryParse(endDate) == null) {
      _bad();
    }
    return WeekInfo(
      start:
          DateTime.tryParse('${json['start']}')?.toLocal() ??
          DateTime.parse(startDate),
      startDate: startDate,
      endDate: endDate,
      timeZone: json['timeZone'] is String ? json['timeZone'] as String : '',
      isComplete: json['isComplete'] != false,
    );
  }
}

/// A `yyyy-mm-dd` day as a local date with no time of day.
DateTime parseDay(String s) {
  final d = DateTime.parse(s);
  return DateTime(d.year, d.month, d.day);
}

/// A date as `yyyy-mm-dd`.
String dayString(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class WeekTotals {
  const WeekTotals({
    required this.spent,
    required this.income,
    required this.net,
    required this.previousSpent,
    required this.changeAmount,
    required this.changePercent,
  });

  /// Paise. A confirmed refund already comes off `spent`.
  final int spent;
  final int income;
  final int net;
  final int previousSpent;

  /// Spent minus the week before; negative means less was spent.
  final int changeAmount;

  /// Whole percent, or null when the week before had no spending.
  final double? changePercent;

  bool get hasPrevious => previousSpent > 0;

  factory WeekTotals.fromJson(Object? json) {
    if (json is! Map) _bad();
    final change = json['change'];
    final percent = change is Map ? change['percent'] : null;
    return WeekTotals(
      spent: _int(json['spent']),
      income: _int(json['income']),
      net: _int(json['net']),
      previousSpent: _int(json['previousSpent']),
      changeAmount: change is Map ? _int(change['amount']) : 0,
      changePercent: percent is num ? percent.toDouble() : null,
    );
  }
}

class WeekCategory {
  const WeekCategory({
    required this.category,
    required this.total,
    required this.share,
  });
  final String category;
  final int total;

  /// Whole percent of the week's spending.
  final int share;
}

class WeekMerchant {
  const WeekMerchant({
    required this.merchant,
    required this.total,
    required this.count,
  });
  final String merchant;
  final int total;
  final int count;
}

class BiggestExpense {
  const BiggestExpense({
    required this.amount,
    required this.category,
    required this.date,
    this.id,
    this.description,
  });
  final String? id;
  final int amount;
  final String? description;
  final String category;
  final DateTime date;
}

class WeekDay {
  const WeekDay({required this.date, required this.spent});

  /// Local date, no time of day.
  final DateTime date;
  final int spent;
}

class WeekBudgetItem {
  const WeekBudgetItem({
    required this.category,
    required this.spent,
    required this.limit,
    required this.percent,
  });
  final String category;
  final int spent;
  final int limit;
  final int percent;
}

/// How the month's budgets stand. Month to date as of [asOf], so it includes
/// spending after the week being looked at.
class WeekBudgets {
  const WeekBudgets({
    required this.asOf,
    required this.total,
    required this.over,
    required this.near,
    required this.items,
  });
  final DateTime asOf;
  final int total;
  final int over;
  final int near;
  final List<WeekBudgetItem> items;
}

class WeekSpendLimit {
  const WeekSpendLimit({
    required this.dailyAmount,
    required this.daysWithin,
    required this.daysOver,
    required this.daysTracked,
  });
  final int? dailyAmount;
  final int daysWithin;
  final int daysOver;
  final int daysTracked;
}

/// Weekly notification settings: off until the person turns them on.
class WeeklySettings {
  const WeeklySettings({this.enabled = false, this.day = 1});
  final bool enabled;

  /// 0 is Sunday, 1 Monday, up to 6 Saturday.
  final int day;

  factory WeeklySettings.fromJson(Object? json) {
    if (json is! Map) return const WeeklySettings();
    return WeeklySettings(
      enabled: json['enabled'] == true,
      day: _int(json['day'], 1).clamp(0, 6),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WeeklySettings && other.enabled == enabled && other.day == day;

  @override
  int get hashCode => Object.hash(enabled, day);
}

/// One week looked back on, from `GET /api/integrations/weekly-review`.
class WeeklyReview {
  const WeeklyReview({
    required this.week,
    required this.totals,
    required this.topCategories,
    required this.topMerchants,
    required this.days,
    required this.noSpendDays,
    required this.unreviewed,
    required this.highlights,
    required this.settings,
    this.biggestExpense,
    this.budgets,
    this.spendLimit,
  });

  final WeekInfo week;
  final WeekTotals totals;
  final List<WeekCategory> topCategories;
  final List<WeekMerchant> topMerchants;
  final BiggestExpense? biggestExpense;

  /// Seven days, Monday first.
  final List<WeekDay> days;
  final int noSpendDays;
  final WeekBudgets? budgets;
  final WeekSpendLimit? spendLimit;

  /// How many captured transactions wait in Review right now.
  final int unreviewed;
  final List<String> highlights;
  final WeeklySettings settings;

  /// A week with nothing spent and nothing earned.
  bool get quiet =>
      totals.spent <= 0 && totals.income <= 0 && topCategories.isEmpty;

  factory WeeklyReview.fromJson(Object? json) {
    if (json is! Map) _bad();
    final week = WeekInfo.fromJson(json['week']);
    final totals = WeekTotals.fromJson(json['totals']);
    List<T> list<T>(Object? v, T? Function(Map m) f) => [
      if (v is List)
        for (final e in v)
          if (e is Map) ?f(e),
    ];
    final big = json['biggestExpense'];
    final bud = json['budgets'];
    final lim = json['spendLimit'];
    final days = list<WeekDay>(json['days'], (m) {
      final d = m['date'];
      if (d is! String || DateTime.tryParse(d) == null) return null;
      return WeekDay(date: parseDay(d), spent: _int(m['spent']));
    });
    return WeeklyReview(
      week: week,
      totals: totals,
      topCategories: list<WeekCategory>(
        json['topCategories'],
        (m) => m['category'] is String
            ? WeekCategory(
                category: m['category'] as String,
                total: _int(m['total']),
                share: _int(m['share']),
              )
            : null,
      ),
      topMerchants: list<WeekMerchant>(
        json['topMerchants'],
        (m) => m['merchant'] is String
            ? WeekMerchant(
                merchant: m['merchant'] as String,
                total: _int(m['total']),
                count: _int(m['count']),
              )
            : null,
      ),
      biggestExpense: big is Map && _int(big['amount']) > 0
          ? BiggestExpense(
              id: big['id'] as String?,
              amount: _int(big['amount']),
              description: big['description'] as String?,
              category: '${big['category'] ?? 'other'}',
              date:
                  DateTime.tryParse('${big['date']}')?.toLocal() ?? week.first,
            )
          : null,
      days: days.length == 7 ? days : _sevenDays(week, days),
      noSpendDays: _int(json['noSpendDays']),
      budgets: bud is Map
          ? WeekBudgets(
              asOf:
                  DateTime.tryParse('${bud['asOf']}')?.toLocal() ??
                  DateTime.now(),
              total: _int(bud['total']),
              over: _int(bud['over']),
              near: _int(bud['near']),
              items: list<WeekBudgetItem>(
                bud['items'],
                (m) => m['category'] is String
                    ? WeekBudgetItem(
                        category: m['category'] as String,
                        spent: _int(m['spent']),
                        limit: _int(m['limit']),
                        percent: _int(m['percent']),
                      )
                    : null,
              ),
            )
          : null,
      spendLimit: lim is Map
          ? WeekSpendLimit(
              dailyAmount: lim['dailyAmount'] is num
                  ? (lim['dailyAmount'] as num).toInt()
                  : null,
              daysWithin: _int(lim['daysWithin']),
              daysOver: _int(lim['daysOver']),
              daysTracked: _int(lim['daysTracked']),
            )
          : null,
      unreviewed: _int(json['unreviewed']),
      highlights: [
        if (json['highlights'] is List)
          for (final h in json['highlights'] as List)
            if (h is String && h.trim().isNotEmpty) h,
      ],
      settings: WeeklySettings.fromJson(json['settings']),
    );
  }
}

/// Seven days from the week's first day when the server sent fewer, so the
/// strip always has a bar per day.
List<WeekDay> _sevenDays(WeekInfo week, List<WeekDay> have) {
  final by = {for (final d in have) dayString(d.date): d.spent};
  final first = week.first;
  return [
    for (var i = 0; i < 7; i++)
      WeekDay(
        date: DateTime(first.year, first.month, first.day + i),
        spent:
            by[dayString(DateTime(first.year, first.month, first.day + i))] ??
            0,
      ),
  ];
}

/// The weekly review over `/api/integrations/weekly-review`. Saving settings
/// sends an Idempotency-Key; pass the one made for the person's action so a
/// retry is applied once.
class WeeklyReviewApi {
  const WeeklyReviewApi(this._api);
  final ReviewApi _api;

  static const _base = '/api/integrations/weekly-review';

  /// The review of the week that contains [week] (`yyyy-mm-dd`), or of the
  /// last completed week when null.
  Future<WeeklyReview> get({String? week}) async => WeeklyReview.fromJson(
    await _api.getJson(
      week == null ? _base : '$_base?week=${Uri.encodeQueryComponent(week)}',
    ),
  );

  /// Saves only the fields given.
  Future<WeeklySettings> saveSettings({
    bool? enabled,
    int? day,
    String? idempotencyKey,
  }) async {
    final data = await _api.mutateJson(
      'PATCH',
      '$_base/settings',
      body: {'enabled': ?enabled, 'day': ?day},
      idempotencyKey: idempotencyKey,
    );
    return WeeklySettings.fromJson(data);
  }
}
