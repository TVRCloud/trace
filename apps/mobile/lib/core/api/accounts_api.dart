import 'api_error.dart';
import 'models.dart';
import 'review_api.dart';
import 'uuid.dart';

/// The account types Trace knows, in the order the picker shows them.
const accountTypes = [
  'bank',
  'cash',
  'wallet',
  'savings',
  'investment',
  'credit_card',
];

String accountTypeLabel(String type) => switch (type) {
  'bank' => 'Bank account',
  'cash' => 'Cash',
  'wallet' => 'Wallet',
  'savings' => 'Savings',
  'investment' => 'Investment',
  'credit_card' => 'Credit card',
  _ => 'Account',
};

const cardNetworks = [
  'visa',
  'mastercard',
  'amex',
  'rupay',
  'discover',
  'diners',
];

String cardNetworkLabel(String network) => switch (network) {
  'visa' => 'Visa',
  'mastercard' => 'Mastercard',
  'amex' => 'American Express',
  'rupay' => 'RuPay',
  'discover' => 'Discover',
  'diners' => 'Diners Club',
  _ => network,
};

/// The colour keys an account or category can wear (Trace `ACCOUNT_COLORS`).
const accountColorKeys = [
  'blue',
  'green',
  'indigo',
  'teal',
  'amber',
  'red',
  'purple',
  'pink',
  'graphite',
  'yellow',
];

/// The eight swatches the account form offers.
const accountSwatchKeys = [
  'blue',
  'green',
  'indigo',
  'teal',
  'amber',
  'red',
  'purple',
  'pink',
];

/// Card details as the API takes them: every key present, null for what is not set (the API replaces the whole
/// object on an edit).
Map<String, Object?> cardToJson(CardDetails c) => {
  'network': c.network,
  'nameOnCard': c.nameOnCard,
  'lastFour': c.lastFour,
  'creditLimit': c.creditLimit,
  'billDay': c.billDay,
  'dueDay': c.dueDay,
  'shareLimitWith': c.shareLimitWith,
  // One bill only means something on a shared limit.
  'billTogether': c.shareLimitWith != null && c.billTogether,
};

/// Accounts calls (`/api/accounts`, ADR 0024): list (archived included), add, edit, archive and restore, delete
/// an account no transaction uses, reorder, and the net worth trend. Creates carry an id made by the app, so a
/// retry with the same id returns the same account; the caller passes one per user action.
class AccountsApi {
  AccountsApi(this._api);
  final ReviewApi _api;

  /// GET /api/accounts: every account in the person's order, archived ones included.
  Future<List<Account>> list() async {
    final data = _api.asMap(await _api.request('GET', '/api/accounts'));
    final accounts = data['accounts'];
    if (accounts is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return [
      for (final a in accounts)
        if (a is Map) Account.fromJson(Map<String, dynamic>.from(a)),
    ];
  }

  /// POST /api/accounts. [openingBalance] is paise; afterwards the balance moves through transactions.
  Future<Account> create({
    required String name,
    required String type,
    int openingBalance = 0,
    String? color,
    CardDetails? card,
    List<String> matchDigits = const [],
    String? institution,
    bool? countsAsSavings,
    String? id,
  }) async {
    final data = await _api.request(
      'POST',
      '/api/accounts',
      body: <String, Object?>{
        'id': id ?? newUuidV7(),
        'name': name,
        'type': type,
        'openingBalance': openingBalance,
        'color': color,
        'card': card == null ? null : cardToJson(card),
        'matchDigits': matchDigits,
        'institution': institution,
        // ADR 0036: left out (the server's default) unless the form shows the switch.
        'countsAsSavings': ?countsAsSavings,
      },
    );
    return _one(data);
  }

  /// PATCH /api/accounts/{id} with only what changed (name, openingBalance, color, card, matchDigits, institution, archived).
  /// [baseUpdatedAt]: the account's `updatedAt` when the edit was opened (409 `CONFLICT` with `current` when it
  /// changed on another device since; ADR 0032).
  Future<Account> update(String id, Map<String, Object?> changes, {int? baseUpdatedAt}) async {
    final data = await _api.request(
      'PATCH',
      '/api/accounts/$id',
      body: changes,
      headers: ReviewApi.baseHeaders(baseUpdatedAt),
    );
    return _one(data);
  }

  /// PATCH `archived: true`: the history stays.
  Future<Account> archive(String id) => update(id, {'archived': true});

  /// PATCH `archived: false`.
  Future<Account> restore(String id) => update(id, {'archived': false});

  /// DELETE /api/accounts/{id}: only for an account no transaction uses (409 IN_USE otherwise).
  Future<void> delete(String id) async {
    await _api.request('DELETE', '/api/accounts/$id');
  }

  /// PUT /api/accounts/order: the ids in the order to keep.
  Future<void> reorder(List<String> ids) async {
    await _api.request('PUT', '/api/accounts/order', body: {'ids': ids});
  }

  /// GET /api/accounts/net-worth?from=YYYY-MM-DD: the days with a change, oldest first, and the first day with
  /// any transaction.
  Future<NetWorthDeltas> netWorth({String? from}) async {
    final path = from == null
        ? '/api/accounts/net-worth'
        : '/api/accounts/net-worth?from=$from';
    final m = _api.asMap(await _api.request('GET', path));
    final deltas = m['deltas'];
    return NetWorthDeltas(
      deltas: [
        if (deltas is List)
          for (final d in deltas)
            if (d is Map && d['date'] is String && d['delta'] is num)
              (date: d['date'] as String, delta: (d['delta'] as num).toInt()),
      ],
      firstDate: m['firstDate'] as String?,
    );
  }

  Account _one(Object? data) {
    if (data is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return Account.fromJson(Map<String, dynamic>.from(data));
  }
}

/// Days with a net worth change (paise, signed) and the first day with any transaction.
class NetWorthDeltas {
  const NetWorthDeltas({required this.deltas, this.firstDate});
  final List<({String date, int delta})> deltas;
  final String? firstDate;
}
