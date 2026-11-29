import 'api_error.dart';
import 'review_api.dart';

/// How often a series repeats, as the server names it.
const recurrenceFrequencies = ['daily', 'weekly', 'monthly', 'yearly'];

/// One payment (installment) of a series.
enum InstallmentStatus {
  upcoming,
  overdue,
  paid,
  skipped;

  static InstallmentStatus parse(Object? v) => switch (v) {
    'paid' => paid,
    'skipped' => skipped,
    'overdue' => overdue,
    _ => upcoming,
  };

  /// The word the server's PATCH expects.
  String get wire => name;

  /// Still waiting to be paid or skipped.
  bool get open => this == upcoming || this == overdue;
}

DateTime? _date(Object? v) =>
    v is String ? DateTime.tryParse(v)?.toLocal() : null;

int _int(Object? v, [int fallback = 0]) => v is num ? v.toInt() : fallback;

/// One row of `GET /api/integrations/transactions/recurring`: a series with
/// how many payments are paid and left, and the next one due.
class RecurringSeries {
  const RecurringSeries({
    required this.id,
    required this.label,
    required this.description,
    required this.amount,
    required this.type,
    required this.frequency,
    required this.interval,
    required this.category,
    required this.accountId,
    required this.total,
    required this.count,
    required this.paidCount,
    required this.remainingCount,
    required this.nextDue,
    required this.startDate,
  });

  final String id;
  final String label;
  final String description;

  /// One payment, in paise.
  final int amount;

  /// `expense` or `income`.
  final String type;
  final String frequency;
  final int interval;
  final String category;
  final String accountId;

  /// All the payments made so far added to those still planned, in paise.
  final int total;
  final int count;
  final int paidCount;
  final int remainingCount;

  /// The earliest payment still to be paid or skipped; null once the series has ended.
  final DateTime? nextDue;
  final DateTime? startDate;

  bool get isIncome => type == 'income';
  bool get ended => remainingCount <= 0 || nextDue == null;

  /// What the person calls it: the label, else the note, else the category.
  String get name {
    if (label.trim().isNotEmpty) return label.trim();
    if (description.trim().isNotEmpty) return description.trim();
    final c = category.trim().replaceAll('_', ' ');
    return c.isEmpty
        ? 'Recurring payment'
        : c[0].toUpperCase() + c.substring(1);
  }

  /// Throws [ApiException] `BAD_RESPONSE` for a row that is not a series.
  factory RecurringSeries.fromJson(Object? json) {
    if (json is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final id = json['_id'] ?? json['recurringId'] ?? json['id'];
    final amount = json['amount'];
    if (id is! String || amount is! num) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    String str(String k) => json[k] is String ? json[k] as String : '';
    return RecurringSeries(
      id: id,
      label: str('label'),
      description: str('description'),
      amount: amount.toInt(),
      type: str('type').isEmpty ? 'expense' : str('type'),
      frequency: str('frequency').isEmpty ? 'monthly' : str('frequency'),
      interval: _int(json['interval'], 1).clamp(1, 60),
      category: str('category'),
      accountId: str('accountId'),
      total: _int(json['total']),
      count: _int(json['count']),
      paidCount: _int(json['paidCount']),
      remainingCount: _int(json['remainingCount']),
      nextDue: _date(json['nextDue']),
      startDate: _date(json['startDate']),
    );
  }
}

/// One payment in `GET .../recurring/{id}`.
class Installment {
  const Installment({
    required this.id,
    required this.date,
    required this.amount,
    required this.status,
    required this.index,
    required this.paidAt,
  });

  final String id;
  final DateTime date;
  final int amount;
  final InstallmentStatus status;
  final int index;
  final DateTime? paidAt;

  Installment copyWith({InstallmentStatus? status}) => Installment(
    id: id,
    date: date,
    amount: amount,
    status: status ?? this.status,
    index: index,
    paidAt: paidAt,
  );

  factory Installment.fromJson(Object? json) {
    if (json is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final id = json['_id'] ?? json['id'];
    final date = _date(json['date']);
    final amount = json['amount'];
    if (id is! String || date == null || amount is! num) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return Installment(
      id: id,
      date: date,
      amount: amount.toInt(),
      status: InstallmentStatus.parse(json['installmentStatus']),
      index: _int(json['installmentIndex']),
      paidAt: _date(json['paidAt']),
    );
  }
}

/// A series and every payment in it.
class RecurringDetail {
  const RecurringDetail({
    required this.series,
    required this.installments,
    required this.remainingAmount,
  });

