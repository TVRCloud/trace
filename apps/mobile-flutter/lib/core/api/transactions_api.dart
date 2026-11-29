import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import 'api_error.dart';
import 'review_api.dart';
import 'txn_extras_api.dart' show SplitLine;

/// Hand-entered transactions: POST, PATCH and DELETE on
/// `/api/integrations/transactions` (web: `src/app/api/integrations/transactions/`).
///
/// A server edit can change only the merchant, category, note, tags and date.
/// Amount, type and account are fixed once a transaction exists (it would
/// need a balance reversal), the same rule as the web app: to change them,
/// delete it and add it again.
class TransactionsApi {
  TransactionsApi(this._api);
  final ReviewApi _api;

  /// Creates an income or expense row and returns its id. [amount] is paise
  /// of the base currency. For a spend in another currency pass
  /// [originalAmount] (integer minor units: cents, yen, fils) with
  /// [originalCurrency] and leave [amount] out: the server converts once and
  /// stores the base amount beside the original. [rate] (base units per one
  /// unit of that currency) overrides the server's; it must be near today's
  /// rate. Exactly one of the two forms: never both, never half of the pair.
  /// A new row lands in the review inbox as unreviewed (the server marks
  /// every integration write that way); the caller confirms it right after,
  /// because the person just typed the values.
  Future<String> create({
    required String accountId,
    required String type,
    int? amount,
    int? originalAmount,
    String? originalCurrency,
    double? rate,
    required String category,
    required DateTime date,
    String? description,
    List<String>? tags,
    List<SplitLine>? splits,
    String? idempotencyKey,
  }) async {
    final foreign = originalAmount != null || originalCurrency != null;
    if (foreign) {
      if (originalAmount == null || originalCurrency == null || amount != null) {
        throw ArgumentError('send originalAmount with originalCurrency and without amount');
      }
      if (originalAmount <= 0) throw ArgumentError('originalAmount must be positive');
    } else if (amount == null) {
      throw ArgumentError('amount is required');
    }
    if (rate != null && (!foreign || !rate.isFinite || rate <= 0)) {
      throw ArgumentError('rate needs a foreign amount and must be positive');
    }
    final data = await _api.write(
      'POST',
      '/api/integrations/transactions',
      body: {
        'accountId': accountId,
        'type': type,
        if (!foreign) 'amount': amount,
        if (foreign) ...{
          'originalAmount': originalAmount,
          'originalCurrency': originalCurrency!.toUpperCase(),
          'rate': ?rate,
        },
        'category': category.trim(),
        if (description != null && description.trim().isNotEmpty) 'description': description.trim(),
        'date': date.toUtc().toIso8601String(),
        // Tags are accepted with a foreign spend too: the server's create rules only forbid originalAmount with a
        // transfer, a split or a recurring series.
        if (tags != null && tags.isNotEmpty) 'tags': tags,
        // One row per line; the amount stays the total and the lines add up to it.
        if (splits != null && splits.length > 1) 'splits': [for (final l in splits) l.toJson()],
      },
      idempotencyKey: idempotencyKey,
    );
    final id = _api.asMap(data)['id'];
    if (id is! String) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    return id;
  }

  /// Changes only the fields given. [date] is sent as an ISO UTC instant.
  Future<void> update(
    String id, {
    String? description,
    String? category,
    DateTime? date,
    List<String>? tags,
    String? idempotencyKey,
  }) async {
    await _api.write(
      'PATCH',
      '/api/integrations/transactions/${Uri.encodeComponent(id)}',
      body: {
        'description': ?description?.trim(),
        'category': ?category?.trim(),
        if (date != null) 'date': date.toUtc().toIso8601String(),
        // Only the person's own tags are sent. The server keeps its link tags (loan:, repayment:, credit_statement:,
        // loan_principal) whatever a PATCH carries: `mergeUserTags` in its update path (`src/lib/transaction-service.ts`).
        'tags': ?tags,
      },
      idempotencyKey: idempotencyKey,
    );
  }

  /// Deletes the transaction and reverses its effect on the account balance.
  Future<void> delete(String id, {String? idempotencyKey}) async {
    await _api.write('DELETE', '/api/integrations/transactions/${Uri.encodeComponent(id)}', idempotencyKey: idempotencyKey);
  }
}

final transactionsApiProvider = Provider<TransactionsApi>((ref) => TransactionsApi(ref.watch(reviewApiProvider)));
