import 'home.dart';

/// Spent against a limit for one window (today or this week). Amounts are paise.
/// [limit], [left] and [percent] are null when there is no limit, or it is paused.
class LimitBar {
  const LimitBar({required this.spent, this.limit, this.left, this.percent});

  factory LimitBar.fromJson(Object? j) {
    final m = j is Map ? j : const {};
    int? n(String k) => m[k] is num ? (m[k] as num).round() : null;
    return LimitBar(spent: n('spent') ?? 0, limit: n('limit'), left: n('left'), percent: n('percent'));
  }

  final int spent;
  final int? limit;
  final int? left;
  final int? percent;

  bool get hasLimit => limit != null;
  bool get over => left != null && left! < 0;
}

/// One entry of the limit's change history: the amounts in force from the
/// start of local day [from] until the next entry. Paise, null for none.
class LimitChange {
  const LimitChange({required this.from, required this.dailyAmount, required this.weeklyAmount});

  factory LimitChange.fromJson(Map<String, dynamic> m) {
    int? n(Object? v) => v is num ? v.round() : null;
    return LimitChange(
      from: m['from'] is String ? DateTime.tryParse(m['from'] as String)?.toLocal() : null,
      dailyAmount: n(m['dailyAmount']),
      weeklyAmount: n(m['weeklyAmount']),
    );
  }

  /// Null when the server sent something unreadable; such entries are dropped.
  final DateTime? from;
  final int? dailyAmount;
  final int? weeklyAmount;

  DateTime? get fromDay => from == null ? null : DateTime(from!.year, from!.month, from!.day);
}

/// The daily and weekly spend limit from `GET /api/integrations/home`
/// (`spendLimit`) and `/spend-limit`. Soft limits: they warn, never block.
class SpendLimit {
  const SpendLimit({
    required this.dailyAmount,
    required this.weeklyAmount,
    required this.alertAt,
    required this.excludeCategories,
    required this.rollover,
    required this.pausedUntil,
    required this.paused,
    required this.today,
    required this.week,
    required this.safeToSpend,
    this.history = const [],
  });

  factory SpendLimit.fromJson(Map<String, dynamic> m) {
    final s = m['settings'] is Map ? Map<String, dynamic>.from(m['settings'] as Map) : const <String, dynamic>{};
    int? n(Object? v) => v is num ? v.round() : null;
    return SpendLimit(
      dailyAmount: n(s['dailyAmount']),
      weeklyAmount: n(s['weeklyAmount']),
      alertAt: n(s['alertAt']) ?? 80,
      excludeCategories: [
        for (final e in (s['excludeCategories'] as List? ?? const []))
          if (e is String) e,
      ],
      rollover: s['rollover'] == true,
      pausedUntil: s['pausedUntil'] is String ? DateTime.tryParse(s['pausedUntil'] as String) : null,
      paused: m['paused'] == true,
      today: LimitBar.fromJson(m['today']),
      week: LimitBar.fromJson(m['week']),
      safeToSpend: n(m['safeToSpend']),
      history: _history(m['history']),
    );
  }

  /// Oldest first. An older server sends none: the current amounts then
  /// count for every day, as they always did.
  static List<LimitChange> _history(Object? v) {
    if (v is! List) return const [];
    return [
      for (final e in v)
        if (e is Map) LimitChange.fromJson(Map<String, dynamic>.from(e)),
    ].where((c) => c.fromDay != null).toList()
      ..sort((a, b) => a.fromDay!.compareTo(b.fromDay!));
  }

  final int? dailyAmount;
  final int? weeklyAmount;
  final int alertAt;
  final List<String> excludeCategories;
  final bool rollover;
  final DateTime? pausedUntil;
  final bool paused;
  final LimitBar today;
  final LimitBar week;

  /// Paise safe to spend each remaining day this month, or null without a monthly budget.
  final int? safeToSpend;

  /// Every change to the limit, oldest first (empty with no history).
  final List<LimitChange> history;

  /// The limit amounts that were in force on [day] (a local day). A change
  /// applies from the day it was made, so earlier days keep what they had.
  /// [today] and later use the current amounts. Before the first recorded
  /// entry the first entry's amounts are used; with no history the current
  /// amounts count for every day.
  ({int? daily, int? weekly}) limitOn(DateTime day, {required DateTime today}) {
    final d = DateTime(day.year, day.month, day.day);
    final t = DateTime(today.year, today.month, today.day);
    if (!d.isBefore(t) || history.isEmpty) return (daily: dailyAmount, weekly: weeklyAmount);
    var found = history.first;
    for (final c in history) {
      if (c.fromDay!.isAfter(d)) break;
      found = c;
    }
    return (daily: found.dailyAmount, weekly: found.weeklyAmount);
  }

  bool get hasAnyLimit => dailyAmount != null || weeklyAmount != null;

  /// The bar the Home card leads with: today's when there is a daily limit,
  /// otherwise this week's. Null with neither (or while paused).
  ({LimitBar bar, String window})? get lead {
    if (today.hasLimit) return (bar: today, window: 'today');
    if (week.hasLimit) return (bar: week, window: 'this week');
    return null;
  }
}

/// What the server told Home about spend limits.
enum SpendLimitSupport {
  /// No `spendLimit` key at all: an older server. Hide the card.
  unsupported,

  /// The key is there but null: a newer server and nothing set yet. Offer to set one.
  notSet,

  /// A limit is set up.
  set,
}

extension HomeSpendLimit on HomeData {
  SpendLimitSupport get spendLimitSupport {
    if (!raw.containsKey('spendLimit')) return SpendLimitSupport.unsupported;
    final v = raw['spendLimit'];
    if (v is! Map) return SpendLimitSupport.notSet;
    return SpendLimitSupport.set;
  }

  SpendLimit? get spendLimit {
    final v = raw['spendLimit'];
    return v is Map ? SpendLimit.fromJson(Map<String, dynamic>.from(v)) : null;
  }
}
