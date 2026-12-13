// Where the month's pace track sits on Home's hero. Pure, so the maths is tested without drawing anything. It mirrors
// the web's `monthPace` (`apps/web/src/features/overview/utils/month-pace.ts`).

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

/// How the month is going against an even pace.
class MonthPace {
  const MonthPace({required this.spentFraction, required this.todayFraction, required this.aheadBy});

  /// 0 to 1 of what the month can take that is spent (1 when over, or when nothing is left to take).
  final double spentFraction;

  /// 0 to 1 of the period that ends with today: where the ember tick sits.
  final double todayFraction;

  /// Paise under an even pace by the end of today: positive is ahead (spent less than an even pace), negative is
  /// behind. Null when the month has no total to take a pace from.
  final int? aheadBy;

  /// At or left of the tick.
  bool get underPace => spentFraction <= todayFraction;

  /// Whole rupees ahead (positive), behind (negative) or 0 for on pace.
  int get aheadRupees => aheadBy == null ? 0 : _wholeRupees(aheadBy!);

  static int _wholeRupees(int paise) {
    final r = (paise.abs() + 50) ~/ 100;
    return paise < 0 ? -r : r;
  }
}

/// Spent against what the month can take (spent plus left to spend; all of it when over), and the pace tick at the end
/// of today in [period].
MonthPace monthPace({required PacePeriod period, required int monthSpent, required int leftToSpend}) {
  final total = monthSpent + leftToSpend;
  final today = period.day / period.length;
  final expected = total <= 0 ? null : (total * today).round();
  final fraction = leftToSpend <= 0 || total <= 0 ? 1.0 : (monthSpent / total).clamp(0.0, 1.0);
  return MonthPace(
    spentFraction: fraction,
    todayFraction: today,
    aheadBy: expected == null ? null : expected - monthSpent,
  );
}
