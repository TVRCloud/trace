import 'api_error.dart';
import 'review_api.dart';
import 'uuid.dart';
import '../percent.dart';

/// One monthly budget as `GET /api/budgets` returns it (issue #22): a limit for one spending category in one month,
/// plus what the server worked out. Amounts are paise.
class Budget {
  const Budget({
    required this.id,
    required this.categoryId,
    required this.category,
    required this.month,
    required this.amount,
    required this.alertPercent,
    required this.rollover,
    required this.active,
    required this.carried,
    required this.limit,
    required this.spent,
    this.updatedAt = 0,
  });

  final String id;
  final String categoryId;

  /// The category's name ("Food"), looked up from the categories list; empty when it is unknown.
  final String category;

  /// YYYY-MM.
  final String month;

  /// What the person set.
  final int amount;

  /// Percent of the limit at which the budget warns (50 to 100).
  final int alertPercent;
  final bool rollover;

  /// False while the budget is paused.
  final bool active;

  /// Left over from last month when [rollover] is on.
  final int carried;

  /// [amount] plus [carried]: what the bar and "left" measure against.
  final int limit;

  /// Spent this month in this category.
  final int spent;

  /// Unix ms of the last change (0 from an older server): an edit sends it as its base (ADR 0032).
  final int updatedAt;

  int get left => limit - spent;

  /// Whole percent of the limit used; 0 when there is no limit. Rounded down under the limit and up over it
  /// (`lib/core/percent.dart`), so 100.2% reads 101%, never "100%" while over.
  int get percent => usedPercent(spent, limit);

  /// [percent] as a label: "<1%" when something is spent but under one percent.
  String get percentLabel => usedPercentLabel(spent, limit);

  BudgetLevel get level {
    if (!active) return BudgetLevel.paused;
    if (spent > limit) return BudgetLevel.over;
    if (limit > 0 && spent * 100 >= limit * alertPercent) {
      return BudgetLevel.near;
    }
    return BudgetLevel.ok;
  }

  /// Throws [ApiException] `BAD_RESPONSE` for a row that is not a budget. [names] maps category id to name.
  factory Budget.fromJson(Object? json, {Map<String, String> names = const {}}) {
    if (json is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    int n(String k, [int fallback = 0]) {
      final v = json[k];
      return v is num ? v.toInt() : fallback;
    }

    final id = json['id'];
    final categoryId = json['categoryId'];
    final amount = json['amount'];
    if (id is! String || categoryId is! String || amount is! num) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final base = amount.toInt();
    final carried = n('carried');
    return Budget(
      id: id,
      categoryId: categoryId,
      category: names[categoryId] ?? '',
      month: (json['month'] as String?) ?? '',
      amount: base,
      alertPercent: n('alertPercent', 80).clamp(1, 100),
      rollover: json['rollover'] == true,
      active: json['active'] != false,
      carried: carried,
      limit: n('limit', base + carried),
      spent: n('spent'),
      updatedAt: n('updatedAt'),
    );
  }
}

enum BudgetLevel { ok, near, over, paused }

/// "2026-11" for a month.
String budgetMonthKey(int year, int month) => '$year-${month.toString().padLeft(2, '0')}';

/// True when the server has no such route (an older server): a plain 404
/// without the API's own `NOT_FOUND` envelope.
bool isOldServer(Object error) => error is ApiException && error.status == 404 && error.code != 'NOT_FOUND';

/// Budgets over `/api/budgets` (list and create) and `/api/budgets/{id}` (edit, delete). Trace has no idempotency
/// keys: the app makes the budget's id, and creating with the id of a deleted budget restores it (Undo).
class BudgetsApi {
  const BudgetsApi(this._api);
  final ReviewApi _api;

  /// A month's budgets with what is spent, category names filled in.
  Future<List<Budget>> list({required int year, required int month}) async {
    final results = await Future.wait([
      _api.getJson('/api/budgets?month=${budgetMonthKey(year, month)}'),
      _api.getJson('/api/categories'),
    ]);
    final rows = results[0] is Map ? (results[0] as Map)['budgets'] : null;
    if (rows is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final cats = results[1] is Map ? (results[1] as Map)['categories'] : null;
    final names = {
      if (cats is List)
        for (final c in cats)
          if (c is Map && c['id'] is String && c['name'] is String) c['id'] as String: c['name'] as String,
    };
    return [for (final row in rows) Budget.fromJson(row, names: names)];
  }

  /// Adds a budget (201), or answers the one an earlier try made or [id] restored (200). [id] defaults to a new
  /// UUIDv7: pass the same one on a retry.
  Future<Budget> create({
    required String categoryId,
    required int year,
    required int month,
    required int amount,
    int alertPercent = 80,
    bool rollover = false,
    bool active = true,
    String? id,
  }) async {
    final data = await _api.request(
      'POST',
      '/api/budgets',
      body: {
        'id': id ?? newUuidV7(),
        'categoryId': categoryId,
        'month': budgetMonthKey(year, month),
        'amount': amount,
        'alertPercent': alertPercent,
        'rollover': rollover,
        'active': active,
      },
    );
    return Budget.fromJson(data);
  }

  /// [baseUpdatedAt]: the budget's `updatedAt` when the edit was opened (409 `CONFLICT` with `current` when it
  /// changed elsewhere since; ADR 0032).
  Future<Budget> update(
    String id, {
    int? amount,
    int? alertPercent,
    bool? active,
    bool? rollover,
    int? baseUpdatedAt,
  }) async {
    final data = await _api.request(
      'PATCH',
      '/api/budgets/$id',
      headers: ReviewApi.baseHeaders(baseUpdatedAt),
      body: {'amount': ?amount, 'alertPercent': ?alertPercent, 'active': ?active, 'rollover': ?rollover},
    );
    return Budget.fromJson(data);
  }

  Future<void> delete(String id) async {
    await _api.request('DELETE', '/api/budgets/$id');
  }

  /// Undo of [delete]: creates the budget again with the same id and settings.
  Future<Budget> restore(Budget b) => create(
    id: b.id,
    categoryId: b.categoryId,
    year: int.parse(b.month.split('-')[0]),
    month: int.parse(b.month.split('-')[1]),
    amount: b.amount,
    alertPercent: b.alertPercent,
    rollover: b.rollover,
    active: b.active,
  );
}
