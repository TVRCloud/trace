import 'api_error.dart';
import 'goals_api.dart' show ApiCall;

/// What rule raised the alert. A kind a newer server adds lands on [other] and still shows.
enum AnomalyKind { largeSpend, duplicateCharge, categoryJump, other }

AnomalyKind anomalyKindOf(String raw) => switch (raw) {
  'large_spend' => AnomalyKind.largeSpend,
  'duplicate_charge' => AnomalyKind.duplicateCharge,
  'category_jump' => AnomalyKind.categoryJump,
  _ => AnomalyKind.other,
};

enum AnomalyStatus { open, dismissed, confirmedMine, reported }

AnomalyStatus anomalyStatusOf(String raw) => switch (raw) {
  'dismissed' => AnomalyStatus.dismissed,
  'confirmed_mine' => AnomalyStatus.confirmedMine,
  'reported' => AnomalyStatus.reported,
  _ => AnomalyStatus.open,
};

/// The three answers; the server stores them as dismissed, confirmed_mine and reported.
enum AnomalyAnswer {
  thisWasMe('this_was_me', AnomalyStatus.confirmedMine),
  report('report', AnomalyStatus.reported),
  dismiss('dismiss', AnomalyStatus.dismissed);

  const AnomalyAnswer(this.wire, this.status);
  final String wire;
  final AnomalyStatus status;
}

int? _int(Object? v) => v is num ? v.toInt() : null;

/// One row of `GET /api/integrations/anomalies`. Amounts are minor units of the base currency.
class Anomaly {
  const Anomaly({
    required this.id,
    required this.kind,
    required this.status,
    required this.category,
    required this.amount,
    required this.currency,
    required this.createdAt,
    this.transactionId,
    this.data = const {},
    this.resolvedAt,
  });

  final String id;
  final AnomalyKind kind;
  final AnomalyStatus status;
  final String category;

  /// The expense, or the month to date for a category jump.
  final int amount;
  final String currency;

  /// The expense the alert is about; null for a category jump.
  final String? transactionId;
  final Map<String, Object?> data;
  final DateTime createdAt;
  final DateTime? resolvedAt;

  bool get isOpen => status == AnomalyStatus.open;

  /// large_spend: what a usual spend in the category is.
  int? get typical => _int(data['typical']);

  /// category_jump: what the category usually reaches by this day of the month.
  int? get baseline => _int(data['baseline']);
  num? get factor => data['factor'] is num ? data['factor'] as num : null;
  int? get windowMinutes => _int(data['windowMinutes']);

  /// How many times the usual the spend is, for the headline ("5x"). Null when there is nothing to compare.
  double? get ratio {
    final base = kind == AnomalyKind.categoryJump ? baseline : typical;
    if (base == null || base <= 0) return null;
    return amount / base;
  }

  Anomaly withStatus(AnomalyStatus s, {DateTime? resolvedAt}) => Anomaly(
    id: id,
    kind: kind,
    status: s,
    category: category,
    amount: amount,
    currency: currency,
    createdAt: createdAt,
    transactionId: transactionId,
    data: data,
    resolvedAt: s == AnomalyStatus.open
        ? null
        : (resolvedAt ?? this.resolvedAt),
  );

  /// Throws [ApiException] `BAD_RESPONSE` for a row that is not an alert.
  factory Anomaly.fromJson(Object? json) {
    if (json is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final id = json['id'] ?? json['_id'];
    final amount = json['amount'];
    if (id is! String || amount is! num) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    DateTime? when(Object? v) =>
        (v is String ? DateTime.tryParse(v) : null)?.toLocal();
    final tx = json['transactionId'];
    final data = json['data'];
    return Anomaly(
      id: id,
      kind: anomalyKindOf('${json['kind']}'),
      status: anomalyStatusOf('${json['status']}'),
      category: json['category'] is String
          ? json['category'] as String
          : 'other',
      amount: amount.toInt(),
      currency: json['currency'] is String ? json['currency'] as String : 'INR',
      transactionId: tx is String && tx.isNotEmpty ? tx : null,
      data: data is Map ? data.cast<String, Object?>() : const {},
      createdAt: when(json['createdAt']) ?? DateTime.now(),
      resolvedAt: when(json['resolvedAt']),
    );
  }
}

/// A page of alerts plus the counts the server sends with it.
class AnomalyPage {
  const AnomalyPage({
    required this.items,
    required this.total,
    required this.openCount,
  });
  final List<Anomaly> items;
  final int total;

