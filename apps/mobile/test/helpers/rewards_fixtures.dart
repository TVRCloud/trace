import 'package:trace_money/core/api/review_api.dart';
import 'package:trace_money/core/api/rewards_api.dart';

class _NoAuth implements AuthSource {
  @override
  Future<({String baseUrl, String authorization})?> header() async => null;
}

String iso(int days) =>
    DateTime.now().add(Duration(days: days)).toUtc().toIso8601String();

Map<String, Object?> ruleJson({
  String kind = 'cashback',
  num base = 1,
  List<(String, num)> cats = const [],
  int? cap,
  int? pointValue,
}) => {
  'kind': kind,
  'baseRate': base,
  'categoryRates': [
    for (final (c, r) in cats) {'category': c, 'rate': r},
  ],
  'cap': cap,
  'pointValue': pointValue,
};

Map<String, Object?> cycleJson({
  String label = 'Oct',
  bool current = true,
  bool points = false,
  int spend = 4200000,
  int refunded = 0,
  num earned = 84000,
  num? uncapped,
  bool capReached = false,
  int? value,
  List<Map<String, Object?>>? byCategory,
  int endsIn = 12,
}) => {
  'label': label,
  'periodStart': iso(endsIn - 30),
  'periodEnd': iso(endsIn),
  'dueDate': iso(endsIn + 18),
  'isCurrent': current,
  'unit': points ? 'points' : 'paise',
  'spend': spend,
  'refunded': refunded,
  'uncapped': uncapped ?? earned,
  'earned': earned,
  'capReached': capReached,
  'value': value ?? (points ? (earned * 25).round() : earned),
  'byCategory':
      byCategory ??
      [
        {'category': 'dining', 'rate': 2, 'spend': 1500000, 'earned': 30000},
        {'category': 'fuel', 'rate': 1, 'spend': 2700000, 'earned': 27000},
      ],
};

/// A `GET .../rewards` body. With [rule] null and no [reason] the server
/// says `no_rule`.
Map<String, Object?> cardRewardsJson(
  String id,
  String name, {
  Map<String, Object?>? rule,
  String? reason,
  List<Map<String, Object?>> cycles = const [],
  String? last = '4242',
}) {
  final why = reason ?? (rule == null ? 'no_rule' : null);
  final value = cycles.fold<int>(0, (s, c) => s + (c['value']! as int));
  return {
    'accountId': id,
    'name': name,
    'lastFourDigits': last,
    'rule': rule,
    'reason': why,
    'cycles': why == null ? cycles : const <Object?>[],
    'total': why == null
        ? {
            'earned': cycles.fold<num>(0, (s, c) => s + (c['earned']! as num)),
            'value': value,
          }
        : null,
  };
}

/// An API double that answers from memory and records what it was asked.
class FakeRewards extends RewardsApi {
  FakeRewards({
    Map<String, Map<String, Object?>>? cards,
    this.fail,
    this.overviewFail,
    this.saveFail,
  }) : cards = cards ?? {},
       super(ReviewApi(auth: _NoAuth()));

  final Map<String, Map<String, Object?>> cards;
  final Object? fail;
  final Object? overviewFail;
  Object? saveFail;
  Object? removeFail;
  final saved = <(String, RewardRule, String?)>[];
  final removed = <(String, String?)>[];
  int forCardCalls = 0;
  int overviewCalls = 0;

  @override
  Future<RewardsOverview> overview() async {
    overviewCalls++;
    if (overviewFail != null) throw overviewFail!;
    final views = cards.values.toList();
    final value = views.fold<int>(0, (s, v) {
      final cycles = (v['cycles'] as List?) ?? const [];
      final cur = cycles
          .cast<Map<String, Object?>>()
          .where((c) => c['isCurrent'] == true)
          .firstOrNull;
      return s + ((cur?['value'] as int?) ?? 0);
    });
    return RewardsOverview.fromJson({'cards': views, 'currentValue': value});
  }

  @override
  Future<CardRewards> forCard(String accountId, {int cycles = 3}) async {
    forCardCalls++;
    if (fail != null) throw fail!;
    final v = cards[accountId];
    if (v == null) {
      return CardRewards.fromJson(
        cardRewardsJson(accountId, 'Card', rule: null),
      );
    }
    return CardRewards.fromJson(v);
  }

  @override
  Future<RewardRule> saveRule(
    String accountId,
    RewardRule rule, {
    String? idempotencyKey,
  }) async {
    saved.add((accountId, rule, idempotencyKey));
    if (saveFail != null) throw saveFail!;
    return rule;
  }

  @override
  Future<void> removeRule(String accountId, {String? idempotencyKey}) async {
    removed.add((accountId, idempotencyKey));
    if (removeFail != null) throw removeFail!;
  }
}
