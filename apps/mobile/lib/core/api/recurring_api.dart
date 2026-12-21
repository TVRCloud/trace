// Recurring transactions and bills (`/api/recurring`, issue #41, ADR 0029). Plain Dart. Amounts are integer paise;
// dates are YYYY-MM-DD local days. The server does the schedule maths; the app only groups and words what it sends.
import '../dates.dart' show shortDay;
import 'api_error.dart';
import 'review_api.dart';
import 'transactions_api.dart' show localDateOf;
import 'uuid.dart';

/// How often a series repeats: day, week, month or year.
const recurringUnits = ['day', 'week', 'month', 'year'];

/// Where a series stands today.
enum RecurringState { due, upcoming, paused, ended }

Map<String, dynamic> _map(Object? v) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return v.cast<String, dynamic>();
  throw const ApiException(code: 'BAD_RESPONSE', message: '');
}

/// One recurring series as `GET /api/recurring` returns it.
class RecurringSeries {
  const RecurringSeries({
    required this.id,
    required this.type,
    required this.amount,
    required this.accountId,
    required this.toAccountId,
    required this.categoryId,
    required this.payee,
    required this.note,
    required this.every,
    required this.unit,
    required this.startDate,
    required this.endDate,
    required this.nextDue,
    required this.autoPost,
    required this.paused,
    this.blocked,
    this.updatedAt = 0,
  });

  /// Throws [ApiException] `BAD_RESPONSE` for a row that is not a series.
  factory RecurringSeries.fromJson(Object? json) {
    final m = _map(json);
    final id = m['id'];
    final type = m['type'];
    final amount = m['amount'];
    final accountId = m['accountId'];
    final unit = m['unit'];
    final start = m['startDate'];
    if (id is! String ||
        type is! String ||
        amount is! num ||
        accountId is! String ||
        unit is! String ||
        start is! String) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final every = m['every'];
    return RecurringSeries(
      id: id,
      type: type,
      amount: amount.toInt(),
      accountId: accountId,
      toAccountId: m['toAccountId'] as String?,
      categoryId: m['categoryId'] as String?,
      payee: m['payee'] as String?,
      note: m['note'] as String?,
      every: every is num ? every.toInt().clamp(1, 365) : 1,
      unit: unit,
      startDate: start,
      endDate: m['endDate'] as String?,
      nextDue: m['nextDue'] as String?,
      autoPost: m['autoPost'] == true,
      paused: m['paused'] == true,
      blocked: m['blocked'] is String ? m['blocked'] as String : null,
      updatedAt: m['updatedAt'] is num ? (m['updatedAt'] as num).toInt() : 0,
    );
  }

  final String id;

  /// `expense`, `income` or `transfer`.
  final String type;
  final int amount;
  final String accountId;
  final String? toAccountId;
  final String? categoryId;
  final String? payee;
  final String? note;
  final int every;

  /// One of [recurringUnits].
  final String unit;
  final String startDate;
  final String? endDate;

  /// The next date it is due; null once it has ended.
  final String? nextDue;

  /// True when the server adds it on the due date; false when it waits for a tap.
  final bool autoPost;
  final bool paused;

  /// Why it no longer adds itself, or null when it is fine: `account` (its account was deleted or archived),
  /// `category` (its category was deleted) or `failed` (the server could not add it).
  final String? blocked;

  /// Unix ms of the last change (0 from an older server): an edit sends it as its base (ADR 0032).
  final int updatedAt;

  bool get isTransfer => type == 'transfer';

  /// The payee, else the note, else null (the caller falls back to the category or "Transfer").
  String? get label {
    final p = payee?.trim() ?? '';
    if (p.isNotEmpty) return p;
    final n = note?.trim() ?? '';
    return n.isEmpty ? null : n;
  }

  /// Where this series stands on [today] (YYYY-MM-DD): ended wins, then paused, then due (today or overdue).
  RecurringState stateOn(String today) {
    final next = nextDue;
    if (next == null) return RecurringState.ended;
    if (paused) return RecurringState.paused;
    return next.compareTo(today) <= 0
        ? RecurringState.due
        : RecurringState.upcoming;
  }
}

