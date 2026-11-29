import 'api_error.dart';
import 'budgets_api.dart' show Budget;
import 'goals_api.dart' show ApiCall;

// The answers are exactly the server's (docs/api-contracts.md, Household sharing). A field the app needs that is
// missing or of the wrong type is a BAD_RESPONSE, never a guess.

ApiException _bad() => const ApiException(code: 'BAD_RESPONSE', message: '');

Map<String, dynamic> _map(Object? data) {
  if (data is Map<String, dynamic>) return data;
  if (data is Map) return data.cast<String, dynamic>();
  throw _bad();
}

List<dynamic> _list(Object? data) {
  if (data is List) return data;
  throw _bad();
}

String _string(Map<String, dynamic> j, String key) {
  final v = j[key];
  if (v is String && v.isNotEmpty) return v;
  throw _bad();
}

/// A string that may be null or absent.
String? _optString(Object? v) => v is String && v.isNotEmpty ? v : null;

int _int(Map<String, dynamic> j, String key) {
  final v = j[key];
  if (v is num) return v.toInt();
  throw _bad();
}

bool _bool(Map<String, dynamic> j, String key) {
  final v = j[key];
  if (v is bool) return v;
  throw _bad();
}

/// What a member may do with the shared accounts. A viewer only looks; an editor can also add income and expenses.
enum ShareRole {
  viewer,
  editor;

  String get wire => name;

  /// The server's `role`: `viewer` or `editor`, nothing else.
  static ShareRole of(Object? raw) => switch (raw) {
    'editor' => ShareRole.editor,
    'viewer' => ShareRole.viewer,
    _ => throw _bad(),
  };
}

/// `expired` is an invite past its 7 days that nobody accepted: the owner can still make a new code for it.
enum ShareStatus { pending, active, expired }

/// A person as the server names them: the owner of a share you received (`id`, and a `name` once known) or the
/// member of one you own (`email`, and a `name` only after they accept).
class SharePerson {
  const SharePerson({this.id, this.email, this.name});
  final String? id;
  final String? email;
  final String? name;

  /// The name when there is one, then the email, then a plain word.
  String get label => name ?? email ?? 'Household';
}

/// One share from `GET /api/integrations/shares`. The owned view (`member`, `accountIds`) and the received view
/// (`owner`, `accountCount`, `accountIds` empty until active) differ, so each has its own parser.
class HouseholdShare {
  const HouseholdShare({
    required this.id,
    required this.status,
    required this.role,
    required this.includeBudgets,
    required this.owner,
    required this.member,
    required this.accountIds,
    required this.accountCount,
  });
  final String id;
  final ShareStatus status;
  final ShareRole role;
  final bool includeBudgets;

  /// Who shares with you (a received share); empty for one you own.
  final SharePerson owner;

  /// Who you share with (an owned share); empty for a received one.
  final SharePerson member;
  final List<String> accountIds;
  final int accountCount;

  bool get pending => status == ShareStatus.pending;

  /// An invite nobody has accepted yet, in time or not: it can be given a new code.
  bool get needsCode => status != ShareStatus.active;

  static ShareStatus _status(Map<String, dynamic> j, {required bool owned}) =>
      switch (j['status']) {
        'pending' => ShareStatus.pending,
        'active' => ShareStatus.active,
        'expired' when owned => ShareStatus.expired,
        _ => throw _bad(),
      };

  static List<String> _ids(Object? v) {
    if (v is! List) throw _bad();
    return [
      for (final e in v)
        if (e is String) e else throw _bad(),
    ];
  }

  /// A share you own: `{id, status, role, includeBudgets, accountIds, member {email, name}, ...}`.
  factory HouseholdShare.owned(Object? json) {
    final j = _map(json);
    final member = _map(j['member']);
    final ids = _ids(j['accountIds']);
    return HouseholdShare(
      id: _string(j, 'id'),
      status: _status(j, owned: true),
      role: ShareRole.of(j['role']),
      includeBudgets: _bool(j, 'includeBudgets'),
      owner: const SharePerson(),
      member: SharePerson(
        email: _string(member, 'email'),
        name: _optString(member['name']),
      ),
      accountIds: ids,
      accountCount: ids.length,
    );
  }

