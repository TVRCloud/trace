import 'api_error.dart';
import 'idempotency.dart';
import 'review_api.dart';

/// The account types the server knows, in the order the picker shows them.
const accountTypes = ['bank', 'cash', 'wallet', 'savings', 'investment', 'credit_card'];

String accountTypeLabel(String type) => switch (type) {
  'bank' => 'Bank account',
  'cash' => 'Cash',
  'wallet' => 'Wallet',
  'savings' => 'Savings',
  'investment' => 'Investment',
  'credit_card' => 'Credit card',
  _ => 'Account',
};

const cardNetworks = ['visa', 'mastercard', 'amex', 'rupay', 'discover', 'diners'];

String cardNetworkLabel(String network) => switch (network) {
  'visa' => 'Visa',
  'mastercard' => 'Mastercard',
  'amex' => 'American Express',
  'rupay' => 'RuPay',
  'discover' => 'Discover',
  'diners' => 'Diners Club',
  _ => network,
};

/// What the server keeps about a credit card (`creditMeta`). Amounts are paise.
/// The server replaces the whole object on update, so an edit sends every
/// field that was loaded, including ones this app has no field for.
class CardDetails {
  const CardDetails({
    this.creditLimit,
    this.billingCycleDay,
    this.paymentDueDay,
    this.apr,
    this.network,
    this.lastFourDigits,
    this.cardholderName,
    this.minPaymentPct,
  });

  final int? creditLimit;
  final int? billingCycleDay;
  final int? paymentDueDay;
  final num? apr;
  final String? network;
  final String? lastFourDigits;
  final String? cardholderName;
  final num? minPaymentPct;

  factory CardDetails.fromJson(Map<String, dynamic> j) {
    int? i(Object? v) => v is num ? v.toInt() : null;
    String? s(Object? v) => v is String && v.isNotEmpty ? v : null;
    return CardDetails(
      creditLimit: i(j['creditLimit']),
      billingCycleDay: i(j['billingCycleDay']),
      paymentDueDay: i(j['paymentDueDay']),
      apr: j['apr'] is num ? j['apr'] as num : null,
      network: s(j['network']),
      lastFourDigits: s(j['lastFourDigits']),
      cardholderName: s(j['cardholderName']),
      minPaymentPct: j['minPaymentPct'] is num ? j['minPaymentPct'] as num : null,
    );
  }

  Map<String, Object> toJson() => {
    'creditLimit': ?creditLimit,
    'billingCycleDay': ?billingCycleDay,
    'paymentDueDay': ?paymentDueDay,
    'apr': ?apr,
    'network': ?network,
    'lastFourDigits': ?lastFourDigits,
    'cardholderName': ?cardholderName,
    'minPaymentPct': ?minPaymentPct,
  };

  @override
  bool operator ==(Object other) => other is CardDetails && _same(toJson(), other.toJson());

  @override
  int get hashCode => Object.hashAll(toJson().entries.map((e) => Object.hash(e.key, e.value)));

  static bool _same(Map<String, Object> a, Map<String, Object> b) =>
      a.length == b.length && a.entries.every((e) => b[e.key] == e.value);
}

/// An account as the manager shows it. [cardKnown] and [smsKnown] say whether
/// the server sent the card details and SMS digits at all: an older server
/// leaves them out, and then the app must not write them back (it would wipe
/// what it could not see).
class ManagedAccount {
  const ManagedAccount({
    required this.id,
    required this.name,
    required this.type,
    required this.balance,
    this.currency = 'INR',
    this.color,
    this.icon,
    this.isArchived = false,
    this.card,
    this.smsLastFour = const [],
    this.cardKnown = false,
    this.smsKnown = false,
  });

  final String id;
  final String name;
  final String type;
  final int balance;
  final String currency;
  final String? color;
  final String? icon;
  final bool isArchived;
  final CardDetails? card;
  final List<String> smsLastFour;
  final bool cardKnown;
  final bool smsKnown;

  bool get isCredit => type == 'credit_card';

  factory ManagedAccount.fromJson(Map<String, dynamic> j) {
    final meta = j['creditMeta'];
    final sms = j['smsLastFour'];
    return ManagedAccount(
      id: j['_id']?.toString() ?? '',
      name: j['name']?.toString() ?? '',
      type: j['type']?.toString() ?? 'bank',
      balance: (j['balance'] as num?)?.toInt() ?? 0,
      currency: j['currency']?.toString() ?? 'INR',
      color: j['color'] is String && (j['color'] as String).isNotEmpty ? j['color'] as String : null,
      icon: j['icon'] is String && (j['icon'] as String).isNotEmpty ? j['icon'] as String : null,
      isArchived: j['isArchived'] == true,
      card: meta is Map<String, dynamic> ? CardDetails.fromJson(meta) : null,
      smsLastFour: [if (sms is List) for (final d in sms) d.toString()],
      cardKnown: j.containsKey('creditMeta'),
      smsKnown: j.containsKey('smsLastFour'),
    );
  }
}

/// Accounts calls: list (with archived ones), add, edit, archive and restore.
/// Writes send an Idempotency-Key; the caller passes one per user action so a
/// retry is applied once.
class AccountsApi {
  AccountsApi(this._api);
  final ReviewApi _api;

  /// GET /api/integrations/accounts. `includeArchived` is ignored by a server
  /// that does not know it, which then simply returns the active accounts.
  Future<List<ManagedAccount>> list() async {
    final data = await _api.request('GET', '/api/integrations/accounts?includeArchived=1');
    if (data is! List) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    return [
      for (final a in data)
        if (a is Map<String, dynamic>) ManagedAccount.fromJson(a),
    ];
  }

  /// POST /api/integrations/accounts. [openingBalance] is paise and only counts
  /// now: afterwards the balance moves through transactions.
  Future<ManagedAccount> create({
    required String name,
    required String type,
    int openingBalance = 0,
    String? color,
    CardDetails? card,
    List<String> smsLastFour = const [],
    String? idempotencyKey,
  }) async {
    final data = await _api.request(
      'POST',
      '/api/integrations/accounts',
      body: <String, Object>{
        'name': name,
        'type': type,
        'balance': openingBalance,
        'color': ?color,
        if (card != null && card.toJson().isNotEmpty) 'creditMeta': card.toJson(),
        if (smsLastFour.isNotEmpty) 'smsLastFour': smsLastFour,
      },
      idempotencyKey: idempotencyKey ?? newIdempotencyKey(),
    );
    return _one(data);
  }

  /// PATCH /api/integrations/accounts/{id} with only what changed. The balance
  /// is never part of an edit.
  Future<ManagedAccount> update(String id, Map<String, Object> changes, {String? idempotencyKey}) async {
    final data = await _api.request(
      'PATCH',
      '/api/integrations/accounts/$id',
      body: changes,
      idempotencyKey: idempotencyKey ?? newIdempotencyKey(),
    );
    return _one(data);
  }

  /// DELETE /api/integrations/accounts/{id}: archives, nothing is lost.
  Future<void> archive(String id, {String? idempotencyKey}) async {
    await _api.request('DELETE', '/api/integrations/accounts/$id', idempotencyKey: idempotencyKey ?? newIdempotencyKey());
  }

  /// PATCH `isArchived: false`.
  Future<ManagedAccount> restore(String id, {String? idempotencyKey}) =>
      update(id, {'isArchived': false}, idempotencyKey: idempotencyKey);

  ManagedAccount _one(Object? data) {
    if (data is! Map<String, dynamic>) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    return ManagedAccount.fromJson(data);
  }
}
