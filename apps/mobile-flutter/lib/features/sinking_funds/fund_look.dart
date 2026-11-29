import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/sinking_funds_api.dart';
import '../../core/money.dart';
import '../../shared/widgets.dart' show PillTone;

/// Icons to pick from for a fund: the costs people set money aside for.
const fundIcons = ['🛡️', '🧾', '✈️', '🎓', '🏠', '🚗', '🎁', '🩺', '📱', '🎯'];

/// How a fund's status reads: an icon and words as well as a tone, so the
/// state never rests on colour alone.
({IconData icon, String label, PillTone tone}) fundStatusLook(FundStatus s) =>
    switch (s) {
      FundStatus.done => (
        icon: LucideIcons.badgeCheck,
        label: 'Filled',
        tone: PillTone.good,
      ),
      FundStatus.onTrack => (
        icon: LucideIcons.circleCheck,
        label: 'On track',
        tone: PillTone.good,
      ),
      FundStatus.behind => (
        icon: LucideIcons.triangleAlert,
        label: 'Behind',
        tone: PillTone.warn,
      ),
      FundStatus.overdue => (
        icon: LucideIcons.circleAlert,
        label: 'Overdue',
        tone: PillTone.bad,
      ),
    };

final _dateFormat = DateFormat('d MMM yyyy');

/// The due line under a fund: the date, and how long is left in the
/// server's own count of months.
String fundDueLine(SinkingFund f) {
  final date = _dateFormat.format(f.dueDate);
  if (f.status == FundStatus.overdue) return 'Was due $date';
  if (f.done) return 'Due $date';
  final m = f.monthsLeft;
  final left = m <= 0 ? 'this month' : '$m ${m == 1 ? 'month' : 'months'} left';
  return 'Due $date · $left';
}

/// Whole months from [from] to [to], never below one: what a monthly
/// set-aside is spread over while the person is still typing. A hint only;
/// once saved, the server's own figures are shown.
int monthsUntil(DateTime from, DateTime to) {
  var months = (to.year - from.year) * 12 + to.month - from.month;
  if (to.day > from.day) months += 1;
  return months < 1 ? 1 : months;
}

/// About what to set aside each month to fill [remainingPaise] by [due], for
/// the hint under the monthly field.
int previewMonthly(int remainingPaise, DateTime from, DateTime due) {
  if (remainingPaise <= 0) return 0;
  final months = monthsUntil(from, due);
  return (remainingPaise + months - 1) ~/ months;
}

/// A fund amount: whole rupees when there are no paise ("₹24,000"), else
/// exact ("₹16,666.67"). The decimals only show when they carry something.
String fundMoney(int paise) =>
    paise % 100 == 0 ? formatRupees(paise) : formatPaise(paise);