  /// A share you received: `{id, status, role, includeBudgets, owner {id, name}, accountCount, accountIds, ...}`.
  factory HouseholdShare.received(Object? json) {
    final j = _map(json);
    final owner = _map(j['owner']);
    return HouseholdShare(
      id: _string(j, 'id'),
      status: _status(j, owned: false),
      role: ShareRole.of(j['role']),
      includeBudgets: _bool(j, 'includeBudgets'),
      owner: SharePerson(
        id: _string(owner, 'id'),
        name: _optString(owner['name']),
      ),
      member: const SharePerson(),
      accountIds: _ids(j['accountIds']),
      accountCount: _int(j, 'accountCount'),
    );
  }
}

/// `GET /shares`: what you share with others and what others share with you.
class SharesResult {
  const SharesResult({required this.owned, required this.received});
  final List<HouseholdShare> owned;
  final List<HouseholdShare> received;

  List<HouseholdShare> get invites => [
    for (final s in received)
      if (s.pending) s,
  ];
  List<HouseholdShare> get households => [
    for (final s in received)
      if (!s.pending) s,
  ];
  bool get isEmpty => owned.isEmpty && received.isEmpty;

  factory SharesResult.fromJson(Object? json) {
    final j = _map(json);
    return SharesResult(
      owned: [for (final e in _list(j['owned'])) HouseholdShare.owned(e)],
      received: [
        for (final e in _list(j['received'])) HouseholdShare.received(e),
      ],
    );
  }
}

/// The answer to creating a share: the share and, only in the first answer, the one-time invite code. A replay of the
/// same request (a retry with the same key) answers without it.
class IssuedShare {
  const IssuedShare({required this.share, this.code});
  final HouseholdShare share;
  final String? code;

  factory IssuedShare.fromJson(Object? json) {
    final j = _map(json);
    return IssuedShare(
      share: HouseholdShare.owned(j['share']),
      code: _optString(j['code']),
    );
  }
}

/// An account as a member sees it: amounts in the owner's currency.
class SharedAccount {
  const SharedAccount({
    required this.id,
    required this.name,
    required this.type,
    required this.balance,
    this.color,
    this.icon,
  });
  final String id;
  final String name;
  final String type;
  final int balance;
  final String? color;
  final String? icon;

  factory SharedAccount.fromJson(Object? json) {
    final j = _map(json);
    return SharedAccount(
      id: _string(j, 'id'),
      name: _string(j, 'name'),
      type: _string(j, 'type'),
      // The server reads accounts as stored: a document with no balance sends none. That is zero here, not an error.
      balance: j['balance'] == null ? 0 : _int(j, 'balance'),
      color: _optString(j['color']),
      icon: _optString(j['icon']),
    );
  }
}

/// `GET /shared/{ownerId}/accounts`.
class SharedAccounts {
  const SharedAccounts({
    required this.owner,
    required this.role,
    required this.includeBudgets,
    required this.currency,
    required this.accounts,
  });
  final SharePerson owner;
  final ShareRole role;
  final bool includeBudgets;

  /// The owner's currency: every amount in this share is in it, in minor units.
  final String currency;
  final List<SharedAccount> accounts;

  bool get canAdd => role == ShareRole.editor;

  /// The shared account's name for an id, or null for an id that is not shared (it never is named).
  String? nameOf(String? id) {
    if (id == null) return null;
    for (final a in accounts) {
      if (a.id == id) return a.name;
    }
    return null;
  }

  factory SharedAccounts.fromJson(Object? json) {
    final j = _map(json);
    final owner = _map(j['owner']);
    return SharedAccounts(
      owner: SharePerson(
        id: _string(owner, 'id'),
        name: _optString(owner['name']),
      ),
      role: ShareRole.of(j['role']),
      includeBudgets: _bool(j, 'includeBudgets'),
      currency: _string(j, 'currency'),
      accounts: [
        for (final e in _list(j['accounts'])) SharedAccount.fromJson(e),
      ],
    );
  }
}

