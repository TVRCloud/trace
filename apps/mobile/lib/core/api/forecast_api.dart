import 'api_error.dart';
import 'goals_api.dart' show ApiCall;

/// What kind of known payment moves the balance on a day.
enum ForecastKind {
  recurring,
  card,
  loan,
  subscription;

  static ForecastKind parse(Object? v) => switch (v) {
    'card' => card,
    'loan' => loan,
    'subscription' => subscription,
    _ => recurring,
  };
}

/// The balance at the end of one day, and what moved it. Paise.
class ForecastPoint {
  const ForecastPoint({
    required this.date,
    required this.balance,
    required this.change,
  });
  final DateTime date;
  final int balance;
  final int change;
}

/// A known payment or income on a day. [amount] is signed: money out is
/// negative.
class ForecastEvent {
  const ForecastEvent({
    required this.date,
    required this.kind,
    required this.label,
    required this.amount,
  });
  final DateTime date;
  final ForecastKind kind;
  final String label;
  final int amount;
}

/// The lowest day of the window.
class ForecastLow {
  const ForecastLow({required this.date, required this.balance});
  final DateTime date;
  final int balance;
}

/// The answer of `GET /api/integrations/forecast?days=N`: the balance day by
/// day, the known payments behind it, and the assumptions it rests on. All
/// money in paise; dates are calendar days in the person's time zone.
class ForecastData {
  const ForecastData({
    required this.days,
    required this.startingBalance,
    required this.endBalance,
    required this.lowest,
    required this.goesNegative,
    required this.firstNegativeDate,
    required this.points,
    required this.events,
    required this.inflows,
    required this.outflows,
    required this.dailySpendTotal,
    required this.accounts,
    required this.dailyAverageSpend,
    required this.recurringCount,
    required this.billCount,
    required this.subscriptionCount,
    required this.assumptions,
  });

  final int days;
  final int startingBalance;
  final int endBalance;
  final ForecastLow lowest;
  final bool goesNegative;
  final DateTime? firstNegativeDate;
  final List<ForecastPoint> points;
  final List<ForecastEvent> events;

  /// Known money in and out over the window (paise, both positive), and the
  /// everyday spending the forecast assumes on top.
  final int inflows;
  final int outflows;
  final int dailySpendTotal;

  /// How many accounts the starting balance came from; 0 means there is
  /// nothing to forecast from.
  final int accounts;
  final int dailyAverageSpend;
  final int recurringCount;
  final int billCount;
  final int subscriptionCount;

  /// Plain-language lines for the "how this is worked out" note.
  final List<String> assumptions;

  bool get hasAccounts => accounts > 0;

  static DateTime _day(Object? v) {
    if (v is! String) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final d = DateTime.tryParse(v);
    if (d == null) throw const ApiException(code: 'BAD_RESPONSE', message: '');
    // "2026-11-14" is a calendar day, not an instant: keep it as that day.
    return DateTime(d.year, d.month, d.day);
  }

  static int _int(Object? v, [int fallback = 0]) =>
      v is num ? v.toInt() : fallback;

  factory ForecastData.fromJson(Object? json) {
    if (json is! Map) {
      throw const ApiException(code: 'BAD_RESPONSE', message: '');
    }
    final rawPoints = json['points'];
    // An older or different server without the day list is "update the server".
    if (rawPoints is! List) {
      throw const ApiException(
        code: 'NOT_FOUND_ROUTE',
        message: '',
        status: 404,
      );
    }
    final points = [
      for (final p in rawPoints)
        if (p is Map)
          ForecastPoint(
            date: _day(p['date']),
            balance: _int(p['balance']),
            change: _int(p['change']),
          ),
    ];
    final low = json['lowest'];
    ForecastLow lowest;
    if (low is Map) {
      lowest = ForecastLow(
        date: _day(low['date']),
        balance: _int(low['balance']),
      );
    } else if (points.isEmpty) {
      lowest = ForecastLow(date: DateTime.now(), balance: 0);
    } else {
      final p = points.reduce((a, b) => b.balance < a.balance ? b : a);
      lowest = ForecastLow(date: p.date, balance: p.balance);
    }
    final events = json['events'];
    final totals = json['totals'];
    final inputs = json['inputs'];
    final notes = inputs is Map ? inputs['assumptions'] : null;
    final firstNeg = json['firstNegativeDate'];
    return ForecastData(
      days: _int(json['days'], points.length),
      startingBalance: _int(json['startingBalance']),
      endBalance: _int(
        json['endBalance'],
        points.isEmpty ? 0 : points.last.balance,
      ),
      lowest: lowest,
      goesNegative: json['goesNegative'] == true,
      firstNegativeDate: firstNeg is String ? _day(firstNeg) : null,
      points: points,
      events: [
        if (events is List)
          for (final e in events)
            if (e is Map && e['date'] is String)
              ForecastEvent(
                date: _day(e['date']),
                kind: ForecastKind.parse(e['kind']),
                label: e['label'] is String ? e['label'] as String : 'Payment',
                amount: _int(e['amount']),
              ),
      ],
      inflows: totals is Map ? _int(totals['inflows']) : 0,
      outflows: totals is Map ? _int(totals['outflows']).abs() : 0,
      dailySpendTotal: totals is Map
          ? _int(totals['dailySpendTotal']).abs()
          : 0,
      accounts: inputs is Map ? _int(inputs['accounts']) : 0,
      dailyAverageSpend: inputs is Map
          ? _int(inputs['dailyAverageSpend']).abs()
          : 0,
      recurringCount: inputs is Map ? _int(inputs['recurringCount']) : 0,
      billCount: inputs is Map ? _int(inputs['billCount']) : 0,
      subscriptionCount: inputs is Map ? _int(inputs['subscriptionCount']) : 0,
      assumptions: [
        if (notes is List)
          for (final n in notes)
            if (n is String && n.trim().isNotEmpty) n.trim(),
      ],
    );
  }
}

/// The cash flow forecast over `/api/integrations/forecast?days=N` (read
/// only). An older server answers 404, shown as "update the server".
class ForecastApi {
  ForecastApi(this._call);
  final ApiCall _call;

  /// [days] is a whole number from 1 to 60 (the server answers 400 otherwise).
  Future<ForecastData> forecast(int days) async => ForecastData.fromJson(
    await _call('GET', '/api/integrations/forecast?days=$days'),
  );
}
