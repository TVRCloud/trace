import 'api_error.dart';
import 'goals_api.dart' show ApiCall;

/// The most one amount can be, in minor units (the server's limit, 1e13).
const maxHoldingMinor = 10000000000000;

/// What a holding is. [wire] is the server's word. A fixed deposit is the one kind that works its own value out
/// (from the rate and the dates), so it takes no units, invested amount, current value or SIP.
enum HoldingKind {
  stock('stock', 'Stock'),
  mutualFund('mutual_fund', 'Mutual fund'),
  gold('gold', 'Gold'),
  fixedDeposit('fixed_deposit', 'Fixed deposit'),
  ppf('ppf', 'PPF'),
  other('other', 'Other');

  const HoldingKind(this.wire, this.label);
  final String wire;
  final String label;

  bool get isDeposit => this == fixedDeposit;

  static HoldingKind of(Object? v) => values.firstWhere((k) => k.wire == v, orElse: () => HoldingKind.other);
}

ApiException _bad() => const ApiException(code: 'BAD_RESPONSE', message: '');

/// "2026-11-05" (or a longer timestamp) to a local midnight; null for anything else.
DateTime? holdingDay(Object? v) {
  if (v is! String || v.length < 10) return null;
  final p = DateTime.tryParse(v.substring(0, 10));
  return p == null ? null : DateTime(p.year, p.month, p.day);
}