/// One row of a shared ledger. [account] and [transferTo] are account ids (null for the side of a transfer that is
/// not shared; look names up with [SharedAccounts.nameOf]). [addedBy] is who recorded it, when known. There is no
/// note on a shared row.
class SharedTransaction {
  const SharedTransaction({
    required this.id,
    required this.type,
    required this.amount,
    required this.category,
    required this.date,
    this.account,
    this.transferTo,
    this.subcategory,
    this.description,
    this.addedBy,
  });
  final String id;
  final String? account;
  final String? transferTo;
  final String type;
  final int amount;
  final String category;
  final String? subcategory;
  final String? description;
  final String? addedBy;
  final DateTime date;

  bool get isTransfer => type == 'transfer';
  bool get isIncome => type == 'income';

  factory SharedTransaction.fromJson(Object? json) {
    final j = _map(json);
    final date = DateTime.tryParse(_string(j, 'date'));
    if (date == null) throw _bad();
    final by = j['addedBy'];
    return SharedTransaction(
      id: _string(j, 'id'),
      account: _optString(j['account']),
      transferTo: _optString(j['transferTo']),
      type: _string(j, 'type'),
      amount: _int(j, 'amount'),
      category: _string(j, 'category'),
      subcategory: _optString(j['subcategory']),
      description: _optString(j['description']),
      addedBy: by == null ? null : _optString(_map(by)['name']),
      date: date.toLocal(),
    );
  }
}

/// One page of `GET /shared/{ownerId}/transactions`: `{currency, data, total, skip, limit}`.
class SharedPage {
  const SharedPage({required this.rows, required this.total});
  final List<SharedTransaction> rows;

  /// Every row the member may see, not only this page.
  final int total;

  factory SharedPage.fromJson(Object? json) {
    final j = _map(json);
    return SharedPage(
      rows: [for (final e in _list(j['data'])) SharedTransaction.fromJson(e)],
      total: _int(j, 'total'),
    );
  }
}

/// `GET /shared/{ownerId}/summary`: `{owner, currency, accountCount, balance, month {year, month, income, expense}}`.
class SharedSummary {
  const SharedSummary({
    required this.balance,
    required this.income,
    required this.expense,
  });
  final int balance;
  final int income;
  final int expense;

  factory SharedSummary.fromJson(Object? json) {
    final j = _map(json);
    final month = _map(j['month']);
    return SharedSummary(
      balance: _int(j, 'balance'),
      income: _int(month, 'income'),
      expense: _int(month, 'expense'),
    );
  }
}

/// Budgets, accounts and ledger a member can see, plus the one write an editor has. Server routes under
/// `/api/integrations`: `shares` (GET, POST), `shares/{id}` (PATCH, DELETE), `shares/{id}/code`, `/accept`, `/decline`
/// (POST) and `shared/{ownerId}/accounts|transactions|budgets|summary` (GET), `shared/{ownerId}/transactions` (POST,
/// editors). An older server answers a plain 404, which callers show as "update the server". Every write carries an
/// Idempotency-Key.
class HouseholdApi {
  HouseholdApi(this._call);
  final ApiCall _call;

  static const _shares = '/api/integrations/shares';
  static const _shared = '/api/integrations/shared';

  Future<SharesResult> shares() async =>
      SharesResult.fromJson(await _call('GET', _shares));

  /// Invite [email] to see [accountIds]. The code in the answer is shown once: a retry with the same key replays
  /// the share without it.
  Future<IssuedShare> invite({
    required String email,
    required List<String> accountIds,
    ShareRole role = ShareRole.viewer,
    bool includeBudgets = false,
    required String idempotencyKey,
  }) async => IssuedShare.fromJson(
    await _call(
      'POST',
      _shares,
      body: {
        'email': email,
        'accountIds': accountIds,
        'role': role.wire,
        'includeBudgets': includeBudgets,
      },
      idempotencyKey: idempotencyKey,
    ),
  );

  /// A new code for a pending invite; the old one stops working. Owner only. The answer is `{share, code}`, and a
  /// retry with the same key replays it without the code (null here).
  Future<String?> newCode(
    String shareId, {
    required String idempotencyKey,
  }) async {
    final j = _map(
      await _call(
        'POST',
        '$_shares/$shareId/code',
        body: const <String, Object>{},
        idempotencyKey: idempotencyKey,
      ),
    );
    return _optString(j['code']);
  }

