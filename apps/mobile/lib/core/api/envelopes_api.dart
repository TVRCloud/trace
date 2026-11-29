import 'api_error.dart';
import 'budgets_api.dart' show isOldServer;
import 'review_api.dart';

/// One envelope in a month's plan: money set aside for a category, what was spent from it and what is left.
class Envelope {
  const Envelope({
    required this.category,
    required this.assigned,
    required this.spent,
    required this.left,
    required this.overspent,
  });

  /// The category string, which is also the envelope's id.
  final String category;
  final int assigned;
  final int spent;

  /// [assigned] minus [spent]; negative when overspent.
  final int left;
  final bool overspent;

  /// Whole fraction of the envelope used, 0 when nothing is assigned (bar value, may pass 1).
  double get used => assigned <= 0 ? (spent > 0 ? 1 : 0) : spent / assigned;

  factory Envelope.fromJson(Object? json) {
    if (json is! Map || json['category'] is! String) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final assigned = _int(json['assigned']);
    final spent = _int(json['spent']);
    final left = json.containsKey('left')
        ? _int(json['left'])
        : assigned - spent;
    return Envelope(
      category: json['category'] as String,
      assigned: assigned,
      spent: spent,
      left: left,
      overspent: json['overspent'] is bool
          ? json['overspent'] as bool
          : left < 0,
    );
  }
}

/// A budget category that is not an envelope yet, with the limit its budget has.
class SuggestedEnvelope {
  const SuggestedEnvelope({required this.category, required this.limitAmount});
  final String category;
  final int limitAmount;

  factory SuggestedEnvelope.fromJson(Object? json) {
    if (json is! Map || json['category'] is! String) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return SuggestedEnvelope(
      category: json['category'] as String,
      limitAmount: _int(json['limitAmount']),
    );
  }
}

/// One entry of the move history.
class EnvelopeMove {
  const EnvelopeMove({
    required this.from,
    required this.to,
    required this.amount,
    this.at,
  });
  final String from;
  final String to;
  final int amount;
  final DateTime? at;

  factory EnvelopeMove.fromJson(Object? json) {
    if (json is! Map || json['from'] is! String || json['to'] is! String) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final at = json['at'];
    return EnvelopeMove(
      from: json['from'] as String,
      to: json['to'] as String,
      amount: _int(json['amount']),
      at: at is String ? DateTime.tryParse(at)?.toLocal() : null,
    );
  }
}

/// A month's envelope plan as `GET /api/integrations/envelopes` and every write return it. All amounts are base
/// currency minor units. With the mode off the server answers [enabled] false and an empty plan.
class EnvelopePlan {
  const EnvelopePlan({
    required this.enabled,
    required this.month,
    this.currency = '',
    this.exponent = 2,
    this.income = 0,
    this.assigned = 0,
    this.unassigned = 0,
    this.overAssigned = false,
    this.envelopes = const [],
    this.suggested = const [],
    this.moves = const [],
    this.previousMonth,
    this.hasPrevious = false,
    this.partial = false,
  });

  final bool enabled;

  /// `YYYY-MM`.
  final String month;
  final String currency;
  final int exponent;
  final int income;
  final int assigned;

  /// [income] minus [assigned]; negative when over-assigned.
  final int unassigned;
  final bool overAssigned;
  final List<Envelope> envelopes;
  final List<SuggestedEnvelope> suggested;
  final List<EnvelopeMove> moves;
  final String? previousMonth;
  final bool hasPrevious;

  /// A write that committed but whose read-back failed answers 200 with `partial: true` and a stripped plan
  /// (nothing in it can be shown). Treat the write as done and fetch the plan again.
  final bool partial;

  /// True when the month has nothing in it at all.
  bool get isEmpty => envelopes.isEmpty && income == 0;

  /// Every unit of income has a job (and there is some income).
  bool get settled => income > 0 && unassigned == 0;

  /// Categories that already have an envelope. Exact strings: the envelope id is the category as typed.
  Set<String> get taken => {for (final e in envelopes) e.category};

  /// A month holds 60 envelopes at most.
  static const maxEnvelopes = 60;
  bool get full => envelopes.length >= maxEnvelopes;

  Envelope? envelope(String category) {
    for (final e in envelopes) {
      if (e.category == category) return e;
    }
    return null;
  }

