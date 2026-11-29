import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import 'api_error.dart';
import 'review_api.dart';

/// A move of money between two of the person's own accounts, as the server
/// answers it (`POST /api/integrations/transfers`, web: `src/lib/transfer-service.ts`).
/// It changes both balances and counts as neither income nor spending.
class Transfer {
  const Transfer({
    required this.id,
    required this.fromAccountId,
    required this.toAccountId,
    required this.amount,
    required this.date,
    this.description,
    this.note,
  });

  final String id;
  final String fromAccountId;
  final String toAccountId;

  /// Paise.
  final int amount;
  final DateTime date;
  final String? description;
  final String? note;

  factory Transfer.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final from = json['fromAccountId'];
    final to = json['toAccountId'];
    final amount = json['amount'];
    if (id is! String || from is! String || to is! String || amount is! num) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    String? text(Object? v) => v is String && v.trim().isNotEmpty ? v : null;
    return Transfer(
      id: id,
      fromAccountId: from,
      toAccountId: to,
      amount: amount.toInt(),
      date: DateTime.tryParse('${json['date']}') ?? DateTime.now(),
      description: text(json['description']),
      note: text(json['note']),
    );
  }
}

/// A server without transfers answers 404 (no such route) with a code other
/// than the API's own NOT_FOUND, or 405. Callers say "update the server".
bool transfersUnsupported(Object error) =>
    error is ApiException &&
    ((error.status == 404 && error.code != 'NOT_FOUND') || error.status == 405);

/// The words for a transfer failure: the server's own sentence for a rejected
/// transfer (same account twice, locked by a statement payment), plain copy
/// for an old server.
String transferErrorMessage(Object error) {
  if (transfersUnsupported(error)) {
    return 'This server is too old for transfers. Update the server.';
  }
  if (error is ApiException) {
    if (error.code == 'NOT_FOUND') {
      return 'One of the accounts no longer exists. Pull to refresh and try again.';
    }
    return error.userMessage;
  }
  return 'Something went wrong.';
}

/// Transfers over `/api/integrations/transfers`. Every write carries an
/// Idempotency-Key: pass the one made for the person's action so a retry
/// after a dropped connection is applied once.
class TransfersApi {
  const TransfersApi(this._api);
  final ReviewApi _api;

  Future<Transfer> create({
    required String fromAccountId,
    required String toAccountId,
    required int amount,
    required DateTime date,
    String? description,
    String? idempotencyKey,
  }) async {
    final data = await _api.write(
      'POST',
      '/api/integrations/transfers',
      body: {
        'fromAccountId': fromAccountId,
        'toAccountId': toAccountId,
        'amount': amount,
        'date': date.toUtc().toIso8601String(),
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
      },
      idempotencyKey: idempotencyKey,
    );
    return Transfer.fromJson(_api.asMap(data));
  }

  /// Sends only what changed. An empty [description] clears the note.
  Future<Transfer> update(
    String id, {
    String? fromAccountId,
    String? toAccountId,
    int? amount,
    DateTime? date,
    String? description,
    String? idempotencyKey,
  }) async {
    final data = await _api.write(
      'PATCH',
      '/api/integrations/transfers/${Uri.encodeComponent(id)}',
      body: {
        'fromAccountId': ?fromAccountId,
        'toAccountId': ?toAccountId,
        'amount': ?amount,
        if (date != null) 'date': date.toUtc().toIso8601String(),
        'description': ?description?.trim(),
      },
      idempotencyKey: idempotencyKey,
    );
    return Transfer.fromJson(_api.asMap(data));
  }

  /// Soft delete; both balances are put back. There is no restore, so the
  /// "Undo" after an add is this call.
  Future<void> delete(String id, {String? idempotencyKey}) async {
    await _api.write(
      'DELETE',
      '/api/integrations/transfers/${Uri.encodeComponent(id)}',
      idempotencyKey: idempotencyKey,
    );
  }
}

final transfersApiProvider = Provider<TransfersApi>(
  (ref) => TransfersApi(ref.watch(reviewApiProvider)),
);
