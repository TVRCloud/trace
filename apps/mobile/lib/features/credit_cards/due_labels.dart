import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api/credit_cards_api.dart';
import '../../shared/widgets.dart' show PillTone;
import '../../theme/tokens.dart';

final _day = DateFormat('d MMM');
final _month = DateFormat('MMM yyyy');

String shortDay(DateTime d) => _day.format(d);
String shortMonth(DateTime d) => _month.format(d);

/// "Due in 6 days", "Due today", "Overdue by 3 days". [days] is what the
/// server counted (negative once overdue).
String dueWords(int? days, {required bool overdue}) {
  if (days == null) return '';
  if (overdue || days < 0) {
    final n = days.abs();
    return 'Overdue by $n ${n == 1 ? 'day' : 'days'}';
  }
  if (days == 0) return 'Due today';
  if (days == 1) return 'Due tomorrow';
  return 'Due in $days days';
}

/// The one line a card shows about what is owed and when.
String dueLine(CardSummary c) {
  if (!c.configured) return 'Billing dates not set';
  if (!c.hasDue) return 'Nothing due';
  final words = dueWords(c.daysUntilDue, overdue: c.isOverdue);
  final date = c.nextDueDate;
  return date == null || c.isOverdue ? words : '$words, ${shortDay(date)}';
}

/// Colour of a utilisation reading, the same bands as the web: under 30% is
/// fine, under 70% is worth a look, above that is high.
Color utilTone(BuildContext context, double percent) {
  final c = context.colors;
  if (percent < 30) return c.income;
  if (percent < 70) return c.amber;
  return c.expense;
}

/// How loud a due date is: overdue is red, within five days is amber.
PillTone dueTone({
  required int? days,
  required bool overdue,
  required bool hasDue,
}) {
  if (!hasDue) return PillTone.neutral;
  if (overdue || (days ?? 99) < 0) return PillTone.bad;
  if ((days ?? 99) <= 5) return PillTone.warn;
  return PillTone.neutral;
}
