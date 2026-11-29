import 'package:flutter/material.dart';

import '../../core/credit_cards.dart';
import '../../shared/widgets.dart' show PillTone;
import '../../theme/tokens.dart';

/// "5th", "22nd": for "Due on the 5th".
String ordinalDay(int day) {
  final tens = day % 100;
  if (tens >= 11 && tens <= 13) return '${day}th';
  final suffix = switch (day % 10) { 1 => 'st', 2 => 'nd', 3 => 'rd', _ => 'th' };
  return '$day$suffix';
}

/// "Due today", "Due tomorrow", "Due in 6 days".
String dueWords(int days) {
  if (days <= 0) return 'Due today';
  if (days == 1) return 'Due tomorrow';
  return 'Due in $days days';
}

/// The one line a card shows about when it is due.
String dueLine(CardSummary c) {
  final day = c.dueDay;
  if (day == null) return 'Due day not set';
  final days = c.daysUntilDue;
  if (!c.hasOwed || days == null) return 'Due on the ${ordinalDay(day)}';
  return '${dueWords(days)}, the ${ordinalDay(day)}';
}

/// Colour of a utilisation reading, the same bands as the web: under 30% is
/// fine, under 70% is worth a look, above that is high.
Color utilTone(BuildContext context, double percent) {
  final c = context.colors;
  if (percent < 30) return c.income;
  if (percent < 70) return c.amber;
  return c.expense;
}

/// How loud a due date is: within five days with something owed is amber.
PillTone dueTone(CardSummary c) {
  if (!c.hasOwed || c.daysUntilDue == null) return PillTone.neutral;
  return c.daysUntilDue! <= 5 ? PillTone.warn : PillTone.neutral;
}
