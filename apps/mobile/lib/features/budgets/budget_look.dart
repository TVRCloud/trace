import 'package:flutter/material.dart';

import '../../core/api/budgets_api.dart';
import '../../theme/tokens.dart';

/// Colour of a budget's ring and bar for its level. A graphic, not text, so it needs 3:1 against the track; the words
/// next to it carry the meaning. "Fine" is ink, never green (green is money in; audit H2); near and over keep amber and red.
Color budgetColor(BuildContext context, BudgetLevel level) {
  final c = context.colors;
  return switch (level) {
    BudgetLevel.ok => c.ink,
    BudgetLevel.near => c.amber,
    BudgetLevel.over => c.expense,
    BudgetLevel.paused => c.ink3,
  };
}

/// The level of the month as a whole: over when the total is passed, near
/// when it is within 20% of it.
BudgetLevel monthLevel(int planned, int spent) {
  if (planned <= 0) return BudgetLevel.ok;
  if (spent > planned) return BudgetLevel.over;
  if (spent * 100 ~/ planned >= 80) return BudgetLevel.near;
  return BudgetLevel.ok;
}

/// Days left in [month] counting [today], or null when [month] is not the
/// month [today] is in.
int? daysLeftIn(DateTime month, DateTime today) {
  if (month.year != today.year || month.month != today.month) return null;
  final last = DateTime(month.year, month.month + 1, 0).day;
  return last - today.day + 1;
}
