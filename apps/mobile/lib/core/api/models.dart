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

  factory SourceInfo.fromJson(Map<String, dynamic> json) =>
      _$SourceInfoFromJson(json);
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

  factory ParsedFields.fromJson(Map<String, dynamic> json) =>
      _$ParsedFieldsFromJson(json);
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
    // Only on "Needs an account" items (possible_duplicate / source_conflict).
    ReviewTransaction? relatedTransaction,
    // Server's best guess for an unmatched message's account (same bank
    // and kind), preselected in the resolve sheet.
    String? suggestedAccountId,
  }) = _Capture;

  factory Capture.fromJson(Map<String, dynamic> json) =>
      _$CaptureFromJson(json);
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

  factory RefundOriginal.fromJson(Map<String, dynamic> json) =>
      _$RefundOriginalFromJson(json);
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

  factory ReviewTransaction.fromJson(Map<String, dynamic> json) =>
      _$ReviewTransactionFromJson(json);
}

@freezed
abstract class ReviewCounts with _$ReviewCounts {
  const factory ReviewCounts({
    @Default(0) int needsReview,
    @Default(0) int couldntMatch,
    @Default(0) int waitingForSms,
  }) = _ReviewCounts;

  factory ReviewCounts.fromJson(Map<String, dynamic> json) =>
      _$ReviewCountsFromJson(json);
}

@freezed
abstract class ReviewInbox with _$ReviewInbox {
  const factory ReviewInbox({
    @Default(ReviewCounts()) ReviewCounts counts,
    @Default(<ReviewTransaction>[]) List<ReviewTransaction> needsReview,
    @Default(<Capture>[]) List<Capture> couldntMatch,
  }) = _ReviewInbox;

  factory ReviewInbox.fromJson(Map<String, dynamic> json) =>
      _$ReviewInboxFromJson(json);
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

  factory CorrectionSnapshot.fromJson(Map<String, dynamic> json) =>
      _$CorrectionSnapshotFromJson(json);
}

@freezed
abstract class BalanceEffect with _$BalanceEffect {
  const factory BalanceEffect({required String accountId, required int delta}) =
      _BalanceEffect;

  factory BalanceEffect.fromJson(Map<String, dynamic> json) =>
      _$BalanceEffectFromJson(json);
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

  factory Correction.fromJson(Map<String, dynamic> json) =>
      _$CorrectionFromJson(json);
}

@freezed
abstract class Provenance with _$Provenance {
  const factory Provenance({
    required ReviewTransaction transaction,
    String? sourceCaptureId,
    @Default(<Capture>[]) List<Capture> captures,
    @Default(<Correction>[]) List<Correction> corrections,
  }) = _Provenance;

  factory Provenance.fromJson(Map<String, dynamic> json) =>
      _$ProvenanceFromJson(json);
}

/// Card details of a credit card account (Trace `card`). Amounts are paise. The limit is the card's credit line's
/// (ADR 0028): cards with the same [creditLineId] share one limit. [shareLimitWith] is only sent, never returned:
/// another card of the person to put this one on the limit of.
@freezed
abstract class CardDetails with _$CardDetails {
  const factory CardDetails({
    String? network,
    String? nameOnCard,
    String? lastFour,
    int? creditLimit,
    int? billDay,
    int? dueDay,
    String? creditLineId,
    @Default(false) bool billTogether,
    String? shareLimitWith,
  }) = _CardDetails;

  factory CardDetails.fromJson(Map<String, dynamic> json) =>
      _$CardDetailsFromJson(json);
}

/// An account as GET /api/accounts returns it (ADR 0024): the balance is opening balance plus transactions.
@freezed
abstract class Account with _$Account {
  const factory Account({
    required String id,
    required String name,
    required String type,
    @Default(0) int openingBalance,
    @Default(0) int balance,
    // A key of the shared colour list (blue, green, ...), null for the type's own.
    String? color,
    @Default(0) int sortOrder,
    // Unix ms; null while the account is live.
    int? archivedAt,
    @Default(0) int createdAt,
    @Default(0) int updatedAt,
    @Default(false) bool hasTransactions,
    CardDetails? card,
    @Default(<String>[]) List<String> matchDigits,
    // The bank or provider, an id of `lib/core/institutions.dart` (null when not known).
    String? institution,
    // ADR 0036: money moved into this account counts as saved (false from an older server).
    @Default(false) bool countsAsSavings,
  }) = _Account;

  factory Account.fromJson(Map<String, dynamic> json) =>
      _$AccountFromJson(json);
}

extension AccountX on Account {
  bool get isArchived => archivedAt != null;
  bool get isCredit => type == 'credit_card';

  /// Last four digits to show on the card face, if any: the card's own, else the first match digits.
  String? get lastFour {
    final own = card?.lastFour;
    if (own != null && own.length == 4) return own;
    return matchDigits.isEmpty ? null : matchDigits.first;
  }