  /// The summary the server worked out (`count`, `paidCount` cover every payment).
  final RecurringSeries series;
  final List<Installment> installments;

  /// What is still to pay or skip, in paise.
  final int remainingAmount;

  int get paid =>
      installments.where((i) => i.status == InstallmentStatus.paid).length;
  int get open => installments.where((i) => i.status.open).length;

  factory RecurringDetail.fromJson(Object? json) {
    if (json is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final s = json['series'];
    final list = json['installments'];
    if (s is! Map || list is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final installments = [for (final row in list) Installment.fromJson(row)];
    final open = installments.where((i) => i.status.open).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final series = RecurringSeries.fromJson({
      ...s.cast<String, Object?>(),
      '_id': s['recurringId'],
      'remainingCount': open.length,
      'nextDue': open.isEmpty
          ? null
          : open.first.date.toUtc().toIso8601String(),
      'startDate': installments.isEmpty
          ? null
          : installments.first.date.toUtc().toIso8601String(),
    });
    return RecurringDetail(
      series: series,
      installments: installments,
      remainingAmount: _int(s['remainingAmount']),
    );
  }
}

/// Recurring series over `/api/integrations/transactions/recurring` (web:
/// `src/app/api/integrations/transactions/recurring/**`,
/// `src/lib/recurring-series.ts`). Writes send an Idempotency-Key; pass the
/// one made for the user's action so a retry is applied once.
class RecurringApi {
  const RecurringApi(this._api);
  final ReviewApi _api;

  static const _base = '/api/integrations/transactions/recurring';

  Future<List<RecurringSeries>> list() async {
    final data = await _api.getJson(_base);
    if (data is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return [for (final row in data) RecurringSeries.fromJson(row)];
  }

  Future<RecurringDetail> detail(String id) async => RecurringDetail.fromJson(
    await _api.getJson('$_base/${Uri.encodeComponent(id)}'),
  );

  /// Marks one payment paid, skipped, or back to upcoming. Paying moves the
  /// account balance on the server; putting it back reverses that.
  Future<void> setStatus(
    String recurringId,
    String installmentId,
    InstallmentStatus status, {
    String? idempotencyKey,
  }) async {
    await _api.mutateJson(
      'PATCH',
      '$_base/${Uri.encodeComponent(recurringId)}/installments/${Uri.encodeComponent(installmentId)}',
      body: {'status': status.wire},
      idempotencyKey: idempotencyKey,
    );
  }

  /// Stops the series: unpaid payments are removed and no more are made.
  /// Paid ones stay. Returns how many payments were removed.
  Future<int> cancel(String recurringId, {String? idempotencyKey}) async {
    final data = await _api.mutateJson(
      'DELETE',
      '$_base/${Uri.encodeComponent(recurringId)}',
      idempotencyKey: idempotencyKey,
    );
    return data is Map ? _int(data['deletedCount']) : 0;
  }

  /// Makes a series through `POST /api/integrations/transactions` with the
  /// recurrence fields. [count] null means it goes on until stopped. Returns
  /// the series id and how many payments were planned up front.
  Future<({String? seriesId, int count})> create({
    required String accountId,
    required String type,
    required int amount,
    required String category,
    required DateTime startDate,
    required String frequency,
    int interval = 1,
    int? count,
    String? label,
    String? idempotencyKey,
  }) async {
    final data = await _api.write(
      'POST',
      '/api/integrations/transactions',
      body: {
        'accountId': accountId,
        'type': type,
        'amount': amount,
        'category': category.trim(),
        'date': startDate.toUtc().toIso8601String(),
        'isRecurring': true,
        'recurrenceFrequency': frequency,
        'recurrenceInterval': interval,
        'recurrenceCount': ?count,
        if (label != null && label.trim().isNotEmpty)
          'recurrenceLabel': label.trim(),
        if (label != null && label.trim().isNotEmpty)
          'description': label.trim(),
      },
      idempotencyKey: idempotencyKey,
    );
    final m = _api.asMap(data);
    final id = m['seriesId'];
    return (seriesId: id is String ? id : null, count: _int(m['count'], 1));
  }
}