/// The line a series shows when it stopped adding itself ([RecurringSeries.blocked]), or null when it is fine.
String? blockedLine(String? blocked) => switch (blocked) {
  null => null,
  'account' => 'Stopped adding itself: its account was deleted or archived. Edit it to pick another.',
  'category' => 'Stopped adding itself: its category was deleted. Edit it to pick another.',
  _ => 'Stopped adding itself: Trace could not add it. Open it to try again.',
};

/// "Every month", "Every 2 weeks".
String repeatLabel(int every, String unit) {
  final word = switch (unit) {
    'day' => 'day',
    'week' => 'week',
    'month' => 'month',
    'year' => 'year',
    _ => unit,
  };
  return every == 1 ? 'Every $word' : 'Every $every ${word}s';
}

/// "1 Jan", with the year when it is not the year of [today] ("1 Jan 2028"). A value that is not a date is returned as is.
String shortDate(String date, {required String today}) {
  final d = DateTime.tryParse(date);
  if (d == null) return date;
  final t = DateTime.tryParse(today);
  return shortDay(d, now: t ?? d);
}

/// The day [days] after [date] (YYYY-MM-DD), done in UTC so a time zone never moves it.
String addDaysTo(String date, int days) {
  final d = DateTime.parse(date);
  return localDateOf(DateTime.utc(d.year, d.month, d.day + days));
}

/// "Every month · next 1 Jan" (due: "· due today" or "· was due 28 Nov"; ended: "· ended").
String scheduleLine(RecurringSeries s, {required String today}) {
  final rule = repeatLabel(s.every, s.unit);
  final next = s.nextDue;
  if (next == null) return '$rule · ended';
  final cmp = next.compareTo(today);
  if (!s.paused && cmp == 0) return '$rule · due today';
  if (!s.paused && cmp < 0) {
    return '$rule · was due ${shortDate(next, today: today)}';
  }
  return '$rule · next ${shortDate(next, today: today)}';
}

/// The series sorted into the screen's four groups, each soonest first.
class RecurringGroups {
  const RecurringGroups({
    this.due = const [],
    this.upcoming = const [],
    this.paused = const [],
    this.ended = const [],
  });

  factory RecurringGroups.of(Iterable<RecurringSeries> items, String today) {
    final due = <RecurringSeries>[];
    final upcoming = <RecurringSeries>[];
    final paused = <RecurringSeries>[];
    final ended = <RecurringSeries>[];
    for (final s in items) {
      switch (s.stateOn(today)) {
        case RecurringState.due:
          due.add(s);
        case RecurringState.upcoming:
          upcoming.add(s);
        case RecurringState.paused:
          paused.add(s);
        case RecurringState.ended:
          ended.add(s);
      }
    }
    int byDate(RecurringSeries a, RecurringSeries b) =>
        (a.nextDue ?? '').compareTo(b.nextDue ?? '');
    due.sort(byDate);
    upcoming.sort(byDate);
    paused.sort(byDate);
    return RecurringGroups(
      due: due,
      upcoming: upcoming,
      paused: paused,
      ended: ended,
    );
  }

  final List<RecurringSeries> due;
  final List<RecurringSeries> upcoming;
  final List<RecurringSeries> paused;
  final List<RecurringSeries> ended;

  bool get isEmpty =>
      due.isEmpty && upcoming.isEmpty && paused.isEmpty && ended.isEmpty;
}

/// Up to [limit] series that are due now (today or overdue) or fall due within [days] after [today], soonest first.
/// Paused and ended ones never count.
List<RecurringSeries> dueThisWeek(
  Iterable<RecurringSeries> items,
  String today, {
  int days = 7,
  int limit = 5,
}) {
  final until = addDaysTo(today, days);
  final out = [
    for (final s in items)
      if (!s.paused && s.nextDue != null && s.nextDue!.compareTo(until) <= 0) s,
  ]..sort((a, b) => a.nextDue!.compareTo(b.nextDue!));
  return out.length > limit ? out.sublist(0, limit) : out;
}

/// How many series are due now (today or overdue) and not paused.
int dueNowCount(Iterable<RecurringSeries> items, String today) =>
    items.where((s) => s.stateOn(today) == RecurringState.due).length;

/// The soonest next due date among series that are not paused or ended, or null.
String? soonestDue(Iterable<RecurringSeries> items) {
  String? best;
  for (final s in items) {
    final n = s.nextDue;
    if (s.paused || n == null) continue;
    if (best == null || n.compareTo(best) < 0) best = n;
  }
  return best;
}