  String? get network => card?.network;
  String? get cardholder => card?.nameOnCard;
}

/// A transaction category (Trace `/api/categories`). `icon` and `color` are keys, drawn by `category_style.dart`.
@freezed
abstract class Category with _$Category {
  const factory Category({
    required String id,
    // expense | income
    required String kind,
    required String name,
    @Default('tag') String icon,
    @Default('graphite') String color,
    @Default(0) int sortOrder,
    int? archivedAt,
    // Unix ms of the last change (0 from an older server): an edit sends it as its base (ADR 0032).
    @Default(0) int updatedAt,
    // ADR 0036: need | want | savings for an expense category; null is "not sorted" (and every older server).
    String? bucket,
  }) = _Category;

  factory Category.fromJson(Map<String, dynamic> json) =>
      _$CategoryFromJson(json);
}

extension CategoryX on Category {
  bool get isArchived => archivedAt != null;
}

/// Preferences (Trace `/api/settings`).
@freezed
abstract class Settings with _$Settings {
  const factory Settings({
    @Default('INR') String baseCurrency,
    @Default('Asia/Kolkata') String timezone,
    // 0 Sunday ... 6 Saturday.
    @Default(1) int weekStartsOn,
    // True once any money is in the app: the currency can no longer change.
    @Default(false) bool currencyLocked,
    // Spend limits in paise; null when not set.
    int? dailyLimit,
    int? weeklyLimit,
    // ADR 0036: take-home pay a month in paise; null uses the 3-month average.
    int? monthlyIncome,
    // ADR 0036: the needs / wants / savings split in whole percents; null while the split is off.
    SplitPercent? split,
    // Unix ms of the last change: sent back as X-Base-Updated-At so a stale save is refused (ADR 0032). Null from a
    // server that does not send it.
    int? updatedAt,
  }) = _Settings;

  factory Settings.fromJson(Map<String, dynamic> json) =>
      _$SettingsFromJson(json);
}

/// The needs / wants / savings split (ADR 0036): three whole percents that add up to 100.
@freezed
abstract class SplitPercent with _$SplitPercent {
  const factory SplitPercent({
    @Default(0) int needs,
    @Default(0) int wants,
    @Default(0) int savings,
  }) = _SplitPercent;

  factory SplitPercent.fromJson(Map<String, dynamic> json) =>
      _$SplitPercentFromJson(json);
}

@freezed
abstract class MonthlyStats with _$MonthlyStats {
  const factory MonthlyStats({
    @Default(0) int income,
    @Default(0) int expense,
    @Default(0) int net,
  }) = _MonthlyStats;

  factory MonthlyStats.fromJson(Map<String, dynamic> json) =>
      _$MonthlyStatsFromJson(json);
}

@freezed
abstract class Summary with _$Summary {
  const factory Summary({
    @Default(<Account>[]) List<Account> accounts,
    @Default(MonthlyStats()) MonthlyStats stats,
    // Not in the current backend response; shown when present.
    String? userName,
  }) = _Summary;

  factory Summary.fromJson(Map<String, dynamic> json) =>
      _$SummaryFromJson(json);
}

extension SummaryX on Summary {
  int get totalBalance => accounts.fold(0, (s, a) => s + a.balance);
}

/// One transaction as Trace sends it (GET /api/transactions). Amounts are positive paise, the type says which
/// way the money moved; a transfer has `toAccountId` and no category.
@freezed
abstract class LedgerTransaction with _$LedgerTransaction {
  const factory LedgerTransaction({
    required String id,
    // income | expense | transfer
    required String type,
    required int amount,
    required String accountId,
    String? toAccountId,
    String? categoryId,
    // Unix ms, and the local day (YYYY-MM-DD) in the person's time zone.
    required int occurredAt,
    required String localDate,
    String? payee,
    String? note,
    // manual | sms | notification | ...
    @Default('manual') String source,
    // unreviewed | confirmed, null for a row the person added.
    String? reviewStatus,
    @Default(0) int createdAt,
    @Default(0) int updatedAt,
  }) = _LedgerTransaction;

  factory LedgerTransaction.fromJson(Map<String, dynamic> json) =>
      _$LedgerTransactionFromJson(json);
}

extension LedgerTransactionX on LedgerTransaction {
  DateTime get date => DateTime.fromMillisecondsSinceEpoch(occurredAt);

  /// What the row is called: the payee, else the note, else empty.
  String get description => (payee ?? note ?? '').trim();
}

/// One page of the keyset-paged list: `nextCursor` is null on the last page.
@freezed
abstract class TransactionPage with _$TransactionPage {
  const factory TransactionPage({
    @Default(<LedgerTransaction>[]) List<LedgerTransaction> items,
    String? nextCursor,
  }) = _TransactionPage;

  factory TransactionPage.fromJson(Map<String, dynamic> json) =>
      _$TransactionPageFromJson(json);
}
