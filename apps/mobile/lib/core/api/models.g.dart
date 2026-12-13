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

_CardDetails _$CardDetailsFromJson(Map<String, dynamic> json) => _CardDetails(
  network: json['network'] as String?,
  nameOnCard: json['nameOnCard'] as String?,
  lastFour: json['lastFour'] as String?,
  creditLimit: (json['creditLimit'] as num?)?.toInt(),
  billDay: (json['billDay'] as num?)?.toInt(),
  dueDay: (json['dueDay'] as num?)?.toInt(),
  creditLineId: json['creditLineId'] as String?,
  billTogether: json['billTogether'] as bool? ?? false,
  shareLimitWith: json['shareLimitWith'] as String?,
);

Map<String, dynamic> _$CardDetailsToJson(_CardDetails instance) =>
    <String, dynamic>{
      'network': instance.network,
      'nameOnCard': instance.nameOnCard,
      'lastFour': instance.lastFour,
      'creditLimit': instance.creditLimit,
      'billDay': instance.billDay,
      'dueDay': instance.dueDay,
      'creditLineId': instance.creditLineId,
      'billTogether': instance.billTogether,
      'shareLimitWith': instance.shareLimitWith,
    };

_Account _$AccountFromJson(Map<String, dynamic> json) => _Account(
  id: json['id'] as String,
  name: json['name'] as String,
  type: json['type'] as String,
  openingBalance: (json['openingBalance'] as num?)?.toInt() ?? 0,
  balance: (json['balance'] as num?)?.toInt() ?? 0,
  color: json['color'] as String?,
  sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
  archivedAt: (json['archivedAt'] as num?)?.toInt(),
  createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
  updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
  hasTransactions: json['hasTransactions'] as bool? ?? false,
  card: json['card'] == null
      ? null
      : CardDetails.fromJson(json['card'] as Map<String, dynamic>),
  matchDigits:
      (json['matchDigits'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const <String>[],
  institution: json['institution'] as String?,
  countsAsSavings: json['countsAsSavings'] as bool? ?? false,
);

Map<String, dynamic> _$AccountToJson(_Account instance) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'type': instance.type,
  'openingBalance': instance.openingBalance,
  'balance': instance.balance,
  'color': instance.color,
  'sortOrder': instance.sortOrder,
  'archivedAt': instance.archivedAt,
  'createdAt': instance.createdAt,
  'updatedAt': instance.updatedAt,
  'hasTransactions': instance.hasTransactions,
  'card': instance.card,
  'matchDigits': instance.matchDigits,
  'institution': instance.institution,
  'countsAsSavings': instance.countsAsSavings,
};

_Category _$CategoryFromJson(Map<String, dynamic> json) => _Category(
  id: json['id'] as String,
  kind: json['kind'] as String,
  name: json['name'] as String,
  icon: json['icon'] as String? ?? 'tag',
  color: json['color'] as String? ?? 'graphite',
  sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
  archivedAt: (json['archivedAt'] as num?)?.toInt(),
  updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
  bucket: json['bucket'] as String?,
);

Map<String, dynamic> _$CategoryToJson(_Category instance) => <String, dynamic>{
  'id': instance.id,
  'kind': instance.kind,
  'name': instance.name,
  'icon': instance.icon,
  'color': instance.color,
  'sortOrder': instance.sortOrder,
  'archivedAt': instance.archivedAt,
  'updatedAt': instance.updatedAt,
  'bucket': instance.bucket,
};

_Settings _$SettingsFromJson(Map<String, dynamic> json) => _Settings(
  baseCurrency: json['baseCurrency'] as String? ?? 'INR',
  timezone: json['timezone'] as String? ?? 'Asia/Kolkata',
  weekStartsOn: (json['weekStartsOn'] as num?)?.toInt() ?? 1,
  currencyLocked: json['currencyLocked'] as bool? ?? false,
  dailyLimit: (json['dailyLimit'] as num?)?.toInt(),
  weeklyLimit: (json['weeklyLimit'] as num?)?.toInt(),
  monthlyIncome: (json['monthlyIncome'] as num?)?.toInt(),
  split: json['split'] == null
      ? null
      : SplitPercent.fromJson(json['split'] as Map<String, dynamic>),
  updatedAt: (json['updatedAt'] as num?)?.toInt(),
);

Map<String, dynamic> _$SettingsToJson(_Settings instance) => <String, dynamic>{
  'baseCurrency': instance.baseCurrency,
  'timezone': instance.timezone,
  'weekStartsOn': instance.weekStartsOn,
  'currencyLocked': instance.currencyLocked,
  'dailyLimit': instance.dailyLimit,
  'weeklyLimit': instance.weeklyLimit,
  'monthlyIncome': instance.monthlyIncome,
  'split': instance.split,
  'updatedAt': instance.updatedAt,
};

_SplitPercent _$SplitPercentFromJson(Map<String, dynamic> json) =>
    _SplitPercent(
      needs: (json['needs'] as num?)?.toInt() ?? 0,
      wants: (json['wants'] as num?)?.toInt() ?? 0,
      savings: (json['savings'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$SplitPercentToJson(_SplitPercent instance) =>
    <String, dynamic>{
      'needs': instance.needs,
      'wants': instance.wants,
      'savings': instance.savings,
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
      id: json['id'] as String,
      type: json['type'] as String,
      amount: (json['amount'] as num).toInt(),
      accountId: json['accountId'] as String,
      toAccountId: json['toAccountId'] as String?,
      categoryId: json['categoryId'] as String?,
      occurredAt: (json['occurredAt'] as num).toInt(),
      localDate: json['localDate'] as String,
      payee: json['payee'] as String?,
      note: json['note'] as String?,
      source: json['source'] as String? ?? 'manual',
      reviewStatus: json['reviewStatus'] as String?,
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$LedgerTransactionToJson(_LedgerTransaction instance) =>
    <String, dynamic>{
      'id': instance.id,
      'type': instance.type,
      'amount': instance.amount,
      'accountId': instance.accountId,
      'toAccountId': instance.toAccountId,
      'categoryId': instance.categoryId,
      'occurredAt': instance.occurredAt,
      'localDate': instance.localDate,
      'payee': instance.payee,
      'note': instance.note,
      'source': instance.source,
      'reviewStatus': instance.reviewStatus,
      'createdAt': instance.createdAt,
      'updatedAt': instance.updatedAt,
    };

_TransactionPage _$TransactionPageFromJson(Map<String, dynamic> json) =>
    _TransactionPage(
      items:
          (json['items'] as List<dynamic>?)
              ?.map(
                (e) => LedgerTransaction.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const <LedgerTransaction>[],
      nextCursor: json['nextCursor'] as String?,
    );

Map<String, dynamic> _$TransactionPageToJson(_TransactionPage instance) =>
    <String, dynamic>{
      'items': instance.items,
      'nextCursor': instance.nextCursor,
    };