  /// Throws [ApiException] `BAD_RESPONSE` for an answer that is not a plan.
  factory EnvelopePlan.fromJson(Object? json) {
    if (json is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    List<T> list<T>(String key, T Function(Object?) read) {
      final v = json[key];
      return v is List ? [for (final r in v) read(r)] : <T>[];
    }

    final income = _int(json['income']);
    final assigned = _int(json['assigned']);
    final unassigned = json.containsKey('unassigned')
        ? _int(json['unassigned'])
        : income - assigned;
    final previous = json['previousMonth'];
    return EnvelopePlan(
      enabled: json['enabled'] == true,
      month: json['month'] is String ? json['month'] as String : '',
      currency: json['currency'] is String ? json['currency'] as String : '',
      exponent: json['exponent'] is num ? (json['exponent'] as num).toInt() : 2,
      income: income,
      assigned: assigned,
      unassigned: unassigned,
      overAssigned: json['overAssigned'] is bool
          ? json['overAssigned'] as bool
          : unassigned < 0,
      envelopes: list('envelopes', Envelope.fromJson),
      suggested: list('suggested', SuggestedEnvelope.fromJson),
      moves: list('moves', EnvelopeMove.fromJson),
      previousMonth: previous is String ? previous : null,
      hasPrevious: json['hasPrevious'] == true,
      partial: json['partial'] == true,
    );
  }
}

int _int(Object? v) => v is num ? v.toInt() : 0;

/// `YYYY-MM` for [m], the key the server uses.
String monthKey(DateTime m) =>
    '${m.year.toString().padLeft(4, '0')}-${m.month.toString().padLeft(2, '0')}';

/// Said when the plan is in a currency the app cannot show in two decimals.
const baseCurrencyMessage =
    'Envelopes work only when your main currency has two decimals. Pick another main currency on the web.';

/// A write whose answer was lost may still have gone through, and the server keeps its key busy for a day.
/// Said after a move whose outcome is not known.
const uncertainMoveMessage =
    'This move may already have gone through. Check Recent moves on the Envelopes screen. If it is listed, you are done.';

const idempotencyConflictMessage =
    'This change may already have gone through. Check the plan, then try again.';

/// What to tell the person for an error from the envelope routes, or null for one that is not special.
String? envelopeErrorMessage(Object e) {
  if (e is! ApiException) return null;
  if (e.code == 'IDEMPOTENCY_CONFLICT') return idempotencyConflictMessage;
  if (e.errorCode == null && isOldServer(e)) {
    return 'This server is too old for envelopes. Update the server first.';
  }
  return switch (e.errorCode) {
    'ENVELOPES_DISABLED' => 'Envelopes are switched off. Turn them on first.',
    'PLAN_NOT_EMPTY' =>
      'This month already has envelopes, so nothing was copied.',
    'ENVELOPE_NOT_FOUND' => 'That envelope is gone. Refreshing.',
    'NOTHING_TO_COPY' => 'The month before has no envelopes to copy.',
    'INSUFFICIENT' => "That envelope doesn't have that much left to move.",
    'TOO_MANY' => 'A month can have 60 envelopes at most.',
    'BASE_CURRENCY_ONLY_TWO_DECIMALS' => baseCurrencyMessage,
    _ => null,
  };
}

/// Envelope plans over `/api/integrations/envelopes`. Writes send an Idempotency-Key; pass the one made for the
/// person's action so a retry is applied once.
class EnvelopesApi {
  const EnvelopesApi(this._api);
  final ReviewApi _api;

  static const _base = '/api/integrations/envelopes';

  /// Sends a write. Any 2xx answer means it committed, whatever its body looks like: a body that is not a plan
  /// (or not even the API's envelope) gives a [EnvelopePlan.partial] plan, never an error, so the caller settles
  /// the Idempotency-Key and loads the plan again.
  Future<EnvelopePlan> _write(
    String month,
    Future<Object?> Function() send,
  ) async {
    try {
      return _written(await send(), month);
    } on ApiException catch (e) {
      final status = e.status ?? 0;
      if (status >= 200 && status < 300) {
        return EnvelopePlan(enabled: true, month: month, partial: true);
      }
      rethrow;
    }
  }

  /// A write that answered 2xx has committed. If its body cannot be read as a plan that is not a failed write:
  /// answer a [EnvelopePlan.partial] one, which the callers never show (they load the plan again).
  EnvelopePlan _written(Object? data, String month) {
    try {
      return EnvelopePlan.fromJson(data);
    } on ApiException {
      return EnvelopePlan(enabled: true, month: month, partial: true);
    }
  }

  Future<EnvelopePlan> plan(String month) async =>
      EnvelopePlan.fromJson(await _api.getJson('$_base?month=$month'));

  /// Sets the month's income and/or the amount of some envelopes and/or removes envelopes.
  Future<EnvelopePlan> assign({
    required String month,
    int? income,
    Map<String, int> assign = const {},
    List<String> remove = const [],
    String? idempotencyKey,
  }) async {
    return _write(
      month,
      () => _api.mutateJson(
        'PUT',
        _base,
        body: {
          'month': month,
          'income': ?income,
          if (assign.isNotEmpty)
            'assign': [
              for (final e in assign.entries)
                {'category': e.key, 'assigned': e.value},
            ],
          if (remove.isNotEmpty) 'remove': remove,
        },
        idempotencyKey: idempotencyKey,
      ),
    );
  }

  Future<EnvelopePlan> move({
    required String month,
    required String from,
    required String to,
    required int amount,
    bool allowOverdraw = false,
    String? idempotencyKey,
  }) async {
    return _write(
      month,
      () => _api.mutateJson(
        'POST',
        '$_base/move',
        body: {
          'month': month,
          'from': from,
          'to': to,
          'amount': amount,
          if (allowOverdraw) 'allowOverdraw': true,
        },
        idempotencyKey: idempotencyKey,
      ),
    );
  }

  /// Copies the previous month's envelopes (or [from]) into [month], which must have none.
  Future<EnvelopePlan> copy({
    required String month,
    String? from,
    String? idempotencyKey,
  }) async {
    return _write(
      month,
      () => _api.mutateJson(
        'POST',
        '$_base/copy',
        body: {'month': month, 'from': ?from},
        idempotencyKey: idempotencyKey,
      ),
    );
  }

  Future<bool> setEnabled(bool enabled, {String? idempotencyKey}) async {
    try {
      final data = await _api.mutateJson(
        'PUT',
        '$_base/settings',
        body: {'enabled': enabled},
        idempotencyKey: idempotencyKey,
      );
      return data is Map ? data['enabled'] == enabled : enabled;
    } on ApiException catch (e) {
      // Any 2xx means it was applied, whatever the body looks like.
      final status = e.status ?? 0;
      if (status >= 200 && status < 300) return enabled;
      rethrow;
    }
  }
}
