import 'api_error.dart';
import 'models.dart';
import 'review_api.dart';

/// Where a refund match stands, as the server names it.
enum RefundStatus {
  suggested,
  confirmed,
  rejected;

  static RefundStatus parse(Object? v) => switch (v) {
    'confirmed' => confirmed,
    'rejected' => rejected,
    _ => suggested,
  };
}

/// One row of `GET /api/integrations/refunds`: a credit that looks like the
/// money back for [original], waiting for a yes or no.
class RefundSuggestion {
  const RefundSuggestion({
    required this.id,
    required this.accountId,
    required this.accountName,
    required this.amount,
    required this.currency,
    required this.category,
    required this.description,
    required this.date,
    required this.status,
    required this.original,
  });

  /// The id of the credit (the income transaction), which is what confirm
  /// and reject take.
  final String id;
  final String accountId;
  final String? accountName;

  /// Paise.
  final int amount;
  final String currency;
  final String category;
  final String description;
  final DateTime date;
  final RefundStatus status;

  /// The expense it probably refunds. The server drops suggestions whose
  /// expense is gone, so this is only null on a confirm or reject answer.
  final RefundOriginal? original;

  /// Less than the whole expense came back.
  bool get isPartial => original != null && amount < original!.amount;

  /// Throws [ApiException] `BAD_RESPONSE` for a row that is not a refund.
  factory RefundSuggestion.fromJson(Object? json) {
    if (json is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final id = json['id'];
    final amount = json['amount'];
    final date = json['date'] is String
        ? DateTime.tryParse(json['date'] as String)?.toLocal()
        : null;
    if (id is! String || amount is! num || date == null) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    String str(String k) => json[k] is String ? json[k] as String : '';
    final original = json['original'];
    return RefundSuggestion(
      id: id,
      accountId: str('accountId'),
      accountName: json['accountName'] is String
          ? json['accountName'] as String
          : null,
      amount: amount.toInt(),
      currency: str('currency').isEmpty ? 'INR' : str('currency'),
      category: str('category'),
      description: str('description'),
      date: date,
      status: RefundStatus.parse(json['status']),
      original: original is Map
          ? RefundOriginal.fromJson(Map<String, dynamic>.from(original))
          : null,
    );
  }
}

/// The refund calls under `/api/integrations/refunds`. Writes carry an
/// Idempotency-Key, so a retry after a dropped reply is applied once.
class RefundsApi {
  const RefundsApi(this._api);
  final ReviewApi _api;

  static const _base = '/api/integrations/refunds';

  /// Suggested matches waiting for the person, newest first.
  Future<List<RefundSuggestion>> list() async {
    final data = await _api.getJson(_base);
    if (data is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return [for (final row in data) RefundSuggestion.fromJson(row)];
  }

  /// "Yes, this is the refund". The refund takes the expense's category and
  /// comes off it in reports; balances do not move. [originalId] links a
  /// different expense than the suggested one.
  Future<RefundSuggestion> confirm(
    String creditId, {
    String? originalId,
    String? idempotencyKey,
  }) async => _one(
    await _api.mutateJson(
      'POST',
      '$_base/${Uri.encodeComponent(creditId)}/confirm',
      body: originalId == null ? null : {'originalId': originalId},
      idempotencyKey: idempotencyKey,
    ),
  );

  /// "Not a refund": drops a suggestion for good, or unlinks a confirmed
  /// refund and gives it back the category it had. This is also the Undo of
  /// [confirm].
  Future<RefundSuggestion> reject(
    String creditId, {
    String? idempotencyKey,
  }) async => _one(
    await _api.mutateJson(
      'POST',
      '$_base/${Uri.encodeComponent(creditId)}/reject',
      idempotencyKey: idempotencyKey,
    ),
  );

  RefundSuggestion _one(Object? data) {
    final m = _api.asMap(data);
    return RefundSuggestion.fromJson(m['refund']);
  }
}
