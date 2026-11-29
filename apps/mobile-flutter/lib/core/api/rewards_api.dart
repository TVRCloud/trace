import 'api_error.dart';
import 'review_api.dart';

enum RewardKind { cashback, points }

/// Percent of spend a card earns for one category (cashback), or points per
/// 100 rupees (points).
class CategoryRate {
  const CategoryRate({required this.category, required this.rate});
  final String category;
  final double rate;

  Map<String, Object> toJson() => {'category': category, 'rate': rate};
}

/// What a card earns. Cashback rates are a percent of spend (0 to 100),
/// points rates are points per 100 rupees (0 to 1000), both with up to two
/// decimals. [cap] is per billing cycle: paise for cashback, points for
/// points. [pointValue] is paise per point (the server uses 25 when null).
class RewardRule {
  const RewardRule({
    required this.kind,
    required this.baseRate,
    this.categoryRates = const [],
    this.cap,
    this.pointValue,
  });

  final RewardKind kind;
  final double baseRate;
  final List<CategoryRate> categoryRates;
  final int? cap;
  final int? pointValue;

  bool get isPoints => kind == RewardKind.points;

  /// Throws [ApiException] `BAD_RESPONSE` when [json] is not a rule.
  factory RewardRule.fromJson(Object? json) {
    if (json is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final kind = switch (json['kind']) {
      'cashback' => RewardKind.cashback,
      'points' => RewardKind.points,
      _ => throw const ApiException(code: 'BAD_RESPONSE', message: ''),
    };
    final base = json['baseRate'];
    final rates = json['categoryRates'];
    final cap = json['cap'];
    final pv = json['pointValue'];
    return RewardRule(
      kind: kind,
      baseRate: base is num ? base.toDouble() : 0,
      categoryRates: [
        if (rates is List)
          for (final r in rates)
            if (r is Map && r['category'] is String && r['rate'] is num)
              CategoryRate(
                category: r['category'] as String,
                rate: (r['rate'] as num).toDouble(),
              ),
      ],
      cap: cap is num ? cap.toInt() : null,
      pointValue: pv is num ? pv.toInt() : null,
    );
  }

  /// The body of `PUT .../rewards`.
  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'baseRate': baseRate,
    'categoryRates': [for (final r in categoryRates) r.toJson()],
    'cap': cap,
    if (isPoints) 'pointValue': pointValue,
  };

  @override
  bool operator ==(Object other) =>
      other is RewardRule &&
      other.kind == kind &&
      other.baseRate == baseRate &&
      other.cap == cap &&
      other.pointValue == pointValue &&
      _sameRates(other.categoryRates, categoryRates);

  @override
  int get hashCode => Object.hash(kind, baseRate, cap, pointValue);

  static bool _sameRates(List<CategoryRate> a, List<CategoryRate> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].category != b[i].category || a[i].rate != b[i].rate) {
        return false;
      }
    }
    return true;
  }
}

/// What one category of a cycle earned.
class CategoryEarning {
  const CategoryEarning({
    required this.category,
    required this.rate,
    required this.spend,
    required this.earned,
  });
  final String category;
  final double rate;

  /// Paise.
  final int spend;

  /// Paise for cashback, points for points.
  final num earned;

  factory CategoryEarning.fromJson(Object? json) {
    if (json is! Map || json['category'] is! String) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return CategoryEarning(
      category: json['category'] as String,
      rate: json['rate'] is num ? (json['rate'] as num).toDouble() : 0,
      spend: json['spend'] is num ? (json['spend'] as num).toInt() : 0,
      earned: json['earned'] is num ? json['earned'] as num : 0,
    );
  }
}

/// One billing cycle's estimate.
class RewardCycle {
  const RewardCycle({
    required this.label,
    required this.periodStart,
    required this.periodEnd,
    required this.isCurrent,
    required this.isPoints,
    required this.spend,
    required this.refunded,
    required this.earned,
    required this.capReached,
    required this.value,
    required this.byCategory,
    this.dueDate,
    this.uncapped,
  });

  final String label;
  final DateTime periodStart;
  final DateTime periodEnd;
  final DateTime? dueDate;
  final bool isCurrent;

  /// True when [earned] and [uncapped] are points; false when they are paise.
  final bool isPoints;

  /// Paise.
  final int spend;
  final int refunded;

  /// What was earned after the cap.
  final num earned;

  /// What would have been earned without the cap.
  final num? uncapped;
  final bool capReached;

  /// Worth in paise, whatever the unit.
  final int value;
  final List<CategoryEarning> byCategory;

  /// Share of the cap used, 0 to 1, or null when there is no cap.
  double? capUsed(int? cap) {
    if (cap == null || cap <= 0) return null;
    final raw = uncapped ?? earned;
    return (raw / cap).clamp(0.0, 1.0).toDouble();
  }

