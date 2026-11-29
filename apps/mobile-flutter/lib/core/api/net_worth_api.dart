import 'api_error.dart';
import 'goals_api.dart' show ApiCall;

/// How far back the net worth trend goes. [query] is what the server wants
/// in `?range=`.
enum NetWorthRange {
  d30('30d', '30 days'),
  d90('90d', '90 days'),
  y1('1y', '1 year'),
  all('all', 'All');

  const NetWorthRange(this.query, this.label);
  final String query;
  final String label;

  /// "since 90 days ago", "over the last year": names the window a change
  /// is measured over.
  String get since => switch (this) {
    d30 => 'in 30 days',
    d90 => 'in 90 days',
    y1 => 'in a year',
    all => 'since the start',
  };
}

/// One day of the trend. Paise.
class NetWorthPoint {
  const NetWorthPoint({
    required this.date,
    required this.assets,
    required this.liabilities,
    required this.netWorth,
  });

  /// The calendar day (midnight, no time zone maths: the server sends the
  /// day in the person's own time zone).
  final DateTime date;
  final int assets;
  final int liabilities;
  final int netWorth;
}

/// One row of the assets or liabilities breakdown: `bank`, `cards`, ...
class BreakdownRow {
  const BreakdownRow({
    required this.key,
    required this.label,
    required this.amount,
    required this.count,
  });
  final String key;
  final String label;
  final int amount;
  final int count;
}

/// What net worth moved since the start of the range.
class NetWorthChange {
  const NetWorthChange({required this.amount, this.percent, this.since});
  final int amount;

  /// Null when the first point was 0, so there is nothing to divide by.
  final double? percent;

  /// The day the change is measured from; null when only today exists.
  final DateTime? since;
}

/// The whole answer of `GET /api/integrations/net-worth`.
class NetWorth {
  const NetWorth({
    required this.assets,
    required this.liabilities,
    required this.netWorth,
    required this.assetRows,
    required this.liabilityRows,
    required this.history,
    required this.change,
  });
  final int assets;
  final int liabilities;
  final int netWorth;

  /// Biggest first, empty rows left out (the server's order).
  final List<BreakdownRow> assetRows;
  final List<BreakdownRow> liabilityRows;

  /// Oldest first; the last point is today.
  final List<NetWorthPoint> history;
  final NetWorthChange change;

  /// Nothing owned and nothing owed: no accounts, loans or manual assets yet.
  bool get isEmpty => assets == 0 && liabilities == 0;

  factory NetWorth.fromJson(Map<String, dynamic> j) {
    final assets = j['assets'];
    final liabilities = j['liabilities'];
    final net = j['netWorth'];
    if (assets is! num || liabilities is! num || net is! num) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final breakdown = j['breakdown'];
    final history = j['history'];
    final change = j['change'];
    List<BreakdownRow> rows(Object? v) => [
      if (v is List)
        for (final e in v)
          if (e is Map) _row(e.cast<String, dynamic>()),
    ];
    final points = [
      if (history is List)
        for (final e in history)
          if (e is Map) _point(e.cast<String, dynamic>()),
    ];
    return NetWorth(
      assets: assets.toInt(),
      liabilities: liabilities.toInt(),
      netWorth: net.toInt(),
      assetRows: breakdown is Map ? rows(breakdown['assets']) : const [],
      liabilityRows: breakdown is Map
          ? rows(breakdown['liabilities'])
          : const [],
      history: points,
      change: _sensible(
        change is Map ? _change(change.cast<String, dynamic>()) : const NetWorthChange(amount: 0),
        points,
        net.toInt(),
      ),
    );
  }

  /// A percent of a start that was nothing or below, or of a move that ended
  /// below zero, says nothing ("157%" for going from ₹32k to minus ₹18k): drop it.
  static NetWorthChange _sensible(NetWorthChange c, List<NetWorthPoint> history, int now) {
    if (c.percent == null || history.isEmpty) return c;
    if (history.first.netWorth > 0 && now >= 0) return c;
    return NetWorthChange(amount: c.amount, since: c.since);
  }

  static BreakdownRow _row(Map<String, dynamic> j) {
    final key = j['key'];
    final label = j['label'];
    final amount = j['amount'];
    if (key is! String || label is! String || amount is! num) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final count = j['count'];
    return BreakdownRow(
      key: key,
      label: label,
      amount: amount.toInt(),
      count: count is num ? count.toInt() : 0,
    );
  }