/// The answer of `POST /api/recurring/{id}/post`: [posted] is false when that occurrence was already added.
class RecurringPost {
  const RecurringPost({required this.posted, required this.series});
  final bool posted;
  final RecurringSeries series;
}

/// Field problems from a 400: `{path, message}` per field, by field name ("endDate", "amount").
Map<String, String> fieldIssues(Object error) {
  if (error is! ApiException) return const {};
  final issues = error.details?['issues'];
  if (issues is! List) return const {};
  final out = <String, String>{};
  for (final i in issues) {
    if (i is Map && i['path'] is String && i['message'] is String) {
      out.putIfAbsent(i['path'] as String, () => i['message'] as String);
    }
  }
  return out;
}

/// Recurring series over `/api/recurring`. The app makes a new series' id, so a retry returns the same row.
class RecurringApi {
  const RecurringApi(this._api);
  final ReviewApi _api;

  /// Soonest due first, ended last.
  Future<List<RecurringSeries>> list() async {
    final data = await _api.request('GET', '/api/recurring');
    final items = data is Map ? data['items'] : null;
    if (items is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return [for (final row in items) RecurringSeries.fromJson(row)];
  }

  /// Adds a series. [categoryId] is for spent and received, [toAccountId] for a move. [id] defaults to a new UUIDv7:
  /// pass the same one on a retry.
  Future<RecurringSeries> create({
    required String type,
    required int amount,
    required String accountId,
    String? categoryId,
    String? toAccountId,
    String? payee,
    String? note,
    required int every,
    required String unit,
    required String startDate,
    String? endDate,
    bool autoPost = false,
    String? id,
  }) async {
    final transfer = type == 'transfer';
    final p = payee?.trim() ?? '';
    final n = note?.trim() ?? '';
    final data = await _api.request(
      'POST',
      '/api/recurring',
      body: {
        'id': id ?? newUuidV7(),
        'type': type,
        'amount': amount,
        'accountId': accountId,
        if (transfer) 'toAccountId': toAccountId else 'categoryId': categoryId,
        if (p.isNotEmpty) 'payee': p,
        if (n.isNotEmpty) 'note': n,
        'every': every,
        'unit': unit,
        'startDate': startDate,
        'endDate': endDate,
        'autoPost': autoPost,
      },
    );
    return RecurringSeries.fromJson(data);
  }

  /// Sends only [changes] (any field, and `paused`); a schedule change restarts the series from the next date.
  /// [baseUpdatedAt]: the series' `updatedAt` when the edit was opened (ADR 0032).
  Future<RecurringSeries> update(
    String id,
    Map<String, Object?> changes, {
    int? baseUpdatedAt,
  }) async => RecurringSeries.fromJson(
    await _api.request(
      'PATCH',
      '/api/recurring/$id',
      body: changes,
      headers: ReviewApi.baseHeaders(baseUpdatedAt),
    ),
  );

  Future<void> delete(String id) async {
    await _api.request('DELETE', '/api/recurring/$id');
  }

  /// Adds the next occurrence now and moves the series on. [occurrence] (`YYYY-MM-DD`) is the due date the person saw,
  /// sent as `X-Occurrence` on every try: a repeat of the same Add, or an Add of a date already passed and posted,
  /// answers the transaction already added instead of posting the next month's. Skipped dates answer 409.
  Future<RecurringPost> post(String id, {String? occurrence}) async {
    final data = _map(
      await _api.write(
        'POST',
        '/api/recurring/$id/post',
        headers: occurrence == null ? null : {'X-Occurrence': occurrence},
      ),
    );
    return RecurringPost(
      posted: data['transaction'] != null,
      series: RecurringSeries.fromJson(data['series']),
    );
  }

  /// Moves the series on without adding anything. [occurrence] (`YYYY-MM-DD`) is the due date being skipped, sent as
  /// `X-Occurrence` on every try: a repeat of the same skip, or a skip of a date already passed, answers 409 with the
  /// series as it is now instead of moving it on twice.
  Future<RecurringSeries> skip(String id, {String? occurrence}) async => RecurringSeries.fromJson(
    await _api.write(
      'POST',
      '/api/recurring/$id/skip',
      headers: occurrence == null ? null : {'X-Occurrence': occurrence},
    ),
  );
}
