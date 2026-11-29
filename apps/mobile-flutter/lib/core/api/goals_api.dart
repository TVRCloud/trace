import 'api_error.dart';

/// One savings goal from `/api/integrations/goals`. Amounts are paise.
class SavingsGoal {
  const SavingsGoal({
    required this.id,
    required this.name,
    required this.targetAmount,
    required this.savedAmount,
    required this.isCompleted,
    this.targetDate,
    this.icon,
  });

  final String id;
  final String name;
  final int targetAmount;
  final int savedAmount;
  final bool isCompleted;
  final DateTime? targetDate;
  final String? icon;

  /// The server flags a goal complete in a second write after the one that
  /// raised the saved amount, so the answer to that write can still say
  /// `isCompleted: false`. Saved >= target is the truth.
  bool get reached => isCompleted || (targetAmount > 0 && savedAmount >= targetAmount);

  int get left => (targetAmount - savedAmount).clamp(0, targetAmount);

  /// 0.0 to 1.0.
  double get progress => targetAmount <= 0 ? 0 : (savedAmount / targetAmount).clamp(0.0, 1.0);

  factory SavingsGoal.fromJson(Map<String, dynamic> j) {
    final id = j['_id'] ?? j['id'];
    final target = j['targetAmount'];
    if (id is! String || j['name'] is! String || target is! num) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final saved = j['savedAmount'];
    final date = j['targetDate'];
    final icon = j['icon'];
    return SavingsGoal(
      id: id,
      name: j['name'] as String,
      targetAmount: target.toInt(),
      savedAmount: saved is num ? saved.toInt() : 0,
      isCompleted: j['isCompleted'] == true,
      targetDate: date is String ? DateTime.tryParse(date)?.toLocal() : null,
      icon: icon is String && icon.isNotEmpty ? icon : null,
    );
  }
}

/// The calls the app makes: [call] is `ReviewApi.call`, or a fake in tests.
typedef ApiCall = Future<Object?> Function(String method, String path, {Object? body, String? idempotencyKey});

/// Savings goals: list, create, edit, delete. Server routes:
/// GET and POST `/api/integrations/goals`, PATCH and DELETE
/// `/api/integrations/goals/{id}`.
class GoalsApi {
  GoalsApi(this._call);
  final ApiCall _call;

  static const _base = '/api/integrations/goals';

  /// Newest first (the server's order). An older server without these routes
  /// answers 404, which the caller shows as "update the server".
  Future<List<SavingsGoal>> list() async {
    final data = await _call('GET', _base);
    if (data is! List) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    return [for (final e in data) SavingsGoal.fromJson(_map(e))];
  }

  Future<SavingsGoal> create({
    required String name,
    required int targetAmount,
    DateTime? targetDate,
    String? icon,
    String? idempotencyKey,
  }) async {
    final body = <String, Object>{
      'name': name,
      'targetAmount': targetAmount,
      'savedAmount': 0,
      'targetDate': ?_date(targetDate),
      'icon': ?icon,
    };
    return SavingsGoal.fromJson(_map(await _call('POST', _base, body: body, idempotencyKey: idempotencyKey)));
  }

  /// Only the fields given change. The server cannot clear a target date.
  Future<SavingsGoal> update(
    String id, {
    String? name,
    int? targetAmount,
    int? savedAmount,
    DateTime? targetDate,
    String? icon,
    String? idempotencyKey,
  }) async {
    final body = <String, Object>{
      'name': ?name,
      'targetAmount': ?targetAmount,
      'savedAmount': ?savedAmount,
      'targetDate': ?_date(targetDate),
      'icon': ?icon,
    };
    final data = await _call('PATCH', '$_base/$id', body: body, idempotencyKey: idempotencyKey);
    return SavingsGoal.fromJson(_map(data));
  }

  Future<void> delete(String id, {String? idempotencyKey}) async {
    await _call('DELETE', '$_base/$id', idempotencyKey: idempotencyKey);
  }

  /// The chosen calendar day as the instant that day starts on this phone.
  static String? _date(DateTime? d) =>
      d == null ? null : DateTime(d.year, d.month, d.day).toUtc().toIso8601String();

  static Map<String, dynamic> _map(Object? data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return data.cast<String, dynamic>();
    throw const ApiException(code: 'BAD_RESPONSE', message: '');
  }
}
