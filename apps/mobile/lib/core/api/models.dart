// Wire models for the backend's /api/integrations/* responses. Shapes follow
// src/lib/reconcile/inbox.ts (serializeCapture / serializeTxn /
// serializeCorrection) and the summary / accounts routes. Amounts are
// integer paise.
import 'package:freezed_annotation/freezed_annotation.dart';

part 'models.freezed.dart';
part 'models.g.dart';

@freezed
abstract class SourceInfo with _$SourceInfo {
  const factory SourceInfo({
    required String label,
    // primary | secondary | fallback | manual
    required String priority,
  }) = _SourceInfo;

  factory SourceInfo.fromJson(Map<String, dynamic> json) => _$SourceInfoFromJson(json);
}

@freezed
abstract class ParsedFields with _$ParsedFields {
  const factory ParsedFields({
    @Default('unknown') String kind,
    @Default(0) num confidence,
    // income | expense
    String? type,
    int? amount,
    String? last4,
    String? merchant,
    String? ref,
    String? date,
  }) = _ParsedFields;

  factory ParsedFields.fromJson(Map<String, dynamic> json) => _$ParsedFieldsFromJson(json);
}

@freezed
abstract class Capture with _$Capture {
  const factory Capture({
    required String id,
    // sms | notification | n8n
    required String channel,
    required SourceInfo source,
    String? sender,
    String? packageName,
    required DateTime receivedAt,
    // Decrypted raw text, owner only. Never log.
    String? text,
    @Default(<String>[]) List<String> alsoSeenIn,
    @Default(ParsedFields()) ParsedFields parsed,
    required String outcome,
    String? reason,
    required String status,
    @Default('primary') String role,
    String? transactionId,
    String? duplicateOfId,
    DateTime? createdAt,
    // Only on "Couldn't match" items (possible_duplicate / source_conflict).
    ReviewTransaction? relatedTransaction,
    // Server's best guess for an unmatched message's account (same bank
    // and kind), preselected in the resolve sheet.
    String? suggestedAccountId,
  }) = _Capture;

  factory Capture.fromJson(Map<String, dynamic> json) => _$CaptureFromJson(json);
}

/// An earlier expense a credit probably refunds, as the server sends it in
/// `refundSuggestion` (review inbox) and `original` (`/refunds`).
@freezed
abstract class RefundOriginal with _$RefundOriginal {
  const factory RefundOriginal({
    required String id,
    required String accountId,
    String? accountName,
    required int amount,
    @Default('INR') String currency,
    @Default('other') String category,
    @Default('') String description,
    required DateTime date,
  }) = _RefundOriginal;

  factory RefundOriginal.fromJson(Map<String, dynamic> json) => _$RefundOriginalFromJson(json);
}

@freezed
abstract class ReviewTransaction with _$ReviewTransaction {
  const factory ReviewTransaction({
    required String id,
    required String accountId,
    String? accountName,
    // income | expense | transfer
    required String type,
    required int amount,
    @Default('INR') String currency,
    required String category,
    @Default('') String description,
    required DateTime date,
    @Default('manual') String source,
    required SourceInfo sourceInfo,
    String? reviewStatus,
    @Default(false) bool isDeleted,
    Capture? sourceCapture,
    @Default(<Capture>[]) List<Capture> alsoSeenIn,
    // The earlier expense this credit looks like the refund of; null when
    // there is none or the server is older than the refund matching.
    RefundOriginal? refundSuggestion,
  }) = _ReviewTransaction;

  factory ReviewTransaction.fromJson(Map<String, dynamic> json) => _$ReviewTransactionFromJson(json);
}

@freezed
abstract class ReviewCounts with _$ReviewCounts {
  const factory ReviewCounts({
    @Default(0) int needsReview,
    @Default(0) int couldntMatch,
    @Default(0) int waitingForSms,
  }) = _ReviewCounts;

  factory ReviewCounts.fromJson(Map<String, dynamic> json) => _$ReviewCountsFromJson(json);
}

@freezed
abstract class ReviewInbox with _$ReviewInbox {
  const factory ReviewInbox({
    @Default(ReviewCounts()) ReviewCounts counts,
    @Default(<ReviewTransaction>[]) List<ReviewTransaction> needsReview,
    @Default(<Capture>[]) List<Capture> couldntMatch,
  }) = _ReviewInbox;

  factory ReviewInbox.fromJson(Map<String, dynamic> json) => _$ReviewInboxFromJson(json);
}

@freezed
abstract class CorrectionSnapshot with _$CorrectionSnapshot {
  const factory CorrectionSnapshot({
    int? amount,
    String? type,
    String? accountId,
    String? accountName,
    String? category,
    String? date,
    String? description,
  }) = _CorrectionSnapshot;

  factory CorrectionSnapshot.fromJson(Map<String, dynamic> json) => _$CorrectionSnapshotFromJson(json);
}

@freezed
abstract class BalanceEffect with _$BalanceEffect {
  const factory BalanceEffect({required String accountId, required int delta}) = _BalanceEffect;

  factory BalanceEffect.fromJson(Map<String, dynamic> json) => _$BalanceEffectFromJson(json);
}