  /// Alerts still waiting for an answer, across all pages.
  final int openCount;

  bool get hasMore => items.length < total;

  /// Whether the server holds more than [loaded] rows.
  bool hasMoreAfter(int loaded) => loaded < total;

  AnomalyPage copyWith({List<Anomaly>? items, int? total, int? openCount}) =>
      AnomalyPage(
        items: items ?? this.items,
        total: total ?? this.total,
        openCount: openCount ?? this.openCount,
      );

  factory AnomalyPage.fromJson(Object? json) {
    final rows = json is Map ? json['data'] : json;
    if (rows is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final items = [for (final e in rows) Anomaly.fromJson(e)];
    final m = json is Map ? json : const {};
    return AnomalyPage(
      items: items,
      total: _int(m['total']) ?? items.length,
      openCount: _int(m['openCount']) ?? items.where((a) => a.isOpen).length,
    );
  }
}

/// What the server says about one answer: the alert, and whether the report tagged the expense.
class AnomalyReply {
  const AnomalyReply({required this.anomaly, this.tagged});
  final Anomaly anomaly;

  /// Whether `anomaly-reported` was put on the expense. Null from a server that does not say.
  final bool? tagged;

  factory AnomalyReply.fromJson(Object? json) {
    if (json is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    // The alert may be the answer itself or sit under `anomaly`.
    final inner = json['anomaly'] is Map ? json['anomaly'] : json;
    return AnomalyReply(
      anomaly: Anomaly.fromJson(inner),
      tagged: json['tagged'] is bool ? json['tagged'] as bool : null,
    );
  }
}

/// `{enabled, mutedCategories}`; alerts are on until the person turns them off.
class AnomalySettings {
  const AnomalySettings({this.enabled = true, this.mutedCategories = const []});
  final bool enabled;
  final List<String> mutedCategories;

  static const maxMuted = 50;
  static const maxName = 40;

  factory AnomalySettings.fromJson(Object? json) {
    if (json is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final muted = json['mutedCategories'];
    return AnomalySettings(
      enabled: json['enabled'] != false,
      mutedCategories: muted is List
          ? [
              for (final m in muted)
                if (m is String) m,
            ]
          : const [],
    );
  }
}

/// The name the server stores: trimmed and lower case (it does no other change); null when empty or over 40 characters.
String? muteName(String raw) {
  final n = raw.trim().toLowerCase();
  return n.isEmpty || n.length > AnomalySettings.maxName ? null : n;
}

/// Unusual-spending alerts. Server routes: GET `/api/integrations/anomalies`, PATCH `.../{id}`, GET and PATCH
/// `.../settings`. An older server answers 404 (not `NOT_FOUND`), which the caller shows as "update the server".
class AnomaliesApi {
  AnomaliesApi(this._call);
  final ApiCall _call;

  static const _base = '/api/integrations/anomalies';

  /// [status] is open, dismissed, confirmed_mine, reported or all (open ones first).
  Future<AnomalyPage> list({
    String status = 'all',
    int skip = 0,
    int limit = 30,
  }) async => AnomalyPage.fromJson(
    await _call(
      'GET',
      '$_base?status=$status&limit=${limit.clamp(1, 50)}&skip=$skip',
    ),
  );

  Future<AnomalyReply> answer(
    String id,
    AnomalyAnswer answer, {
    String? idempotencyKey,
  }) async => AnomalyReply.fromJson(
    await _call(
      'PATCH',
      '$_base/$id',
      body: {'status': answer.wire},
      idempotencyKey: idempotencyKey,
    ),
  );

  Future<AnomalySettings> settings() async =>
      AnomalySettings.fromJson(await _call('GET', '$_base/settings'));

  /// Saves only what moved, atomically (`PATCH`), so two quick changes never overwrite each other.
  Future<AnomalySettings> changeSettings({
    bool? enabled,
    List<String> add = const [],
    List<String> remove = const [],
    String? idempotencyKey,
  }) async => AnomalySettings.fromJson(
    await _call(
      'PATCH',
      '$_base/settings',
      body: {
        'enabled': ?enabled,
        if (add.isNotEmpty) 'add': add,
        if (remove.isNotEmpty) 'remove': remove,
      },
      idempotencyKey: idempotencyKey,
    ),
  );
}