/// A local date as the server wants a day: "2026-11-05".
String holdingDayWire(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

int? _int(Object? v) => v is num ? v.toInt() : null;

/// A monthly SIP reminder on a holding. A schedule only: nothing is paid or posted.
class HoldingSip {
  const HoldingSip({
    required this.amount,
    required this.dayOfMonth,
    required this.startDay,
    required this.active,
    this.nextDue,
  });
  final int amount;
  final int dayOfMonth;
  final DateTime startDay;
  final bool active;

  /// The next date the SIP falls on; null when it is paused.
  final DateTime? nextDue;

  factory HoldingSip.fromJson(Map<String, dynamic> j) {
    final amount = _int(j['amount']);
    final day = _int(j['dayOfMonth']);
    final start = holdingDay(j['startDay']);
    if (amount == null || day == null || start == null) throw _bad();
    return HoldingSip(
      amount: amount,
      dayOfMonth: day,
      startDay: start,
      active: j['active'] != false,
      nextDue: holdingDay(j['nextDue']),
    );
  }
}

/// The fixed deposit side of a holding. Interest is simple, on actual days over 365, to today and no further than
/// maturity; the server works all of it out.
class HoldingFd {
  const HoldingFd({
    required this.principal,
    required this.rateBps,
    required this.startDay,
    required this.maturityDay,
    required this.accrued,
    required this.maturityValue,
    required this.termDays,
    required this.daysToMaturity,
    required this.matured,
  });
  final int principal;

  /// Basis points a year: 710 is 7.10%.
  final int rateBps;
  final DateTime startDay;
  final DateTime maturityDay;

  /// Interest earned so far.
  final int accrued;
  final int maturityValue;
  final int termDays;
  final int daysToMaturity;
  final bool matured;

  double get ratePercent => rateBps / 100;

  factory HoldingFd.fromJson(Map<String, dynamic> j) {
    final principal = _int(j['principal']);
    final rate = _int(j['rateBps']);
    final start = holdingDay(j['startDay']);
    final maturity = holdingDay(j['maturityDay']);
    if (principal == null || rate == null || start == null || maturity == null) {
      throw _bad();
    }
    return HoldingFd(
      principal: principal,
      rateBps: rate,
      startDay: start,
      maturityDay: maturity,
      accrued: _int(j['accrued']) ?? 0,
      maturityValue: _int(j['maturityValue']) ?? principal,
      termDays: _int(j['termDays']) ?? 0,
      daysToMaturity: _int(j['daysToMaturity']) ?? 0,
      matured: j['matured'] == true,
    );
  }
}

/// One holding. Amounts are integer minor units of the base currency. Everything computed (value, gain, percent,
/// FD interest) comes from the server and is shown as given.
class Holding {
  const Holding({
    required this.id,
    required this.name,
    required this.kind,
    required this.invested,
    required this.value,
    required this.gain,
    this.note,
    this.units,
    this.gainPercent,
    this.valueUpdatedAt,
    this.sip,
    this.fd,
  });
  final String id;
  final String name;
  final HoldingKind kind;
  final String? note;

  /// A decimal string with up to six decimals, as the server holds it; null when no units are kept.
  final String? units;
  final int invested;
  final int value;
  final int gain;

  /// One decimal; null when nothing is invested.
  final double? gainPercent;
  final DateTime? valueUpdatedAt;
  final HoldingSip? sip;
  final HoldingFd? fd;

  bool get isDeposit => kind.isDeposit;

  factory Holding.fromJson(Map<String, dynamic> j) {
    final id = j['id'] ?? j['_id'];
    final name = j['name'];
    final invested = _int(j['invested']);
    final value = _int(j['value']);
    if (id is! String || name is! String || invested == null || value == null) {
      throw _bad();
    }
    final note = j['note'];
    final units = j['units'];
    final pct = j['gainPercent'];
    final updated = j['valueUpdatedAt'];
    final sip = j['sip'];
    final fd = j['fd'];
    return Holding(
      id: id,
      name: name,
      kind: HoldingKind.of(j['kind']),
      note: note is String && note.isNotEmpty ? note : null,
      units: units is String && units.isNotEmpty ? units : (units is num ? units.toString() : null),
      invested: invested,
      value: value,
      gain: _int(j['gain']) ?? value - invested,
      gainPercent: pct is num ? pct.toDouble() : null,
      valueUpdatedAt: updated is String ? DateTime.tryParse(updated)?.toLocal() : null,
      sip: sip is Map ? HoldingSip.fromJson(sip.cast<String, dynamic>()) : null,
      fd: fd is Map ? HoldingFd.fromJson(fd.cast<String, dynamic>()) : null,
    );
  }
}

/// [gain] as a percent of [base] with one decimal, half away from zero, worked in whole numbers (as the server does).
double _percentOf(int gain, int base) {
  final g = BigInt.from(gain.abs()) * BigInt.from(1000);
  final b = BigInt.from(base);
  final tenths = (g * BigInt.two + b) ~/ (b * BigInt.two);
  return (gain < 0 ? -tenths.toInt() : tenths.toInt()) / 10;
}

/// What every holding adds up to.
class HoldingTotals {
  const HoldingTotals({
    required this.count,
    required this.invested,
    required this.value,
    required this.gain,
    this.gainPercent,
  });
  final int count;
  final int invested;
  final int value;
  final int gain;
  final double? gainPercent;

  factory HoldingTotals.fromJson(Map<String, dynamic> j) {
    final pct = j['gainPercent'];
    final value = _int(j['value']);
    final invested = _int(j['invested']);
    if (value == null || invested == null) throw _bad();
    return HoldingTotals(
      count: _int(j['count']) ?? 0,
      invested: invested,
      value: value,
      gain: _int(j['gain']) ?? value - invested,
      gainPercent: pct is num ? pct.toDouble() : null,
    );
  }

  /// Added up from the holdings when an answer carries no totals.
  factory HoldingTotals.of(List<Holding> list) {
    final invested = list.fold<int>(0, (s, h) => s + h.invested);
    final value = list.fold<int>(0, (s, h) => s + h.value);
    return HoldingTotals(
      count: list.length,
      invested: invested,
      value: value,
      gain: value - invested,
      gainPercent: invested > 0 ? _percentOf(value - invested, invested) : null,
    );
  }
}

/// One kind's share of the holdings.
class KindTotal {
  const KindTotal({
    required this.kind,
    required this.count,
    required this.invested,
    required this.value,
    required this.gain,
  });
  final HoldingKind kind;
  final int count;
  final int invested;
  final int value;
  final int gain;

  factory KindTotal.fromJson(Map<String, dynamic> j) {
    final value = _int(j['value']);
    if (value == null) throw _bad();
    final invested = _int(j['invested']) ?? 0;
    return KindTotal(
      kind: HoldingKind.of(j['kind']),
      count: _int(j['count']) ?? 0,
      invested: invested,
      value: value,
      gain: _int(j['gain']) ?? value - invested,
    );
  }
}

/// A SIP falling due: a reminder.
class UpcomingSip {
  const UpcomingSip({required this.holdingId, required this.name, required this.amount, required this.date});
  final String holdingId;
  final String name;
  final int amount;
  final DateTime date;

  factory UpcomingSip.fromJson(Map<String, dynamic> j) {
    final id = j['holdingId'];
    final name = j['name'];
    final amount = _int(j['amount']);
    final date = holdingDay(j['date']);
    if (id is! String || name is! String || amount == null || date == null) {
      throw _bad();
    }
    return UpcomingSip(holdingId: id, name: name, amount: amount, date: date);
  }
}

/// The whole answer of `GET /holdings`.
class HoldingsResult {
  const HoldingsResult({
    required this.holdings,
    required this.totals,
    required this.byKind,
    required this.upcomingSips,
  });
  final List<Holding> holdings;
  final HoldingTotals totals;

  /// Biggest first is the server's order; kinds with nothing in them are left out.
  final List<KindTotal> byKind;
  final List<UpcomingSip> upcomingSips;

  bool get isEmpty => holdings.isEmpty;

  factory HoldingsResult.fromJson(Map<String, dynamic> j) {
    final raw = j['holdings'];
    if (raw is! List) throw _bad();
    final list = [
      for (final e in raw)
        if (e is Map) Holding.fromJson(e.cast<String, dynamic>()),
    ];
    final totals = j['totals'];
    final kinds = j['byKind'];
    final sips = j['upcomingSips'];
    return HoldingsResult(
      holdings: list,
      totals: totals is Map ? HoldingTotals.fromJson(totals.cast<String, dynamic>()) : HoldingTotals.of(list),
      byKind: [
        if (kinds is List)
          for (final e in kinds)
            if (e is Map) KindTotal.fromJson(e.cast<String, dynamic>()),
      ],
      upcomingSips: [
        if (sips is List)
          for (final e in sips)
            if (e is Map) UpcomingSip.fromJson(e.cast<String, dynamic>()),
      ],
    );
  }
}

/// A value the person set by hand, with when. Newest first in [HoldingDetail.history].
class HoldingValuePoint {
  const HoldingValuePoint({required this.value, this.at});
  final int value;
  final DateTime? at;
}

/// `GET /holdings/{id}`: the holding and its last manual values.
class HoldingDetail {
  const HoldingDetail({required this.holding, required this.history});
  final Holding holding;
  final List<HoldingValuePoint> history;

  factory HoldingDetail.fromJson(Map<String, dynamic> j) {
    final raw = j['history'];
    return HoldingDetail(
      holding: Holding.fromJson(j),
      history: [
        if (raw is List)
          for (final e in raw)
            if (e is Map && e['value'] is num)
              HoldingValuePoint(
                value: (e['value'] as num).toInt(),
                at: e['at'] is String ? DateTime.tryParse(e['at'] as String)?.toLocal() : null,
              ),
      ],
    );
  }
}

/// A SIP as it goes to the server.
class SipInput {
  const SipInput({required this.amount, required this.dayOfMonth, required this.startDay, this.active = true});
  final int amount;
  final int dayOfMonth;
  final DateTime startDay;
  final bool active;

  Map<String, Object?> toJson() => {
    'amount': amount,
    'dayOfMonth': dayOfMonth,
    'startDay': holdingDayWire(startDay),
    'active': active,
  };
}

/// A fixed deposit as it goes to the server.
class FdInput {
  const FdInput({required this.principal, required this.rateBps, required this.startDay, required this.maturityDay});
  final int principal;
  final int rateBps;
  final DateTime startDay;
  final DateTime maturityDay;

  Map<String, Object?> toJson() => {
    'principal': principal,
    'rateBps': rateBps,
    'startDay': holdingDayWire(startDay),
    'maturityDay': holdingDayWire(maturityDay),
  };
}

/// Holdings over `/api/integrations/holdings`. Writes carry the idempotency key made for the person's action. An
/// older server answers 404, shown as "update the server".
class HoldingsApi {
  HoldingsApi(this._call);
  final ApiCall _call;

  static const _path = '/api/integrations/holdings';

  static Map<String, dynamic> _map(Object? data) {
    if (data is! Map) throw _bad();
    return data.cast<String, dynamic>();
  }

  Future<HoldingsResult> list() async => HoldingsResult.fromJson(_map(await _call('GET', _path)));

  Future<HoldingDetail> detail(String id) async => HoldingDetail.fromJson(_map(await _call('GET', '$_path/$id')));

  /// The SIPs falling due soon, nearest first.
  Future<List<UpcomingSip>> sips() async {
    final data = _map(await _call('GET', '$_path/sips'));
    final raw = data['sips'];
    if (raw is! List) throw _bad();
    return [
      for (final e in raw)
        if (e is Map) UpcomingSip.fromJson(e.cast<String, dynamic>()),
    ];
  }

  /// A deposit sends [fd] and nothing else; any other kind needs [invested] ([currentValue] is the invested amount
  /// when left out).
  Future<Holding> create({
    required String name,
    required HoldingKind kind,
    String? note,
    String? units,
    int? invested,
    int? currentValue,
    SipInput? sip,
    FdInput? fd,
    String? idempotencyKey,
  }) async {
    final body = <String, Object?>{
      'name': name,
      'kind': kind.wire,
      if (note != null && note.isNotEmpty) 'note': note,
      if (kind.isDeposit) ...{
        'fd': fd?.toJson(),
      } else ...{
        if (units != null && units.isNotEmpty) 'units': units,
        'investedAmount': invested,
        'currentValue': ?currentValue,
        if (sip != null) 'sip': sip.toJson(),
      },
    };
    return Holding.fromJson(_map(await _call('POST', _path, body: body, idempotencyKey: idempotencyKey)));
  }

  /// Sends only what changed. [clearNote], [clearUnits] and [clearSip] send `null`, which drops the field.
  Future<Holding> update(
    String id, {
    String? name,
    String? note,
    bool clearNote = false,
    String? units,
    bool clearUnits = false,
    int? invested,
    SipInput? sip,
    bool clearSip = false,
    FdInput? fd,
    String? idempotencyKey,
  }) async {
    final body = <String, Object?>{
      'name': ?name,
      if (clearNote) 'note': null else 'note': ?note,
      if (clearUnits) 'units': null else 'units': ?units,
      'investedAmount': ?invested,
      if (clearSip) 'sip': null else if (sip != null) 'sip': sip.toJson(),
      if (fd != null) 'fd': fd.toJson(),
    };
    return Holding.fromJson(_map(await _call('PATCH', '$_path/$id', body: body, idempotencyKey: idempotencyKey)));
  }

  /// Sets what the holding is worth now: [value] is the total, [price] a decimal string per unit (up to four
  /// decimals) that the server multiplies by the units. Exactly one of them.
  Future<Holding> setValue(String id, {int? value, String? price, String? idempotencyKey}) async {
    assert((value == null) != (price == null), 'give a value or a price');
    final body = <String, Object?>{'value': ?value, 'price': ?price};
    return Holding.fromJson(_map(await _call('POST', '$_path/$id/value', body: body, idempotencyKey: idempotencyKey)));
  }

  /// Archives the holding. There is no restore.
  Future<void> archive(String id, {String? idempotencyKey}) async {
    await _call('DELETE', '$_path/$id', idempotencyKey: idempotencyKey);
  }
}
