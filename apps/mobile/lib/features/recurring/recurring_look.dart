import 'package:intl/intl.dart';

import '../../core/api/recurring_api.dart';

/// Where a series sits on the list, by its next payment.
enum DueBucket { overdue, thisWeek, later, ended }

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// Whole calendar days from [now] to [due] (negative when past).
int daysUntil(DateTime due, DateTime now) =>
    dayOf(due).difference(dayOf(now)).inDays;

DueBucket bucketOf(RecurringSeries s, DateTime now) {
  final due = s.nextDue;
  if (s.ended || due == null) return DueBucket.ended;
  final d = daysUntil(due, now);
  if (d < 0) return DueBucket.overdue;
  if (d <= 6) return DueBucket.thisWeek;
  return DueBucket.later;
}

/// "Due today", "Due tomorrow", "Due in 5 days", "3 days overdue", or the date
/// once it is more than a month away.
String dueText(DateTime due, DateTime now) {
  final d = daysUntil(due, now);
  if (d < -1) return '${-d} days overdue';
  if (d == -1) return '1 day overdue';
  if (d == 0) return 'Due today';
  if (d == 1) return 'Due tomorrow';
  if (d <= 31) return 'Due in $d days';
  return 'Due ${DateFormat('d MMM yyyy').format(due)}';
}

/// "Monthly", "Every 2 weeks".
String cadenceText(String frequency, int interval) {
  if (interval <= 1) {
    return switch (frequency) {
      'daily' => 'Daily',
      'weekly' => 'Weekly',
      'yearly' => 'Yearly',
      _ => 'Monthly',
    };
  }
  final unit = switch (frequency) {
    'daily' => 'days',
    'weekly' => 'weeks',
    'yearly' => 'years',
    _ => 'months',
  };
  return 'Every $interval $unit';
}

/// What the list's hero says: money going out by the end of this month and
/// money coming in, counting every series whose next payment is due by then
/// (overdue ones included, since they are still owed).
class RecurringTotals {
  const RecurringTotals({
    required this.out,
    required this.incoming,
    required this.payments,
    required this.overdue,
  });
  final int out;
  final int incoming;

  /// How many series have a payment due by month end.
  final int payments;

  /// How many of those are already overdue.
  final int overdue;

  factory RecurringTotals.of(List<RecurringSeries> list, DateTime now) {
    final endOfMonth = DateTime(now.year, now.month + 1, 0);
    var out = 0, incoming = 0, n = 0, late = 0;
    for (final s in list) {
      final due = s.nextDue;
      if (s.ended || due == null) continue;
      if (dayOf(due).isAfter(endOfMonth)) continue;
      n++;
      if (daysUntil(due, now) < 0) late++;
      if (s.isIncome) {
        incoming += s.amount;
      } else {
        out += s.amount;
      }
    }
    return RecurringTotals(
      out: out,
      incoming: incoming,
      payments: n,
      overdue: late,
    );
  }
}

/// A payment's date for the detail list: "Fri, 31 Oct" (with the year when it is not this year).
String installmentDate(DateTime d, DateTime now) =>
    DateFormat(d.year == now.year ? 'EEE, d MMM' : 'EEE, d MMM yyyy').format(d);
