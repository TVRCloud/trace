import 'api_error.dart';
import 'review_api.dart';

/// What the person has said about a detected subscription.
enum SubscriptionStatus {
  /// Found by the server, not yet looked at.
  detected,
  confirmed,
  dismissed;

  static SubscriptionStatus parse(Object? v) => switch (v) {
    'confirmed' => confirmed,
    'dismissed' => dismissed,
    _ => detected,
  };

  /// The word the server's PATCH expects.
  String get wire => name;
}

DateTime? _date(Object? v) =>
    v is String ? DateTime.tryParse(v)?.toLocal() : null;

int _int(Object? v, [int fallback = 0]) => v is num ? v.round() : fallback;

/// One subscription the server found in the expense history (`GET
/// /api/integrations/subscriptions`). Amounts are paise.
class Subscription {
  const Subscription({
    required this.id,
    required this.merchant,
    required this.category,
    required this.cadence,
    required this.amount,
    required this.lastAmount,
    required this.monthlyCost,
    required this.yearlyCost,
    required this.occurrences,
    required this.active,
    required this.status,
    this.accountId = '',
    this.firstDate,
    this.lastDate,
    this.nextDate,
  });

  final String id;
  final String merchant;
  final String category;
  final String accountId;

  /// `weekly`, `monthly`, `quarterly` or `yearly`.
  final String cadence;

  /// The usual charge, and the latest one (they differ when the price moved).
  final int amount;
  final int lastAmount;
  final int monthlyCost;
  final int yearlyCost;
  final int occurrences;

  /// False once the next charge is long overdue: it probably stopped.
  final bool active;
  final SubscriptionStatus status;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final DateTime? nextDate;

  /// The latest charge cost more or less than the usual one.
  bool get priceMoved => lastAmount != amount && lastAmount > 0;

  Subscription copyWith({SubscriptionStatus? status}) => Subscription(
    id: id,
    merchant: merchant,
    category: category,
    accountId: accountId,
    cadence: cadence,
    amount: amount,
    lastAmount: lastAmount,
    monthlyCost: monthlyCost,
    yearlyCost: yearlyCost,
    occurrences: occurrences,
    active: active,
    status: status ?? this.status,
    firstDate: firstDate,
    lastDate: lastDate,
    nextDate: nextDate,
  );

  /// Throws [ApiException] `BAD_RESPONSE` for a row that is not a subscription.
  factory Subscription.fromJson(Object? json) {
    if (json is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final id = json['id'];
    final merchant = json['merchant'];
    final amount = json['amount'];
    if (id is! String || merchant is! String || amount is! num) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final cadence = json['cadence'];
    return Subscription(
      id: id,
      merchant: merchant,
      category: json['category'] is String ? json['category'] as String : '',
      accountId: json['accountId'] is String ? json['accountId'] as String : '',
      cadence: cadence is String && cadence.isNotEmpty ? cadence : 'monthly',
      amount: amount.round(),
      lastAmount: _int(json['lastAmount'], amount.round()),
      monthlyCost: _int(json['monthlyCost']),
      yearlyCost: _int(json['yearlyCost']),
      occurrences: _int(json['occurrences']),
      active: json['active'] != false,
      status: SubscriptionStatus.parse(json['status']),
      firstDate: _date(json['firstDate']),
      lastDate: _date(json['lastDate']),
      nextDate: _date(json['nextDate']),
    );
  }
}

/// Subscriptions over `/api/integrations/subscriptions` (web:
/// `src/app/api/integrations/subscriptions/**`, `src/lib/subscription-service.ts`).
/// The server finds them again on every read from 24 months of expenses, so an
/// id lasts only while the merchant and the cadence stay the same. Writes send
/// an Idempotency-Key; pass the one made for the user's action so a retry is
/// applied once.
class SubscriptionsApi {
  const SubscriptionsApi(this._api);
  final ReviewApi _api;

  static const _base = '/api/integrations/subscriptions';

  /// Everything, including dismissed and stopped ones; the screen sorts them
  /// into groups.
  Future<List<Subscription>> list() async {
    final data = await _api.getJson('$_base?status=all&includeLapsed=true');
    final rows = data is Map ? data['subscriptions'] : null;
    if (rows is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return [for (final row in rows) Subscription.fromJson(row)];
  }

  /// Confirms, dismisses, or puts a subscription back to "detected".
  Future<Subscription> setStatus(
    String id,
    SubscriptionStatus status, {
    String? idempotencyKey,
  }) async {
    final data = await _api.mutateJson(
      'PATCH',
      '$_base/${Uri.encodeComponent(id)}',
      body: {'status': status.wire},
      idempotencyKey: idempotencyKey,
    );
    return Subscription.fromJson(data);
  }
}
