// Trends (wave 3a, ADR 0036 v2): `GET /api/insights/trends?months=6|12&period=YYYY-MM`. Plain Dart, hand-mirrored from
// `packages/shared/src/trends-schemas.ts`. Amounts are integer paise; days are YYYY-MM-DD in the person's time zone.
// Every field is read leniently: a field an older or newer server leaves out reads as nothing, never as a crash.
import 'review_api.dart';

int _int(Object? v) => v is num ? v.toInt() : 0;
int? _intOrNull(Object? v) => v is num ? v.toInt() : null;
String? _str(Object? v) => v is String && v.isNotEmpty ? v : null;
Map<String, dynamic> _obj(Object? v) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return v.cast<String, dynamic>();
  return const {};
}

List<Object?> _list(Object? v) => v is List ? v : const [];

/// One month (or, with a custom month start day, one period): what came in, what was spent by bucket and what was
/// saved. The last period is the current one and is partial.
class TrendsPeriod {
  const TrendsPeriod({
    required this.key,
    this.start,
    this.end,
    this.current = false,
    this.daysLeft,
    this.income = 0,
    this.refunds = 0,
    this.needs = 0,
    this.wants = 0,
    this.unsorted = 0,
    this.saved = 0,
    this.savingsRate,
  });

  factory TrendsPeriod.fromJson(Object? json) {
    final m = _obj(json);
    final spent = m['spent'];
    final s = _obj(spent);
    return TrendsPeriod(
      key: _str(m['key']) ?? '',
      start: _str(m['start']),
      end: _str(m['end']),
      current: m['current'] == true,
      daysLeft: _intOrNull(m['daysLeft']),
      income: _int(m['income']),
      refunds: _int(m['refunds']),
      needs: _int(s['needs']),
      wants: _int(s['wants']),
      // A server with no split may send one `spent` figure: it all counts as not sorted.
      unsorted: spent is num ? spent.toInt() : _int(s['unsorted']),
      saved: _int(m['saved']),
      savingsRate: _intOrNull(m['savingsRate']),
    );
  }

  /// YYYY-MM.
  final String key;

  /// First and last day, YYYY-MM-DD.
  final String? start;
  final String? end;
  final bool current;

  /// Days left in the current period.
  final int? daysLeft;
  final int income;
  final int refunds;
  final int needs;
  final int wants;
  final int unsorted;
  final int saved;

  /// Whole percent, null when income is 0 or the period is still running.
  final int? savingsRate;

  /// Everything spent, refunds already netted out by the server.
  int get spent => needs + wants + unsorted;

  /// The month number in [key] (1 to 12), 0 when the key is not YYYY-MM.
  int get month => int.tryParse(key.length >= 7 ? key.substring(5, 7) : '') ?? 0;
}

/// One spending category (subcategories rolled up into their parent) over the periods.
class TrendsCategory {
  const TrendsCategory({
    required this.categoryId,
    this.bucket,
    this.spent = 0,
    this.average,
    this.change,
    this.history = const [],
  });

  factory TrendsCategory.fromJson(Object? json) {
    final m = _obj(json);
    return TrendsCategory(
      categoryId: _str(m['categoryId']) ?? '',
      bucket: _str(m['bucket']),
      spent: _int(m['spent']),
      average: _intOrNull(m['average']),
      change: _intOrNull(m['change']),
      history: [for (final x in _list(m['history'])) _int(x)],
    );
  }

  final String categoryId;

  /// `need`, `want`, `savings` or null (not sorted).
  final String? bucket;

  /// The selected period's spend (negative when refunds are larger).
  final int spent;

  /// The usual: the mean of the full periods before the selected one. Null when there is none to compare with.
  final int? average;
  final int? change;

  /// One figure per period, oldest first.
  final List<int> history;
}

/// A payee and what went to them in the selected period.
class TrendsPayee {
  const TrendsPayee({required this.name, this.count = 0, this.amount = 0});

  factory TrendsPayee.fromJson(Object? json) {
    final m = _obj(json);
    return TrendsPayee(name: _str(m['name']) ?? '', count: _int(m['count']), amount: _int(m['amount']));
  }

  final String name;
  final int count;
  final int amount;
}

/// The whole answer.
class Trends {
  const Trends({
    this.monthStartsOn = 1,
    this.split = true,
    this.periods = const [],
    this.selected,
    this.categories = const [],
    this.payees = const [],
    this.firstDate,
    this.calendarNote,
  });

  factory Trends.fromJson(Object? json) {
    final m = _obj(json);
    return Trends(
      monthStartsOn: _intOrNull(m['monthStartsOn']) ?? 1,
      split: m['basis'] != 'plain',
      periods: [for (final p in _list(m['periods'])) TrendsPeriod.fromJson(p)],
      selected: _str(m['selected']),
      categories: [for (final c in _list(m['categories'])) TrendsCategory.fromJson(c)],
      payees: [for (final p in _list(m['payees'])) TrendsPayee.fromJson(p)],
      firstDate: _str(m['firstDate']),
      calendarNote: _str(m['calendarNote']),
    );
  }

  final int monthStartsOn;

  /// `basis: "split"`: bars are coloured by bucket; false (plain) draws spent and saved.
  final bool split;
  final List<TrendsPeriod> periods;

  /// The period the table and payees are for (a [TrendsPeriod.key]).
  final String? selected;
  final List<TrendsCategory> categories;
  final List<TrendsPayee> payees;
  final String? firstDate;
  final String? calendarNote;

  /// The selected period, else the current one, else the newest; null when there are none.
  TrendsPeriod? get selectedPeriod {
    for (final p in periods) {
      if (p.key == selected) return p;
    }
    for (final p in periods) {
      if (p.current) return p;
    }
    return periods.isEmpty ? null : periods.last;
  }

  /// Any money at all: with none, Trends has nothing to draw yet.
  bool get hasHistory => periods.any((p) => p.income != 0 || p.spent != 0 || p.saved != 0);

  /// The periods from the first payment's on, oldest first: a month before it holds no zero to compare with. All of
  /// them when the server sends no [firstDate].
  List<TrendsPeriod> get recordedPeriods {
    final first = firstDate;
    if (first == null) return periods;
    // With no end date the month counts as its last day.
    return [for (final p in periods) if ((p.end ?? '${p.key}-31').compareTo(first) >= 0) p];
  }

  /// Full periods before the selected one that the usual is worked out from (the current one is partial, and one
  /// before the first payment does not count).
  int get fullPeriods {
    final at = selectedPeriod?.key;
    if (at == null) return 0;
    return recordedPeriods.where((p) => !p.current && p.key.compareTo(at) < 0).length;
  }
}

/// Trends over `GET /api/insights/trends`.
class TrendsApi {
  const TrendsApi(this._api);
  final ReviewApi _api;

  /// [months] is 6 or 12; [period] (YYYY-MM) picks the period the table and payees are for (default: the current one).
  /// Throws [ApiException]; an older server answers a plain 404 (`isOldServer`).
  Future<Trends> get({int months = 6, String? period}) async => Trends.fromJson(
    await _api.getJson('/api/insights/trends?months=$months${period == null ? '' : '&period=$period'}'),
  );
}