  static NetWorthPoint _point(Map<String, dynamic> j) {
    final date = _day(j['date']);
    final assets = j['assets'];
    final liabilities = j['liabilities'];
    final net = j['netWorth'];
    if (date == null || assets is! num || liabilities is! num || net is! num) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return NetWorthPoint(
      date: date,
      assets: assets.toInt(),
      liabilities: liabilities.toInt(),
      netWorth: net.toInt(),
    );
  }

  static NetWorthChange _change(Map<String, dynamic> j) {
    final amount = j['amount'];
    final percent = j['percent'];
    return NetWorthChange(
      amount: amount is num ? amount.toInt() : 0,
      percent: percent is num ? percent.toDouble() : null,
      since: _day(j['since']),
    );
  }

  /// "2026-10-24" to a local midnight; null for anything else.
  static DateTime? _day(Object? v) {
    if (v is! String || v.length < 10) return null;
    final parsed = DateTime.tryParse(v.substring(0, 10));
    return parsed == null
        ? null
        : DateTime(parsed.year, parsed.month, parsed.day);
  }
}

/// What kind of thing a manual asset is.
enum AssetKind {
  property('property', 'Property'),
  vehicle('vehicle', 'Vehicle'),
  gold('gold', 'Gold'),
  investment('investment', 'Investment'),
  other('other', 'Other');

  const AssetKind(this.wire, this.label);
  final String wire;
  final String label;

  static AssetKind of(Object? v) =>
      values.firstWhere((k) => k.wire == v, orElse: () => AssetKind.other);
}

/// Something the person owns that no account tracks (a flat, a car, gold).
class ManualAsset {
  const ManualAsset({
    required this.id,
    required this.name,
    required this.kind,
    required this.value,
    this.note,
  });
  final String id;
  final String name;
  final AssetKind kind;

  /// Paise.
  final int value;
  final String? note;

  factory ManualAsset.fromJson(Map<String, dynamic> j) {
    final id = j['_id'] ?? j['id'];
    final name = j['name'];
    final value = j['value'];
    if (id is! String || name is! String || value is! num) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final note = j['note'];
    return ManualAsset(
      id: id,
      name: name,
      kind: AssetKind.of(j['kind']),
      value: value.toInt(),
      note: note is String && note.isNotEmpty ? note : null,
    );
  }
}

/// Net worth over `/api/integrations/net-worth` (read) and
/// `/net-worth/assets` (the manual assets: list, add, edit, archive). Writes
/// carry the idempotency key made for the person's action. An older server
/// answers 404, shown as "update the server".
class NetWorthApi {
  NetWorthApi(this._call);
  final ApiCall _call;

  static const _path = '/api/integrations/net-worth';
  static const _assets = '$_path/assets';

  Future<NetWorth> get(NetWorthRange range) async {
    final data = await _call('GET', '$_path?range=${range.query}');
    if (data is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return NetWorth.fromJson(data.cast<String, dynamic>());
  }

  Future<List<ManualAsset>> assets() async {
    final data = await _call('GET', _assets);
    if (data is! List) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return [
      for (final e in data)
        if (e is Map) ManualAsset.fromJson(e.cast<String, dynamic>()),
    ];
  }

  Future<ManualAsset> create({
    required String name,
    required AssetKind kind,
    required int value,
    String? note,
    String? idempotencyKey,
  }) async {
    final body = <String, Object?>{
      'name': name,
      'kind': kind.wire,
      'value': value,
      if (note != null && note.isNotEmpty) 'note': note,
    };
    return _one(
      await _call('POST', _assets, body: body, idempotencyKey: idempotencyKey),
    );
  }

  /// Sends only what changed. [clearNote] drops the note (`null` on the wire).
  Future<ManualAsset> update(
    String id, {
    String? name,
    AssetKind? kind,
    int? value,
    String? note,
    bool clearNote = false,
    String? idempotencyKey,
  }) async {
    final body = <String, Object?>{
      'name': ?name,
      'kind': ?kind?.wire,
      'value': ?value,
      if (clearNote) 'note': null else 'note': ?note,
    };
    return _one(
      await _call(
        'PATCH',
        '$_assets/$id',
        body: body,
        idempotencyKey: idempotencyKey,
      ),
    );
  }

  /// Archives the asset on the server. There is no restore route: an Undo
  /// adds the asset again.
  Future<void> archive(String id, {String? idempotencyKey}) async {
    await _call('DELETE', '$_assets/$id', idempotencyKey: idempotencyKey);
  }

  static ManualAsset _one(Object? data) {
    if (data is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    return ManualAsset.fromJson(data.cast<String, dynamic>());
  }
}
