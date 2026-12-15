import '../../core/api/plan_api.dart';

/// A typical plan, for sizing only (never shown): a take-home pay set, a 50/30/20 split, a wants pace, nothing rough.
/// The loading skeleton lays the real hero and split card out invisibly with it, so the skeleton is as tall as the
/// real ones at the person's text size, wrapped lines included.
MoneyPlan sampleMoneyPlan(DateTime month) {
  final ym = '${month.year}-${month.month.toString().padLeft(2, '0')}';
  return MoneyPlan.fromJson({
    'month': ym,
    'period': {'start': '$ym-01', 'end': '$ym-28', 'today': '$ym-10', 'daysLeft': 18, 'partialFrom': null},
    'income': {'plan': 8800000, 'basis': 'set', 'cameIn': 8800000, 'average': 8640000},
    'savings': {'target': 1760000, 'saved': 1200000, 'scheduled': 0, 'setAside': 1760000},
    'spent': {'needs': 3890000, 'wants': 920000, 'savings': 500000, 'unsorted': 0, 'today': 38000},
    'bills': {'total': 0, 'items': <Object?>[]},
    'keptForBudgets': {'total': 0, 'items': <Object?>[]},
    'leftToSpend': 1153000,
    'overBy': null,
    'perDay': 99250,
    'leftToday': 61250,
    'split': {
      'percent': {'needs': 50, 'wants': 30, 'savings': 20},
      'needs': {'target': 4400000, 'spent': 3890000, 'inBudgets': 0, 'billsDue': 0},
      'wants': {'target': 2640000, 'spent': 920000, 'inBudgets': 0, 'billsDue': 0, 'paceSpent': 1703200, 'ahead': null},
      'savings': {'target': 1760000, 'saved': 1200000, 'reached': false},
    },
    'cards': <Object?>[],
    'confidence': {'level': 'good', 'reasons': <String>[], 'waitingCount': 0, 'waitingAmount': 0, 'unsorted': 0},
    'budgets': {'month': ym, 'budgets': <Object?>[]},
  });
}
