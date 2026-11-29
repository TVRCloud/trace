import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import 'api_error.dart';
import 'review_api.dart';

/// One line of a split purchase: a category and a whole-paise amount.
class SplitLine {
  const SplitLine({required this.category, required this.amount, this.description, this.id});
  final String category;
  final int amount;
  final String? description;

  /// The server's row id for a saved line; null for one still being typed.
  final String? id;

  Map<String, Object> toJson() => {
    'category': category.trim(),
    'amount': amount,
    if (description != null && description!.trim().isNotEmpty) 'description': description!.trim(),
  };

  static SplitLine fromJson(Object? raw) {
    if (raw is! Map) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    final amount = raw['amount'];
    final category = raw['category'];
    if (amount is! num || category is! String) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    final d = raw['description'];
    return SplitLine(
      id: raw['id']?.toString(),
      category: category,
      amount: amount.toInt(),
      description: d is String && d.trim().isNotEmpty ? d : null,
    );
  }
}

/// GET /transactions/{id}/splits: `splitGroupId` is null for a plain row,
/// which then answers its one line.
class SplitInfo {
  const SplitInfo({required this.splitGroupId, required this.total, required this.lines});
  final String? splitGroupId;
  final int total;
  final List<SplitLine> lines;

  bool get isSplit => splitGroupId != null && lines.length > 1;
}

/// A receipt's metadata (never the image bytes).
class ReceiptMeta {
  const ReceiptMeta({required this.id, required this.contentType, required this.size, this.createdAt});
  final String id;
  final String contentType;
  final int size;
  final DateTime? createdAt;

  static ReceiptMeta fromJson(Object? raw) {
    if (raw is! Map || raw['id'] == null) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    final size = raw['size'];
    return ReceiptMeta(
      id: raw['id'].toString(),
      contentType: raw['contentType']?.toString() ?? 'image/jpeg',
      size: size is num ? size.toInt() : 0,
      createdAt: DateTime.tryParse(raw['createdAt']?.toString() ?? ''),
    );
  }
}

/// Tag suggestions, splits and receipts over `/api/integrations/transactions/...`
/// and `/api/integrations/receipts/...` (web: `src/lib/{tags,split-service,receipt-service}.ts`).
/// A server older than Phase 6 answers a plain 404 for all of them; use
/// [isOldServer] from `budgets_api.dart` to tell that from a missing row.
/// Writes carry an Idempotency-Key; pass the one made for the user's action
/// so a retry is applied once.
class TxnExtrasApi {
  const TxnExtrasApi(this._api);
  final ReviewApi _api;

  static String _tx(String id) => '/api/integrations/transactions/${Uri.encodeComponent(id)}';

  /// The user's own tags, most used first (link tags are never listed).
  Future<List<({String tag, int count})>> tags() async {
    final data = await _api.getJson('/api/integrations/transactions/tags');
    if (data is! List) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    return [
      for (final e in data)
        if (e is Map && e['tag'] is String) (tag: e['tag'] as String, count: (e['count'] as num?)?.toInt() ?? 0),
    ];
  }

  Future<SplitInfo> splits(String id) async {
    final m = _api.asMap(await _api.getJson('${_tx(id)}/splits'));
    final lines = m['lines'];
    final total = m['total'];
    if (lines is! List || total is! num) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    return SplitInfo(
      splitGroupId: m['splitGroupId']?.toString(),
      total: total.toInt(),
      lines: [for (final l in lines) SplitLine.fromJson(l)],
    );
  }

  /// Replaces the lines (or turns a plain expense into a split). The total
  /// never changes, so no balance moves.
  Future<void> replaceSplits(String id, List<SplitLine> lines, {String? idempotencyKey}) async {
    await _api.write(
      'PUT',
      '${_tx(id)}/splits',
      body: {'splits': [for (final l in lines) l.toJson()]},
      idempotencyKey: idempotencyKey,
    );
  }

  Future<List<ReceiptMeta>> receipts(String id) async {
    final data = await _api.getJson('${_tx(id)}/receipts');
    if (data is! List) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    return [for (final e in data) ReceiptMeta.fromJson(e)];
  }

  /// Uploads one photo as the raw request body. At most 3 MB (compress
  /// first, see `compressReceipt`).
  Future<ReceiptMeta> uploadReceipt(String id, Uint8List bytes, {String? idempotencyKey}) async {
    final data = await _api.sendBytes('${_tx(id)}/receipts', bytes, idempotencyKey: idempotencyKey);
    return ReceiptMeta.fromJson(data);
  }

  Future<Uint8List> receiptBytes(String receiptId) =>
      _api.getBytes('/api/integrations/receipts/${Uri.encodeComponent(receiptId)}');

  Future<void> deleteReceipt(String receiptId, {String? idempotencyKey}) async {
    await _api.write(
      'DELETE',
      '/api/integrations/receipts/${Uri.encodeComponent(receiptId)}',
      idempotencyKey: idempotencyKey,
    );
  }
}

final txnExtrasApiProvider = Provider<TxnExtrasApi>((ref) => TxnExtrasApi(ref.watch(reviewApiProvider)));
