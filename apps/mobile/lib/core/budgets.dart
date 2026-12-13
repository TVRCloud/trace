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
