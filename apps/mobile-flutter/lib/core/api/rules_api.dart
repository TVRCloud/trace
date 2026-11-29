import 'api_error.dart';
import 'goals_api.dart' show ApiCall;

/// What a rule looks at.
enum RuleField {
  /// The merchant text of a payment.
  merchant('merchant'),

  /// A UPI id (name@bank) found in the merchant or the message.
  upi('upi'),

  /// The whole bank message.
  text('text');

  const RuleField(this.wire);
  final String wire;

  static RuleField? parse(Object? v) {
    for (final f in values) {
      if (f.wire == v) return f;
    }
    return null;
  }
}

/// How the value is compared. Both ignore case and surrounding spaces.
enum RuleOp {
  contains('contains'),
  equals('equals');

  const RuleOp(this.wire);
  final String wire;

  static RuleOp? parse(Object? v) {
    for (final o in values) {
      if (o.wire == v) return o;
    }
    return null;
  }
}

/// One categorise rule from `/api/integrations/rules`.
class CategoryRule {
  const CategoryRule({
    required this.id,
    required this.field,
    required this.op,
    required this.value,
    this.category,
    this.merchantName,
    this.accountId,
    this.tags = const [],
    this.priority = 100,
    this.isActive = true,
  });

  final String id;
  final RuleField field;
  final RuleOp op;
  final String value;

  /// What the rule sets; at least one of these four is present.
  final String? category;
  final String? merchantName;
  final String? accountId;
  final List<String> tags;

  /// Lower runs first; the first matching rule wins.
  final int priority;
  final bool isActive;

  bool get setsAnything =>
      category != null ||
      merchantName != null ||
      accountId != null ||
      tags.isNotEmpty;

  /// The server's matching, done here so a form can say at once whether a
  /// sample would match: trimmed, case-insensitive, contains or equals.
  bool matches(String sample) {
    final a = sample.trim().toLowerCase();
    final b = value.trim().toLowerCase();
    if (a.isEmpty || b.isEmpty) return false;
    return op == RuleOp.equals ? a == b : a.contains(b);
  }

  CategoryRule copyWith({int? priority, bool? isActive}) => CategoryRule(
    id: id,
    field: field,
    op: op,
    value: value,
    category: category,
    merchantName: merchantName,
    accountId: accountId,
    tags: tags,
    priority: priority ?? this.priority,
    isActive: isActive ?? this.isActive,
  );

  factory CategoryRule.fromJson(Map<String, dynamic> j) {
    final id = j['id'] ?? j['_id'];
    final field = RuleField.parse(j['field']);
    final value = j['value'];
    if (id is! String || field == null || value is! String) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    String? text(Object? v) => v is String && v.trim().isNotEmpty ? v : null;
    final tags = j['tags'];
    final priority = j['priority'];
    return CategoryRule(
      id: id,
      field: field,
      op: RuleOp.parse(j['op']) ?? RuleOp.contains,
      value: value,
      category: text(j['category']),
      merchantName: text(j['merchantName']),
      accountId: text(j['accountId']),
      tags: tags is List
          ? [
              for (final t in tags)
                if (t is String) t,
            ]
          : const [],
      priority: priority is num ? priority.toInt() : 100,
      isActive: j['isActive'] != false,
    );
  }
}

/// What `POST /rules/test` answered: whether a rule would fire, and what it
/// would set. Nothing is written.
class RuleTestResult {
  const RuleTestResult({
    required this.matched,
    this.ruleId,
    this.category,
    this.merchantName,
    this.accountId,
    this.tags = const [],
  });
  final bool matched;
  final String? ruleId;
  final String? category;
  final String? merchantName;
  final String? accountId;
  final List<String> tags;

  factory RuleTestResult.fromJson(Map<String, dynamic> j) {
    if (j['matched'] != true) return const RuleTestResult(matched: false);
    final r = j['rule'];
    final m = r is Map ? r.cast<String, dynamic>() : const <String, dynamic>{};
    String? text(Object? v) => v is String && v.trim().isNotEmpty ? v : null;
    final tags = m['tags'];
    return RuleTestResult(
      matched: true,
      ruleId: text(m['ruleId']),
      category: text(m['category']),
      merchantName: text(m['merchantName']),
      accountId: text(m['accountId']),
      tags: tags is List
          ? [
              for (final t in tags)
                if (t is String) t,
            ]
          : const [],
    );
  }
}

/// Categorise rules. Server routes (all under `/api/integrations/rules`): GET
/// and POST the list, PATCH and DELETE `{id}`, POST `test`. An older server
/// answers 404, which the caller shows as "update the server".
class RulesApi {
  RulesApi(this._call);
  final ApiCall _call;

  static const _base = '/api/integrations/rules';

  /// In the order they run.
  Future<List<CategoryRule>> list() async {
    final data = await _call('GET', _base);
    if (data is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return [for (final e in data) CategoryRule.fromJson(_map(e))];
  }

  /// At least one of [category], [merchantName], [accountId] or [tags] must be
  /// given; the server answers 400 otherwise and 409 for a duplicate.
  Future<CategoryRule> create({
    required RuleField field,
    required String value,
    RuleOp op = RuleOp.contains,
    String? category,
    String? merchantName,
    String? accountId,
    List<String> tags = const [],
    int? priority,
    bool? isActive,
    String? idempotencyKey,
  }) async {
    final body = <String, Object>{
      'field': field.wire,
      'op': op.wire,
      'value': value,
      'category': ?category,
      'merchantName': ?merchantName,
      'accountId': ?accountId,
      if (tags.isNotEmpty) 'tags': tags,
      'priority': ?priority,
      'isActive': ?isActive,
    };
    return CategoryRule.fromJson(
      _map(
        await _call('POST', _base, body: body, idempotencyKey: idempotencyKey),
      ),
    );
  }

  /// Only the keys in [changes] are sent. A `null` value clears `category`,
  /// `merchantName` or `accountId`.
  Future<CategoryRule> update(
    String id,
    Map<String, Object?> changes, {
    String? idempotencyKey,
  }) async {
    return CategoryRule.fromJson(
      _map(
        await _call(
          'PATCH',
          '$_base/$id',
          body: changes,
          idempotencyKey: idempotencyKey,
        ),
      ),
    );
  }

  Future<void> delete(String id, {String? idempotencyKey}) async {
    await _call('DELETE', '$_base/$id', idempotencyKey: idempotencyKey);
  }

  /// Which rule would fire for these, with nothing written. The server sends
  /// no Idempotency-Key requirement for it.
  Future<RuleTestResult> test({
    String? merchant,
    String? text,
    String? upi,
  }) async {
    final body = <String, Object>{
      if (merchant != null && merchant.trim().isNotEmpty)
        'merchant': merchant.trim(),
      if (text != null && text.trim().isNotEmpty) 'text': text.trim(),
      if (upi != null && upi.trim().isNotEmpty) 'upi': upi.trim(),
    };
    final data = await _call('POST', '$_base/test', body: body);
    return RuleTestResult.fromJson(_map(data));
  }

  static Map<String, dynamic> _map(Object? data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return data.cast<String, dynamic>();
    throw const ApiException(code: 'BAD_RESPONSE', message: '');
  }
}
