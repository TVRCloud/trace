// Wire models for Trace's Review inbox (ADR 0025): GET /api/review and /api/review/counts. Plain Dart, no generated
// code. Amounts are integer paise; timestamps Unix ms; ids UUIDv7.
import 'api_error.dart';

/// Why a captured message waits in "Needs an account" (`CAPTURE_REASONS` in packages/shared).
const captureReasonText = <String, String>{
  'low_confidence': 'Not sure this was read right',
  'no_matching_account': 'No account matches these digits',
  'card_payment': 'A card bill payment: check which card',
  'foreign_currency': 'Paid in another currency',
  'not_money': "Couldn't find an amount",
};

/// The sentence for a capture reason (a calm fallback for a word a newer server adds).
String captureReasonCopy(String? reason) => captureReasonText[reason] ?? "We couldn't place this message";

int? _int(Object? v) => v is num ? v.toInt() : null;
String? _str(Object? v) => v is String && v.isNotEmpty ? v : null;

Map<String, dynamic> _map(Object? v) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return v.cast<String, dynamic>();
  throw const ApiException(code: 'BAD_RESPONSE', message: '');
}

/// A captured bank message as Review shows it (the raw text never leaves the phone, so there is none here).
class InboxCapture {
  const InboxCapture({
    required this.id,
    required this.channel,
    required this.receivedAt,
    required this.localDate,
    this.sender,
    this.packageName,
    this.type,
    this.amount,
    this.currency,
    this.last4,
    this.merchant,
    this.bankName,
    this.reason,
    this.accountId,
    this.transactionId,
    this.suggestedToAccountId,
  });

  factory InboxCapture.fromJson(Object? json) {
    final m = _map(json);
    final id = m['id'];
    final received = _int(m['receivedAt']);
    if (id is! String || received == null) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    return InboxCapture(
      id: id,
      channel: _str(m['channel']) ?? 'sms',
      receivedAt: DateTime.fromMillisecondsSinceEpoch(received),
      localDate: _str(m['localDate']) ?? '',
      sender: _str(m['sender']),
      packageName: _str(m['packageName']),
      type: _str(m['type']),
      amount: _int(m['amount']),
      currency: _str(m['currency']),
      last4: _str(m['last4']),
      merchant: _str(m['merchant']),
      bankName: _str(m['bankName']),
      reason: _str(m['reason']),
      accountId: _str(m['accountId']),
      transactionId: _str(m['transactionId']),
      // Optional: an older server leaves it out.
      suggestedToAccountId: _str(m['suggestedToAccountId']),
    );
  }

  final String id;

  /// sms | notification
  final String channel;
  final DateTime receivedAt;

  /// The person's day when it was received (YYYY-MM-DD).
  final String localDate;
  final String? sender;
  final String? packageName;

  /// income | expense, null when the message had no clear direction.
  final String? type;

  /// Minor units of [currency]; null when no amount was found.
  final int? amount;
  final String? currency;
  final String? last4;
  final String? merchant;
  final String? bankName;
  final String? reason;

  /// The account the digits point at, when there is exactly one.
  final String? accountId;
  final String? transactionId;

  /// For a card bill payment (reason `card_payment`): the one live credit card whose digits match the message, to
  /// preselect as the card the bill paid. Null when none or several match.
  final String? suggestedToAccountId;
}

/// A captured payment waiting for a look: the transaction Trace made, with the message it came from.
class InboxItem {
  const InboxItem({
    required this.id,
    required this.type,
    required this.amount,
    required this.accountId,
    required this.occurredAt,
    required this.localDate,
    required this.source,
    this.categoryId,
    this.payee,
    this.note,
    this.capture,
  });

  factory InboxItem.fromJson(Object? json) {
    final m = _map(json);
    final id = m['id'];
    final amount = _int(m['amount']);
    final accountId = m['accountId'];
    final at = _int(m['occurredAt']);
    if (id is! String || amount == null || accountId is! String || at == null) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final cap = m['capture'];
    return InboxItem(
      id: id,
      type: _str(m['type']) ?? 'expense',
      amount: amount,
      accountId: accountId,
      categoryId: _str(m['categoryId']),
      occurredAt: DateTime.fromMillisecondsSinceEpoch(at),
      localDate: _str(m['localDate']) ?? '',
      payee: _str(m['payee']),
      note: _str(m['note']),
      source: _str(m['source']) ?? 'sms',
      capture: cap is Map ? InboxCapture.fromJson(cap) : null,
    );
  }

  final String id;

  /// income | expense
  final String type;
  final int amount;
  final String accountId;
  final String? categoryId;
  final DateTime occurredAt;
  final String localDate;
  final String? payee;
  final String? note;

  /// sms | notification
  final String source;
  final InboxCapture? capture;

  /// The merchant text, empty when there is none.
  String get title => (payee ?? '').trim();
}

/// What waits in Review: the badge numbers.
class InboxCounts {
  const InboxCounts({this.needsReview = 0, this.couldntMatch = 0});

  factory InboxCounts.fromJson(Object? json) {
    final m = _map(json);
    return InboxCounts(needsReview: _int(m['needsReview']) ?? 0, couldntMatch: _int(m['couldntMatch']) ?? 0);
  }

  final int needsReview;
  final int couldntMatch;
  int get total => needsReview + couldntMatch;
}

/// `GET /api/review`.
class Inbox {
  const Inbox({this.needsReview = const [], this.couldntMatch = const []});

  factory Inbox.fromJson(Object? json) {
    final m = _map(json);
    final a = m['needsReview'];
    final b = m['couldntMatch'];
    return Inbox(
      needsReview: [
        if (a is List)
          for (final e in a) InboxItem.fromJson(e),
      ],
      couldntMatch: [
        if (b is List)
          for (final e in b) InboxCapture.fromJson(e),
      ],
    );
  }

  final List<InboxItem> needsReview;
  final List<InboxCapture> couldntMatch;

  InboxCounts get counts => InboxCounts(needsReview: needsReview.length, couldntMatch: couldntMatch.length);
}
