// Where the month's pace track sits on Home's hero. Pure, so the maths is tested without drawing anything. It mirrors
// `packages/shared/src/month-pace.ts` (the web's Home hero uses it too); `month-pace-golden.json` keeps both pinned.

/// The period the pace is counted over: the day number of today in it and how many days it has. Today it is the
/// calendar month of `today` (YYYY-MM-DD); the month start day (ADR 0036, wave 3b) changes only [periodOf].
class PacePeriod {
  const PacePeriod({required this.start, required this.end, required this.day, required this.length});

  /// First and last day of the period (dates, no time).
  final DateTime start;
  final DateTime end;

  /// Today's place in the period, 1 based: the first day is 1.
  final int day;

  /// Days in the period.
  final int length;
}

/// The period [today] (YYYY-MM-DD) falls in. The one place that decides where the month starts and ends.
PacePeriod periodOf(String today) {
  final y = int.tryParse(today.substring(0, 4)) ?? 1970;
  final m = int.tryParse(today.substring(5, 7)) ?? 1;
  final d = int.tryParse(today.substring(8, 10)) ?? 1;
  final start = DateTime(y, m);
  final end = DateTime(y, m + 1, 0);
  return PacePeriod(start: start, end: end, day: d.clamp(1, end.day), length: end.day);
}

/// Where spending stands against an even pace: [under] spent less than the pace by the end of today, [over] more,
/// [on] within a rupee, [none] when the month has nothing at all (nothing spent and nothing left).
enum PaceState { none, under, over, on }

/// How the month is going against an even pace.
class MonthPace {
  const MonthPace({required this.spentFraction, required this.todayFraction, required this.state, this.rupees});

  /// 0 to 1 of what the month can take that is spent (1 when over, or when nothing is left to take; 0 for a zero month).
  final double spentFraction;

  /// 0 to 1 of the period that ends with today: where the ember tick sits.
  final double todayFraction;

  final PaceState state;

  /// Whole rupees under or over the pace (never negative). Null when the month has no total to take a pace from.
  final int? rupees;
}

/// Spent against what the month can take (spent plus left to spend; all of it when over), and the pace tick at the end
/// of today in [period]. `packages/shared/src/month-pace-golden.json` pins it, and `packages/shared/src/month-pace.ts` is the web's copy.
MonthPace monthPace({required PacePeriod period, required int monthSpent, required int leftToSpend}) {
  final total = monthSpent + leftToSpend;
  final today = period.day / period.length;
  if (total <= 0) {
    // Nothing spent and nothing left: no words, an empty track. Spending with no total is over, the track full.
    if (monthSpent <= 0) return MonthPace(spentFraction: 0, todayFraction: today, state: PaceState.none);
    return MonthPace(spentFraction: 1, todayFraction: today, state: PaceState.over);
  }
  final fraction = leftToSpend <= 0 ? 1.0 : (monthSpent / total).clamp(0.0, 1.0);
  final diff = (total * today).round() - monthSpent;
  final rupees = (diff.abs() + 50) ~/ 100;
  return MonthPace(
    spentFraction: fraction,
    todayFraction: today,
    state: rupees == 0
        ? PaceState.on
        : diff > 0
        ? PaceState.under
        : PaceState.over,
    rupees: rupees,
  );
}
