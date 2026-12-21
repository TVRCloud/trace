import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/budgets_api.dart';
import 'providers.dart';
import 'dates.dart';

final budgetsApiProvider = Provider<BudgetsApi>(
  (ref) => BudgetsApi(ref.watch(reviewApiProvider)),
);

/// The month the Budgets screen shows: the first day of that month.
class BudgetsMonth extends Notifier<DateTime> {
  @override
  DateTime build() {
    // Moves on with the calendar when the person was on the current month (audit D5); another month stays.
    ref.listen(zonedNowProvider, (prev, next) {
      if (prev == null) return;
      final was = DateTime(prev.year, prev.month);
      final now = DateTime(next.year, next.month);
      if (was != now && state == was) state = now;
    });
    final now = ref.read(zonedNowProvider);
    return DateTime(now.year, now.month);
  }

  void shift(int months) => state = DateTime(state.year, state.month + months);
}

final budgetsMonthProvider = NotifierProvider<BudgetsMonth, DateTime>(
  BudgetsMonth.new,
);

/// Budgets with spend for one month. Invalidated by the `budgets` and
/// `transactions` realtime resources (see `realtime_dispatcher.dart`).
final budgetsProvider = FutureProvider.autoDispose
    .family<List<Budget>, DateTime>((ref, month) {
      return ref
          .watch(budgetsApiProvider)
          .list(year: month.year, month: month.month);
    });
