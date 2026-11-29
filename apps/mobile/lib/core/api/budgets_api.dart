import 'api_error.dart';
import 'review_api.dart';

/// One monthly budget as `GET /api/integrations/budgets` returns it: the
/// stored limit plus what the server worked out for the month.
class Budget {
  const Budget({
    required this.id,
    required this.category,
    required this.month,
    required this.year,
    required this.limitAmount,
    required this.alertAt,
    required this.rollover,
    required this.isActive,
    required this.spent,
    required this.effectiveLimit,
  });

  final String id;
  final String category;
  final int month;
  final int year;

  /// What the person set, in paise.
  final int limitAmount;

  /// Percent of the limit at which the server warns (1 to 100).
  final int alertAt;
  final bool rollover;
  final bool isActive;

  /// Spent this month in this category, in paise.
  final int spent;

  /// [limitAmount] plus last month's unspent amount when [rollover] is on.
  final int effectiveLimit;

  /// The limit to measure against.
  int get limit => effectiveLimit > 0 ? effectiveLimit : limitAmount;

  int get left => limit - spent;

  /// Whole percent of the limit used; 0 when there is no limit.
  int get percent => limit <= 0 ? 0 : (spent * 100 ~/ limit);

  BudgetLevel get level {
    if (!isActive) return BudgetLevel.paused;
    if (spent > limit) return BudgetLevel.over;
    if (percent >= alertAt) return BudgetLevel.near;
    return BudgetLevel.ok;
  }

  /// Throws [ApiException] `BAD_RESPONSE` for a row that is not a budget.
  factory Budget.fromJson(Object? json) {
    if (json is! Map) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    int num_(String k, [int fallback = 0]) {
      final v = json[k];
      return v is num ? v.toInt() : fallback;
    }

    final id = json['_id'] ?? json['id'];
    final category = json['category'];
    final limit = json['limitAmount'];
    if (id is! String || category is! String || limit is! num) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final limitAmount = limit.toInt();
    return Budget(
      id: id,
      category: category,
      month: num_('month', 1),
      year: num_('year', 2020),
      limitAmount: limitAmount,
      alertAt: num_('alertAt', 80).clamp(1, 100),
      rollover: json['rollover'] == true,
      isActive: json['isActive'] != false,
      spent: num_('spent'),
      effectiveLimit: num_('effectiveLimit', limitAmount),
    );
  }
}

enum BudgetLevel { ok, near, over, paused }

/// True when the server has no such route (an older server): a plain 404
/// without the API's own `NOT_FOUND` envelope.
bool isOldServer(Object error) => error is ApiException && error.status == 404 && error.code != 'NOT_FOUND';

/// Budgets over `/api/integrations/budgets` (list and create) and
/// `/budgets/{id}` (edit, delete). Writes send an Idempotency-Key; pass the one
/// made for the user's action so a retry is applied once.
class BudgetsApi {
  const BudgetsApi(this._api);
  final ReviewApi _api;

  Future<List<Budget>> list({required int year, required int month}) async {
    final data = await _api.getJson('/api/integrations/budgets?month=$month&year=$year');
    if (data is! List) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    return [for (final row in data) Budget.fromJson(row)];
  }

  Future<Budget> create({
    required String category,
    required int year,
    required int month,
    required int limitAmount,
    int alertAt = 80,
    bool rollover = false,
    String? idempotencyKey,
  }) async {
    final data = await _api.mutateJson(
      'POST',
      '/api/integrations/budgets',
      body: {
        'category': category,
        'year': year,
        'month': month,
        'limitAmount': limitAmount,
        'alertAt': alertAt,
        'rollover': rollover,
      },
      idempotencyKey: idempotencyKey,
    );
    return Budget.fromJson(data);
  }

  Future<Budget> update(
    String id, {
    int? limitAmount,
    int? alertAt,
    bool? isActive,
    bool? rollover,
    String? idempotencyKey,
  }) async {
    final data = await _api.mutateJson(
      'PATCH',
      '/api/integrations/budgets/$id',
      body: {
        'limitAmount': ?limitAmount,
        'alertAt': ?alertAt,
        'isActive': ?isActive,
        'rollover': ?rollover,
      },
      idempotencyKey: idempotencyKey,
    );
    return Budget.fromJson(data);
  }

  Future<void> delete(String id, {String? idempotencyKey}) async {
    await _api.mutateJson('DELETE', '/api/integrations/budgets/$id', idempotencyKey: idempotencyKey);
  }
}
