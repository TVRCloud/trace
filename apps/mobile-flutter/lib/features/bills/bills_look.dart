import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/bills_api.dart';
import '../../core/bills.dart';
import '../../theme/tokens.dart';

/// The word for what a bill is.
String kindLabel(BillKind k) => switch (k) {
  BillKind.recurring => 'Recurring',
  BillKind.card => 'Card statement',
  BillKind.loan => 'Loan',
};

IconData kindIcon(BillKind k) => switch (k) {
  BillKind.recurring => LucideIcons.repeat,
  BillKind.card => LucideIcons.creditCard,
  BillKind.loan => LucideIcons.handshake,
};

/// Graphics only: the words ("Recurring", "Loan") always say it too.
Color kindColor(BillKind k) => switch (k) {
  BillKind.recurring => RowColors.teal,
  BillKind.card => RowColors.indigo,
  BillKind.loan => RowColors.amber,
};

/// What a bill feels like by how close it is: red when late, amber inside the
/// week, quiet after that.
Color bucketColor(BuildContext context, BillBucket b) {
  final c = context.colors;
  return switch (b) {
    BillBucket.overdue => c.expense,
    BillBucket.today => c.amber,
    BillBucket.thisWeek => c.amber,
    BillBucket.later => c.ink3,
  };
}

/// "5 days overdue", "Due today", "Due tomorrow", "Due in 5 days".
String dueText(int daysUntil) {
  if (daysUntil < -1) return '${-daysUntil} days overdue';
  if (daysUntil == -1) return '1 day overdue';
  if (daysUntil == 0) return 'Due today';
  if (daysUntil == 1) return 'Due tomorrow';
  return 'Due in $daysUntil days';
}

final _day = DateFormat('d');
final _month = DateFormat('MMM');
final _full = DateFormat('EEE, d MMM');
final _fullYear = DateFormat('EEE, d MMM yyyy');

String dayNumber(DateTime d) => _day.format(d);
String monthShort(DateTime d) => _month.format(d);

/// "Fri, 31 Oct" (with the year when it is not this year).
String fullDate(DateTime d, DateTime now) =>
    (d.year == now.year ? _full : _fullYear).format(d);

String billSection(BillBucket b) => switch (b) {
  BillBucket.overdue => 'Overdue',
  BillBucket.today => 'Today',
  BillBucket.thisWeek => 'This week',
  BillBucket.later => 'Later',
};

/// "1 day before", "3 days before".
String leadText(int days) => '$days ${days == 1 ? 'day' : 'days'} before';
