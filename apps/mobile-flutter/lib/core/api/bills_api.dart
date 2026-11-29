import 'api_error.dart';
import 'review_api.dart';

/// What a bill is, as the server names it.
enum BillKind {
  recurring,
  card,
  loan;

  static BillKind parse(Object? v) => switch (v) {
    'card' => card,
    'loan' => loan,
    _ => recurring,
  };
}

/// Where a bill stands against today.
enum BillStatus {
  upcoming,
  dueToday,
  overdue;

  static BillStatus parse(Object? v) => switch (v) {
    'overdue' => overdue,
    'due_today' => dueToday,
    _ => upcoming,
  };
}

int _int(Object? v, [int fallback = 0]) => v is num ? v.toInt() : fallback;

/// One bill from `GET /api/integrations/bills`: a recurring payment, a credit
/// card statement or a loan the person owes, with its due date.
class Bill {
  const Bill({
    required this.id,
    required this.kind,
    required this.title,
    required this.amount,
    required this.dueDate,
    required this.daysUntil,
    required this.status,
    required this.canMarkPaid,
    this.accountId,
    this.recurringId,
    this.loanId,
  });

  /// `recurring:<installmentId>`, `loan:<loanId>` or `card:<accountId>:<date>`.
  final String id;
  final BillKind kind;
  final String title;

  /// Paise.
  final int amount;
  final DateTime dueDate;

  /// Whole days from today in the person's time zone; negative once overdue.
  final int daysUntil;
  final BillStatus status;

  /// Card statements cannot be marked paid here: that is done by recording
  /// the payment on the card.
  final bool canMarkPaid;
  final String? accountId;
  final String? recurringId;
  final String? loanId;

  bool get overdue => daysUntil < 0;

  /// For a recurring bill, the installment this bill is (`recurring:<id>`).
  String? get installmentId =>
      kind == BillKind.recurring && id.startsWith('recurring:')
      ? id.substring('recurring:'.length)
      : null;

  factory Bill.fromJson(Object? json) {
    if (json is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final due = DateTime.tryParse('${json['dueDate']}');
    final id = json['id'];
    if (id is! String || due == null) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final days = json['daysUntil'];
    final local = due.toLocal();
    return Bill(
      id: id,
      kind: BillKind.parse(json['kind']),
      title: '${json['title'] ?? ''}'.trim().isEmpty
          ? 'Bill'
          : '${json['title']}',
      amount: _int(json['amount']),
      dueDate: local,
      daysUntil: days is num
          ? days.toInt()
          : DateTime(
              local.year,
              local.month,
              local.day,
            ).difference(DateTime.now()).inDays,
      status: BillStatus.parse(json['status']),
      canMarkPaid: json['canMarkPaid'] == true,
      accountId: json['accountId'] as String?,
      recurringId: json['recurringId'] as String?,
      loanId: json['loanId'] as String?,
    );
  }
}

/// The person's reminder settings: off until they turn them on.
class BillSettings {
  const BillSettings({this.enabled = false, this.leadDays = 3});
  final bool enabled;

  /// How many days before the due date the reminder arrives (1 to 14).
  final int leadDays;

  static const minLead = 1;
  static const maxLead = 14;

  factory BillSettings.fromJson(Object? json) {
    if (json is! Map) return const BillSettings();
    return BillSettings(
      enabled: json['enabled'] == true,
      leadDays: _int(json['leadDays'], 3).clamp(minLead, maxLead),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BillSettings &&
      other.enabled == enabled &&
      other.leadDays == leadDays;

  @override
  int get hashCode => Object.hash(enabled, leadDays);
}

/// The whole answer: the bills, the settings and how far ahead it looked.
class BillsResult {
  const BillsResult({
    required this.bills,
    required this.settings,
    required this.days,
  });
  final List<Bill> bills;
  final BillSettings settings;
  final int days;

  factory BillsResult.fromJson(Object? json) {
    if (json is! Map || json['bills'] is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final bills = [for (final b in json['bills'] as List) Bill.fromJson(b)];
    // Soonest first, whatever order the server sent.
    bills.sort((a, b) {
      final byDay = a.daysUntil.compareTo(b.daysUntil);
      return byDay != 0 ? byDay : a.title.compareTo(b.title);
    });
    return BillsResult(
      bills: bills,
      settings: BillSettings.fromJson(json['settings']),
      days: _int(json['days'], 14),
    );
  }
}

/// Bills over `/api/integrations/bills`. Paying and saving settings send an
/// Idempotency-Key; pass the one made for the person's action so a retry is
/// applied once.
class BillsApi {
  const BillsApi(this._api);
  final ReviewApi _api;

  static const _base = '/api/integrations/bills';

  /// What is coming due in the next [days] days (0 to 60), with overdue ones
  /// from the last 60 days always included.
  Future<BillsResult> list({int days = 14}) async =>
      BillsResult.fromJson(await _api.getJson('$_base?days=$days'));

  /// Marks a bill paid. Loans can name the account the money left from;
  /// recurring payments are paid in full. Returns what was paid, in paise.
  Future<int> pay(
    String billId, {
    String? accountId,
    String? idempotencyKey,
  }) async {
    final data = await _api.mutateJson(
      'POST',
      '$_base/${Uri.encodeComponent(billId)}/pay',
      body: accountId == null ? null : {'accountId': accountId},
      idempotencyKey: idempotencyKey,
    );
    return data is Map ? _int(data['amount']) : 0;
  }

  /// Saves only the fields given.
  Future<BillSettings> saveSettings({
    bool? enabled,
    int? leadDays,
    String? idempotencyKey,
  }) async {
    final data = await _api.mutateJson(
      'PATCH',
      '$_base/settings',
      body: {'enabled': ?enabled, 'leadDays': ?leadDays},
      idempotencyKey: idempotencyKey,
    );
    return BillSettings.fromJson(data);
  }
}