  /// Joins with the code. The answer carries the share (a replay only its id), so none is read: the list reloads.
  Future<void> accept(
    String shareId,
    String code, {
    required String idempotencyKey,
  }) async {
    await _call(
      'POST',
      '$_shares/$shareId/accept',
      body: {'code': code},
      idempotencyKey: idempotencyKey,
    );
  }

  Future<void> decline(String shareId, {required String idempotencyKey}) async {
    await _call(
      'POST',
      '$_shares/$shareId/decline',
      body: const <String, Object>{},
      idempotencyKey: idempotencyKey,
    );
  }

  Future<HouseholdShare> update(
    String shareId, {
    required List<String> accountIds,
    required ShareRole role,
    required bool includeBudgets,
    required String idempotencyKey,
  }) async {
    final j = _map(
      await _call(
        'PATCH',
        '$_shares/$shareId',
        body: {
          'accountIds': accountIds,
          'role': role.wire,
          'includeBudgets': includeBudgets,
        },
        idempotencyKey: idempotencyKey,
      ),
    );
    return HouseholdShare.owned(j['share']);
  }

  /// The owner stops sharing, or a member leaves. The answer is `{id, status: "revoked"}`.
  Future<void> remove(String shareId, {required String idempotencyKey}) async {
    await _call('DELETE', '$_shares/$shareId', idempotencyKey: idempotencyKey);
  }

  Future<SharedAccounts> accounts(String ownerId) async =>
      SharedAccounts.fromJson(await _call('GET', '$_shared/$ownerId/accounts'));

  Future<SharedSummary> summary(String ownerId) async =>
      SharedSummary.fromJson(await _call('GET', '$_shared/$ownerId/summary'));

  /// Newest first. [skip] counts rows already loaded; the server caps it at 10000 and [limit] at 50.
  Future<SharedPage> transactions(
    String ownerId, {
    int skip = 0,
    int limit = 50,
    String? accountId,
  }) async {
    final q = <String, String>{
      'skip': '$skip',
      'limit': '$limit',
      'accountId': ?accountId,
    };
    final path =
        '$_shared/$ownerId/transactions?${q.entries.map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}').join('&')}';
    return SharedPage.fromJson(await _call('GET', path));
  }

  /// Budgets of the month, `{currency, month, year, budgets}`; a 404 `NOT_FOUND` when the share does not include them.
  Future<List<Budget>> budgets(
    String ownerId, {
    required int month,
    required int year,
  }) async {
    final j = _map(
      await _call('GET', '$_shared/$ownerId/budgets?month=$month&year=$year'),
    );
    final answeredMonth = _int(j, 'month');
    final answeredYear = _int(j, 'year');
    return [
      for (final e in _list(j['budgets']))
        () {
          final b = _map(e);
          return Budget(
            id: _string(b, 'id'),
            category: _string(b, 'category'),
            month: answeredMonth,
            year: answeredYear,
            limitAmount: _int(b, 'limitAmount'),
            // The server sends no alert threshold for a shared budget: "near" starts at the limit itself.
            alertAt: 100,
            rollover: _bool(b, 'rollover'),
            isActive: _bool(b, 'isActive'),
            spent: _int(b, 'spent'),
            effectiveLimit: _int(b, 'effectiveLimit'),
          );
        }(),
    ];
  }

  /// An editor adds income or an expense to one shared account. Editors cannot edit, delete, tag, split, transfer or
  /// use another currency, so there is nothing else to send. The answer is `{transaction}`; the id is returned.
  Future<String> addTransaction(
    String ownerId, {
    required String accountId,
    required String type,
    required int amount,
    required String category,
    String? description,
    String? note,
    required DateTime date,
    required String idempotencyKey,
  }) async {
    final j = _map(
      await _call(
        'POST',
        '$_shared/$ownerId/transactions',
        body: {
          'accountId': accountId,
          'type': type,
          'amount': amount,
          'category': category,
          'description': ?description,
          'note': ?note,
          'date': date.toUtc().toIso8601String(),
        },
        idempotencyKey: idempotencyKey,
      ),
    );
    return _string(_map(j['transaction']), 'id');
  }
}
