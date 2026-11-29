import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api/loans_api.dart';
import '../../theme/tokens.dart';

final loanDate = DateFormat('d MMM yyyy');

/// Green for money coming back to you, amber for money you owe. Graphics
/// only: the words ("Lent", "Borrowed") always say it too.
Color loanColor(LoanDirection d) =>
    d == LoanDirection.lent ? RowColors.green : RowColors.amber;

String directionLabel(LoanDirection d) =>
    d == LoanDirection.lent ? 'Lent' : 'Borrowed';

/// "Lent to Asha" / "Borrowed from Asha", for a spoken label.
String directionSentence(Loan l) =>
    l.isLent ? 'Lent to ${l.counterparty}' : 'Borrowed from ${l.counterparty}';

/// The due line under a loan: how long is left, or how late it is.
String? dueLine(Loan l, DateTime now) {
  final d = l.dueDate;
  if (d == null) return null;
  if (l.isSettled) return 'Was due ${loanDate.format(d)}';
  final today = DateTime(now.year, now.month, now.day);
  final days = DateTime(d.year, d.month, d.day).difference(today).inDays;
  if (days < 0) {
    return 'Overdue by ${-days} ${days == -1 ? 'day' : 'days'}, was due ${loanDate.format(d)}';
  }
  if (days == 0) return 'Due today';
  return 'Due ${loanDate.format(d)}, $days ${days == 1 ? 'day' : 'days'} left';
}

final _dayMonth = DateFormat('d MMM');

/// The same, short enough for a card: "due 13 Nov", "4 days overdue".
String? dueShort(Loan l, DateTime now) {
  final d = l.dueDate;
  if (d == null || l.isSettled) return null;
  final today = DateTime(now.year, now.month, now.day);
  final days = DateTime(d.year, d.month, d.day).difference(today).inDays;
  if (days < 0) return '${-days} ${days == -1 ? 'day' : 'days'} overdue';
  if (days == 0) return 'due today';
  return 'due ${_dayMonth.format(d)}';
}