@freezed
abstract class Correction with _$Correction {
  const factory Correction({
    required String id,
    required String transactionId,
    String? capturedMessageId,
    CorrectionSnapshot? before,
    CorrectionSnapshot? after,
    @Default(<String>[]) List<String> changedFields,
    required String reason,
    String? note,
    required String via,
    @Default(<BalanceEffect>[]) List<BalanceEffect> balanceEffects,
    required DateTime createdAt,
    String? transactionLabel,
  }) = _Correction;

  factory Correction.fromJson(Map<String, dynamic> json) => _$CorrectionFromJson(json);
}

@freezed
abstract class Provenance with _$Provenance {
  const factory Provenance({
    required ReviewTransaction transaction,
    String? sourceCaptureId,
    @Default(<Capture>[]) List<Capture> captures,
    @Default(<Correction>[]) List<Correction> corrections,
  }) = _Provenance;

  factory Provenance.fromJson(Map<String, dynamic> json) => _$ProvenanceFromJson(json);
}

@freezed
abstract class Account with _$Account {
  const factory Account({
    @JsonKey(name: '_id') required String id,
    required String name,
    required String type,
    @Default(0) int balance,
    @Default('INR') String currency,
    // Not in every summary response yet; the card face falls back without them.
    CreditMeta? creditMeta,
    @Default(<String>[]) List<String> smsLastFour,
  }) = _Account;

  factory Account.fromJson(Map<String, dynamic> json) => _$AccountFromJson(json);
}

/// Card details the server keeps on credit cards (the web's `creditMeta`).
@freezed
abstract class CreditMeta with _$CreditMeta {
  const factory CreditMeta({
    String? network,
    String? lastFourDigits,
    String? cardholderName,
    int? creditLimit,
  }) = _CreditMeta;

  factory CreditMeta.fromJson(Map<String, dynamic> json) => _$CreditMetaFromJson(json);
}

extension AccountX on Account {
  /// Last four digits to show on the card face, if the server sent any.
  String? get lastFour {
    final own = creditMeta?.lastFourDigits;
    if (own != null && own.length == 4) return own;
    return smsLastFour.isEmpty ? null : smsLastFour.first;
  }

  String? get network => creditMeta?.network;
  String? get cardholder => creditMeta?.cardholderName;
}

@freezed
abstract class MonthlyStats with _$MonthlyStats {
  const factory MonthlyStats({
    @Default(0) int income,
    @Default(0) int expense,
    @Default(0) int net,
  }) = _MonthlyStats;

  factory MonthlyStats.fromJson(Map<String, dynamic> json) => _$MonthlyStatsFromJson(json);
}

@freezed
abstract class Summary with _$Summary {
  const factory Summary({
    @Default(<Account>[]) List<Account> accounts,
    @Default(MonthlyStats()) MonthlyStats stats,
    // Not in the current backend response; shown when present.
    String? userName,
  }) = _Summary;

  factory Summary.fromJson(Map<String, dynamic> json) => _$SummaryFromJson(json);
}

extension SummaryX on Summary {
  int get totalBalance => accounts.fold(0, (s, a) => s + a.balance);
}

/// One row of GET /api/integrations/transactions (the raw ledger document,
/// shared with the web's GET /api/transactions). Read-only on the phone.
@freezed
abstract class LedgerTransaction with _$LedgerTransaction {
  const factory LedgerTransaction({
    @JsonKey(name: '_id') required String id,
    // Account ObjectId.
    required String account,
    // income | expense | transfer
    required String type,
    required int amount,
    @Default('INR') String currency,
    @Default('other') String category,
    @Default('') String description,
    required DateTime date,
    // manual | sms | notification | n8n | ...
    @Default('manual') String source,
    String? transferTo,
    // Tax: true or false overrides the deductible category list for this expense, null follows the list.
    bool? deductible,
    // Free tags, including server-owned link tags (`loan:...`); show only
    // `userTags(tags)` from `txn_extras.dart`.
    @Default(<String>[]) List<String> tags,
    // Receipt ids on this row (an older server sends none).
    @Default(<String>[]) List<String> attachments,
    // Shared by the rows of one split purchase; null for a plain row.
    String? splitGroupId,
    // Set on an instalment of a recurring series (the server cannot split these).
    String? recurringId,
    // A spend in another currency (server Phase 6): `amount` is then our
    // conversion into the base currency and these say what was actually paid.
    // All null on a plain row and on an older server.
    int? originalAmount,
    String? originalCurrency,
    int? originalExponent,
    num? rate,
    DateTime? rateDate,
    // provider | client
    String? rateSource,
  }) = _LedgerTransaction;

  factory LedgerTransaction.fromJson(Map<String, dynamic> json) => _$LedgerTransactionFromJson(json);
}

extension LedgerForeignX on LedgerTransaction {
  /// Paid in a currency other than the base one: the row has both figures.
  bool get isForeign => originalAmount != null && originalCurrency != null;
}

@freezed
abstract class TransactionPage with _$TransactionPage {
  const factory TransactionPage({
    @Default(<LedgerTransaction>[]) List<LedgerTransaction> data,
    @Default(0) int total,
    @Default(0) int skip,
    @Default(20) int limit,
  }) = _TransactionPage;

  factory TransactionPage.fromJson(Map<String, dynamic> json) => _$TransactionPageFromJson(json);
}