  factory RewardCycle.fromJson(Object? json) {
    if (json is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    DateTime? date(Object? v) =>
        v is String ? DateTime.tryParse(v)?.toLocal() : null;
    final start = date(json['periodStart']);
    final end = date(json['periodEnd']);
    if (start == null || end == null) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    int int_(String k) => json[k] is num ? (json[k] as num).toInt() : 0;
    return RewardCycle(
      label: json['label'] is String ? json['label'] as String : '',
      periodStart: start,
      periodEnd: end,
      dueDate: date(json['dueDate']),
      isCurrent: json['isCurrent'] == true,
      isPoints: json['unit'] == 'points',
      spend: int_('spend'),
      refunded: int_('refunded'),
      earned: json['earned'] is num ? json['earned'] as num : 0,
      uncapped: json['uncapped'] is num ? json['uncapped'] as num : null,
      capReached: json['capReached'] == true,
      value: int_('value'),
      byCategory: [
        if (json['byCategory'] is List)
          for (final c in json['byCategory'] as List)
            CategoryEarning.fromJson(c),
      ],
    );
  }
}

/// Why the server has no estimate for a card.
enum RewardReason { noRule, billingCycleNotSet }

/// One card's rewards: its rule and the estimate per cycle, current cycle
/// first. [reason] is set when there is no estimate.
class CardRewards {
  const CardRewards({
    required this.accountId,
    required this.name,
    required this.rule,
    required this.reason,
    required this.cycles,
    required this.totalValue,
    this.lastFourDigits,
    this.totalEarned,
  });

  final String accountId;
  final String name;
  final String? lastFourDigits;
  final RewardRule? rule;
  final RewardReason? reason;
  final List<RewardCycle> cycles;

  /// Paise, over the returned cycles.
  final int? totalValue;
  final num? totalEarned;

  RewardCycle? get current =>
      cycles.where((c) => c.isCurrent).firstOrNull ??
      (cycles.isEmpty ? null : cycles.first);

  bool get hasEstimate => rule != null && reason == null && cycles.isNotEmpty;

  factory CardRewards.fromJson(Object? json) {
    if (json is! Map || json['accountId'] is! String) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final rule = json['rule'];
    final total = json['total'];
    return CardRewards(
      accountId: json['accountId'] as String,
      name: json['name'] is String ? json['name'] as String : '',
      lastFourDigits: json['lastFourDigits'] is String
          ? json['lastFourDigits'] as String
          : null,
      rule: rule is Map ? RewardRule.fromJson(rule) : null,
      reason: switch (json['reason']) {
        'no_rule' => RewardReason.noRule,
        'billing_cycle_not_set' => RewardReason.billingCycleNotSet,
        _ => null,
      },
      cycles: [
        if (json['cycles'] is List)
          for (final c in json['cycles'] as List) RewardCycle.fromJson(c),
      ],
      totalValue: total is Map && total['value'] is num
          ? (total['value'] as num).toInt()
          : null,
      totalEarned: total is Map && total['earned'] is num
          ? total['earned'] as num
          : null,
    );
  }
}

/// `GET /rewards`: every card with its view, and what the current cycles of
/// all cards with a rule are worth (paise).
class RewardsOverview {
  const RewardsOverview({required this.cards, required this.currentValue});
  final List<CardRewards> cards;
  final int currentValue;

  int get withRules => cards.where((c) => c.rule != null).length;

  factory RewardsOverview.fromJson(Object? json) {
    if (json is! Map || json['cards'] is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final v = json['currentValue'];
    return RewardsOverview(
      cards: [for (final c in json['cards'] as List) CardRewards.fromJson(c)],
      currentValue: v is num ? v.toInt() : 0,
    );
  }
}

/// Card rewards over `/api/integrations/credit-cards/.../rewards`.
class RewardsApi {
  const RewardsApi(this._api);
  final ReviewApi _api;

  static const _base = '/api/integrations/credit-cards';

  Future<RewardsOverview> overview() async =>
      RewardsOverview.fromJson(await _api.getJson('$_base/rewards'));

  Future<CardRewards> forCard(String accountId, {int cycles = 3}) async =>
      CardRewards.fromJson(
        await _api.getJson('$_base/$accountId/rewards?cycles=$cycles'),
      );

  /// Replaces the card's rule. Send the same [idempotencyKey] when retrying
  /// the same save.
  Future<RewardRule> saveRule(
    String accountId,
    RewardRule rule, {
    String? idempotencyKey,
  }) async {
    final data = await _api.mutateJson(
      'PUT',
      '$_base/$accountId/rewards',
      body: rule.toJson(),
      idempotencyKey: idempotencyKey,
    );
    return RewardRule.fromJson(_api.asMap(data)['rule']);
  }

  Future<void> removeRule(String accountId, {String? idempotencyKey}) async {
    await _api.mutateJson(
      'DELETE',
      '$_base/$accountId/rewards',
      idempotencyKey: idempotencyKey,
    );
  }
}
