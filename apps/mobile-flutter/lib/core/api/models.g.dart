// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'models.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_SourceInfo _$SourceInfoFromJson(Map<String, dynamic> json) => _SourceInfo(
  label: json['label'] as String,
  priority: json['priority'] as String,
);

Map<String, dynamic> _$SourceInfoToJson(_SourceInfo instance) =>
    <String, dynamic>{'label': instance.label, 'priority': instance.priority};

_ParsedFields _$ParsedFieldsFromJson(Map<String, dynamic> json) =>
    _ParsedFields(
      kind: json['kind'] as String? ?? 'unknown',
      confidence: json['confidence'] as num? ?? 0,
      type: json['type'] as String?,
      amount: (json['amount'] as num?)?.toInt(),
      last4: json['last4'] as String?,
      merchant: json['merchant'] as String?,
      ref: json['ref'] as String?,
      date: json['date'] as String?,
    );

Map<String, dynamic> _$ParsedFieldsToJson(_ParsedFields instance) =>
    <String, dynamic>{
      'kind': instance.kind,
      'confidence': instance.confidence,
      'type': instance.type,
      'amount': instance.amount,
      'last4': instance.last4,
      'merchant': instance.merchant,
      'ref': instance.ref,
      'date': instance.date,
    };

_Capture _$CaptureFromJson(Map<String, dynamic> json) => _Capture(
  id: json['id'] as String,
  channel: json['channel'] as String,
  source: SourceInfo.fromJson(json['source'] as Map<String, dynamic>),
  sender: json['sender'] as String?,
  packageName: json['packageName'] as String?,
  receivedAt: DateTime.parse(json['receivedAt'] as String),
  text: json['text'] as String?,
  alsoSeenIn:
      (json['alsoSeenIn'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const <String>[],
  parsed: json['parsed'] == null
      ? const ParsedFields()
      : ParsedFields.fromJson(json['parsed'] as Map<String, dynamic>),
  outcome: json['outcome'] as String,
  reason: json['reason'] as String?,
  status: json['status'] as String,
  role: json['role'] as String? ?? 'primary',
  transactionId: json['transactionId'] as String?,
  duplicateOfId: json['duplicateOfId'] as String?,
  createdAt: json['createdAt'] == null
      ? null
      : DateTime.parse(json['createdAt'] as String),
  relatedTransaction: json['relatedTransaction'] == null
      ? null
      : ReviewTransaction.fromJson(
          json['relatedTransaction'] as Map<String, dynamic>,
        ),
  suggestedAccountId: json['suggestedAccountId'] as String?,
);

Map<String, dynamic> _$CaptureToJson(_Capture instance) => <String, dynamic>{
  'id': instance.id,
  'channel': instance.channel,
  'source': instance.source,
  'sender': instance.sender,
  'packageName': instance.packageName,
  'receivedAt': instance.receivedAt.toIso8601String(),
  'text': instance.text,
  'alsoSeenIn': instance.alsoSeenIn,
  'parsed': instance.parsed,
  'outcome': instance.outcome,
  'reason': instance.reason,
  'status': instance.status,
  'role': instance.role,
  'transactionId': instance.transactionId,
  'duplicateOfId': instance.duplicateOfId,
  'createdAt': instance.createdAt?.toIso8601String(),
  'relatedTransaction': instance.relatedTransaction,
  'suggestedAccountId': instance.suggestedAccountId,
};

_RefundOriginal _$RefundOriginalFromJson(Map<String, dynamic> json) =>
    _RefundOriginal(
      id: json['id'] as String,
      accountId: json['accountId'] as String,
      accountName: json['accountName'] as String?,
      amount: (json['amount'] as num).toInt(),
      currency: json['currency'] as String? ?? 'INR',
      category: json['category'] as String? ?? 'other',
      description: json['description'] as String? ?? '',
      date: DateTime.parse(json['date'] as String),
    );

Map<String, dynamic> _$RefundOriginalToJson(_RefundOriginal instance) =>
    <String, dynamic>{
      'id': instance.id,
      'accountId': instance.accountId,
      'accountName': instance.accountName,
      'amount': instance.amount,
      'currency': instance.currency,
      'category': instance.category,
      'description': instance.description,
      'date': instance.date.toIso8601String(),
    };

_ReviewTransaction _$ReviewTransactionFromJson(Map<String, dynamic> json) =>
    _ReviewTransaction(
      id: json['id'] as String,
      accountId: json['accountId'] as String,
      accountName: json['accountName'] as String?,
      type: json['type'] as String,
      amount: (json['amount'] as num).toInt(),
      currency: json['currency'] as String? ?? 'INR',
      category: json['category'] as String,
      description: json['description'] as String? ?? '',
      date: DateTime.parse(json['date'] as String),
      source: json['source'] as String? ?? 'manual',
      sourceInfo: SourceInfo.fromJson(
        json['sourceInfo'] as Map<String, dynamic>,
      ),
      reviewStatus: json['reviewStatus'] as String?,
      isDeleted: json['isDeleted'] as bool? ?? false,
      sourceCapture: json['sourceCapture'] == null
          ? null
          : Capture.fromJson(json['sourceCapture'] as Map<String, dynamic>),
      alsoSeenIn:
          (json['alsoSeenIn'] as List<dynamic>?)
              ?.map((e) => Capture.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const <Capture>[],
      refundSuggestion: json['refundSuggestion'] == null
          ? null
          : RefundOriginal.fromJson(
              json['refundSuggestion'] as Map<String, dynamic>,
            ),
    );

Map<String, dynamic> _$ReviewTransactionToJson(_ReviewTransaction instance) =>
    <String, dynamic>{
      'id': instance.id,
      'accountId': instance.accountId,
      'accountName': instance.accountName,
      'type': instance.type,
      'amount': instance.amount,
      'currency': instance.currency,
      'category': instance.category,
      'description': instance.description,
      'date': instance.date.toIso8601String(),
      'source': instance.source,
      'sourceInfo': instance.sourceInfo,
      'reviewStatus': instance.reviewStatus,
      'isDeleted': instance.isDeleted,
      'sourceCapture': instance.sourceCapture,
      'alsoSeenIn': instance.alsoSeenIn,
      'refundSuggestion': instance.refundSuggestion,
    };

_ReviewCounts _$ReviewCountsFromJson(Map<String, dynamic> json) =>
    _ReviewCounts(
      needsReview: (json['needsReview'] as num?)?.toInt() ?? 0,
      couldntMatch: (json['couldntMatch'] as num?)?.toInt() ?? 0,
      waitingForSms: (json['waitingForSms'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$ReviewCountsToJson(_ReviewCounts instance) =>
    <String, dynamic>{
      'needsReview': instance.needsReview,
      'couldntMatch': instance.couldntMatch,
      'waitingForSms': instance.waitingForSms,
    };

_ReviewInbox _$ReviewInboxFromJson(Map<String, dynamic> json) => _ReviewInbox(
  counts: json['counts'] == null
      ? const ReviewCounts()
      : ReviewCounts.fromJson(json['counts'] as Map<String, dynamic>),
  needsReview:
      (json['needsReview'] as List<dynamic>?)
          ?.map((e) => ReviewTransaction.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <ReviewTransaction>[],
  couldntMatch:
      (json['couldntMatch'] as List<dynamic>?)
          ?.map((e) => Capture.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <Capture>[],
);

Map<String, dynamic> _$ReviewInboxToJson(_ReviewInbox instance) =>
    <String, dynamic>{
      'counts': instance.counts,
      'needsReview': instance.needsReview,
      'couldntMatch': instance.couldntMatch,
    };

_CorrectionSnapshot _$CorrectionSnapshotFromJson(Map<String, dynamic> json) =>
    _CorrectionSnapshot(
      amount: (json['amount'] as num?)?.toInt(),
      type: json['type'] as String?,
      accountId: json['accountId'] as String?,
      accountName: json['accountName'] as String?,
      category: json['category'] as String?,
      date: json['date'] as String?,
      description: json['description'] as String?,
    );

Map<String, dynamic> _$CorrectionSnapshotToJson(_CorrectionSnapshot instance) =>
    <String, dynamic>{
      'amount': instance.amount,
      'type': instance.type,
      'accountId': instance.accountId,
      'accountName': instance.accountName,
      'category': instance.category,
      'date': instance.date,
      'description': instance.description,
    };

_BalanceEffect _$BalanceEffectFromJson(Map<String, dynamic> json) =>
    _BalanceEffect(
      accountId: json['accountId'] as String,
      delta: (json['delta'] as num).toInt(),
    );

Map<String, dynamic> _$BalanceEffectToJson(_BalanceEffect instance) =>
    <String, dynamic>{'accountId': instance.accountId, 'delta': instance.delta};

_Correction _$CorrectionFromJson(Map<String, dynamic> json) => _Correction(
  id: json['id'] as String,
  transactionId: json['transactionId'] as String,
  capturedMessageId: json['capturedMessageId'] as String?,
  before: json['before'] == null
      ? null
      : CorrectionSnapshot.fromJson(json['before'] as Map<String, dynamic>),
  after: json['after'] == null
      ? null
      : CorrectionSnapshot.fromJson(json['after'] as Map<String, dynamic>),
  changedFields:
      (json['changedFields'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const <String>[],
  reason: json['reason'] as String,
  note: json['note'] as String?,
  via: json['via'] as String,
  balanceEffects:
      (json['balanceEffects'] as List<dynamic>?)
          ?.map((e) => BalanceEffect.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <BalanceEffect>[],
  createdAt: DateTime.parse(json['createdAt'] as String),
  transactionLabel: json['transactionLabel'] as String?,
);

Map<String, dynamic> _$CorrectionToJson(_Correction instance) =>
    <String, dynamic>{
      'id': instance.id,
      'transactionId': instance.transactionId,
      'capturedMessageId': instance.capturedMessageId,
      'before': instance.before,
      'after': instance.after,
      'changedFields': instance.changedFields,
      'reason': instance.reason,
      'note': instance.note,
      'via': instance.via,
      'balanceEffects': instance.balanceEffects,
      'createdAt': instance.createdAt.toIso8601String(),
      'transactionLabel': instance.transactionLabel,
    };

_Provenance _$ProvenanceFromJson(Map<String, dynamic> json) => _Provenance(
  transaction: ReviewTransaction.fromJson(
    json['transaction'] as Map<String, dynamic>,
  ),
  sourceCaptureId: json['sourceCaptureId'] as String?,
  captures:
      (json['captures'] as List<dynamic>?)
          ?.map((e) => Capture.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <Capture>[],
  corrections:
      (json['corrections'] as List<dynamic>?)
          ?.map((e) => Correction.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <Correction>[],
);

Map<String, dynamic> _$ProvenanceToJson(_Provenance instance) =>
    <String, dynamic>{
      'transaction': instance.transaction,
      'sourceCaptureId': instance.sourceCaptureId,
      'captures': instance.captures,
      'corrections': instance.corrections,
    };

_Account _$AccountFromJson(Map<String, dynamic> json) => _Account(
  id: json['_id'] as String,
  name: json['name'] as String,
  type: json['type'] as String,
  balance: (json['balance'] as num?)?.toInt() ?? 0,
  currency: json['currency'] as String? ?? 'INR',
  creditMeta: json['creditMeta'] == null
      ? null
      : CreditMeta.fromJson(json['creditMeta'] as Map<String, dynamic>),
  smsLastFour:
      (json['smsLastFour'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const <String>[],
);

Map<String, dynamic> _$AccountToJson(_Account instance) => <String, dynamic>{
  '_id': instance.id,
  'name': instance.name,
  'type': instance.type,
  'balance': instance.balance,
  'currency': instance.currency,
  'creditMeta': instance.creditMeta,
  'smsLastFour': instance.smsLastFour,
};

_CreditMeta _$CreditMetaFromJson(Map<String, dynamic> json) => _CreditMeta(
  network: json['network'] as String?,
  lastFourDigits: json['lastFourDigits'] as String?,
  cardholderName: json['cardholderName'] as String?,
  creditLimit: (json['creditLimit'] as num?)?.toInt(),
);

Map<String, dynamic> _$CreditMetaToJson(_CreditMeta instance) =>
    <String, dynamic>{
      'network': instance.network,
      'lastFourDigits': instance.lastFourDigits,
      'cardholderName': instance.cardholderName,
      'creditLimit': instance.creditLimit,
    };

_MonthlyStats _$MonthlyStatsFromJson(Map<String, dynamic> json) =>
    _MonthlyStats(
      income: (json['income'] as num?)?.toInt() ?? 0,
      expense: (json['expense'] as num?)?.toInt() ?? 0,
      net: (json['net'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$MonthlyStatsToJson(_MonthlyStats instance) =>
    <String, dynamic>{
      'income': instance.income,
      'expense': instance.expense,
      'net': instance.net,
    };

_Summary _$SummaryFromJson(Map<String, dynamic> json) => _Summary(
  accounts:
      (json['accounts'] as List<dynamic>?)
          ?.map((e) => Account.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <Account>[],
  stats: json['stats'] == null
      ? const MonthlyStats()
      : MonthlyStats.fromJson(json['stats'] as Map<String, dynamic>),
  userName: json['userName'] as String?,
);

Map<String, dynamic> _$SummaryToJson(_Summary instance) => <String, dynamic>{
  'accounts': instance.accounts,
  'stats': instance.stats,
  'userName': instance.userName,
};

_LedgerTransaction _$LedgerTransactionFromJson(Map<String, dynamic> json) =>
    _LedgerTransaction(
      id: json['_id'] as String,
      account: json['account'] as String,
      type: json['type'] as String,
      amount: (json['amount'] as num).toInt(),
      currency: json['currency'] as String? ?? 'INR',
      category: json['category'] as String? ?? 'other',
      description: json['description'] as String? ?? '',
      date: DateTime.parse(json['date'] as String),
      source: json['source'] as String? ?? 'manual',
      transferTo: json['transferTo'] as String?,
      deductible: json['deductible'] as bool?,
      tags:
          (json['tags'] as List<dynamic>?)?.map((e) => e as String).toList() ??
          const <String>[],
      attachments:
          (json['attachments'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const <String>[],
      splitGroupId: json['splitGroupId'] as String?,
      recurringId: json['recurringId'] as String?,
      originalAmount: (json['originalAmount'] as num?)?.toInt(),
      originalCurrency: json['originalCurrency'] as String?,
      originalExponent: (json['originalExponent'] as num?)?.toInt(),
      rate: json['rate'] as num?,
      rateDate: json['rateDate'] == null
          ? null
          : DateTime.parse(json['rateDate'] as String),
      rateSource: json['rateSource'] as String?,
    );

Map<String, dynamic> _$LedgerTransactionToJson(_LedgerTransaction instance) =>
    <String, dynamic>{
      '_id': instance.id,
      'account': instance.account,
      'type': instance.type,
      'amount': instance.amount,
      'currency': instance.currency,
      'category': instance.category,
      'description': instance.description,
      'date': instance.date.toIso8601String(),
      'source': instance.source,
      'transferTo': instance.transferTo,
      'deductible': instance.deductible,
      'tags': instance.tags,
      'attachments': instance.attachments,
      'splitGroupId': instance.splitGroupId,
      'recurringId': instance.recurringId,
      'originalAmount': instance.originalAmount,
      'originalCurrency': instance.originalCurrency,
      'originalExponent': instance.originalExponent,
      'rate': instance.rate,
      'rateDate': instance.rateDate?.toIso8601String(),
      'rateSource': instance.rateSource,
    };

_TransactionPage _$TransactionPageFromJson(Map<String, dynamic> json) =>
    _TransactionPage(
      data:
          (json['data'] as List<dynamic>?)
              ?.map(
                (e) => LedgerTransaction.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const <LedgerTransaction>[],
      total: (json['total'] as num?)?.toInt() ?? 0,
      skip: (json['skip'] as num?)?.toInt() ?? 0,
      limit: (json['limit'] as num?)?.toInt() ?? 20,
    );

Map<String, dynamic> _$TransactionPageToJson(_TransactionPage instance) =>
    <String, dynamic>{
      'data': instance.data,
      'total': instance.total,
      'skip': instance.skip,
      'limit': instance.limit,
    };
