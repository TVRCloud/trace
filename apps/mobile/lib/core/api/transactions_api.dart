import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import 'api_error.dart';
import 'models.dart';
import 'review_api.dart';
import 'uuid.dart';

/// `YYYY-MM-DD` of a date in the phone's local time, the form Trace filters and files rows by.
String localDateOf(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Transactions calls (`/api/transactions`, issue 20): add, edit, delete with Undo, list with a keyset cursor.
/// A create carries an id made by the app, so a retry with the same id returns the same row.
class TransactionsApi {
  TransactionsApi(this._api);
  final ReviewApi _api;

  /// Newest first, one page at a time: pass the previous page's `nextCursor` as [cursor]. [type] is income |
  /// expense | transfer. [from] and [to] are inclusive local days.
  Future<TransactionPage> list({
    int limit = 30,
    String? cursor,
    String? type,
    String? accountId,
    String? categoryId,
    String? q,
    DateTime? from,
    DateTime? to,
  }) async {
    final query = <String, String>{
      'limit': '$limit',
      'cursor': ?cursor,
      'type': ?type,
      'accountId': ?accountId,
      'categoryId': ?categoryId,
      if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      if (from != null) 'from': localDateOf(from),
      if (to != null) 'to': localDateOf(to),
    };
    final path = Uri(
      path: '/api/transactions',
      queryParameters: query,
    ).toString();
    return TransactionPage.fromJson(
      _api.asMap(await _api.request('GET', path)),
    );
  }

  /// GET /api/transactions/{id}.
  Future<LedgerTransaction> get(String id) async =>
      _one(await _api.request('GET', '/api/transactions/$id'));

  /// POST /api/transactions. [amount] is positive paise. An expense or income needs [categoryId]; a transfer
  /// needs [toAccountId] and has no category. [date] is the instant; [localDate] is the day it is filed under (the settings zone's), the phone's reading of [date] when null.
  Future<LedgerTransaction> create({
    required String type,
    required int amount,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    required DateTime date,
    String? localDate,
    String? payee,
    String? note,
    String? id,
  }) async {
    return _one(
      await _api.request(
        'POST',
        '/api/transactions',
        body: <String, Object?>{
          'id': id ?? newUuidV7(),
          'type': type,
          'amount': amount,
          'accountId': accountId,
          'toAccountId': type == 'transfer' ? toAccountId : null,
          'categoryId': type == 'transfer' ? null : categoryId,
          'occurredAt': date.millisecondsSinceEpoch,
          'localDate': localDate ?? localDateOf(date),
          'payee': _blank(payee),
          'note': _blank(note),
        },
      ),
    );
  }

  /// PATCH /api/transactions/{id} with only the fields that changed: type, amount, accountId, toAccountId,
  /// categoryId, occurredAt, localDate, payee, note (the server checks the merged result). [baseUpdatedAt] is the
  /// row's `updatedAt` when the edit was opened: a 409 `CONFLICT` with the current row answers a change made on
  /// another device in between (ADR 0032).
  Future<LedgerTransaction> update(
    String id,
    Map<String, Object?> changes, {
    int? baseUpdatedAt,
  }) async => _one(
    await _api.request(
      'PATCH',
      '/api/transactions/$id',
      body: changes,
      headers: ReviewApi.baseHeaders(baseUpdatedAt),
    ),
  );

  /// DELETE /api/transactions/{id}: a soft delete; [restore] undoes it. A repeated delete answers 204 with no body
  /// (it is already gone): that is a success too, and answers null.
  Future<LedgerTransaction?> delete(String id) async {
    final data = await _api.request('DELETE', '/api/transactions/$id');
    return data == null ? null : _one(data);
  }

  /// POST /api/transactions/{id}/restore: Undo a delete.
  Future<LedgerTransaction> restore(String id) async => _one(
    await _api.request(
      'POST',
      '/api/transactions/$id/restore',
      body: const <String, Object>{},
    ),
  );

  static String? _blank(String? s) =>
      s == null || s.trim().isEmpty ? null : s.trim();

  LedgerTransaction _one(Object? data) {
    if (data is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return LedgerTransaction.fromJson(Map<String, dynamic>.from(data));
  }
}

final transactionsApiProvider = Provider<TransactionsApi>(
  (ref) => TransactionsApi(ref.watch(reviewApiProvider)),
);
