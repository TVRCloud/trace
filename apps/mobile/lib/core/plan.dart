import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/budgets_api.dart';
import 'api/plan_api.dart';
import 'prefs.dart';
import 'providers.dart';
import 'dates.dart';

final planApiProvider = Provider<PlanApi>((ref) => PlanApi(ref.watch(reviewApiProvider)));

/// The month the Plan screen shows: the first day of that month. Never past the current month.
class PlanMonth extends Notifier<DateTime> {
  @override
  DateTime build() {
    // Past midnight on the last day of a month, the person who was on the current month moves on with it; one who
    // went back to another month is not pulled away (audit D5).
    ref.listen(zonedNowProvider, (prev, next) {
      if (prev == null) return;
      final was = DateTime(prev.year, prev.month);
      final now = DateTime(next.year, next.month);
      if (was != now && state == was) state = now;
    });
    final now = ref.read(zonedNowProvider);
    return DateTime(now.year, now.month);
  }

  void shift(int months) {
    final now = ref.read(zonedNowProvider);
    final next = DateTime(state.year, state.month + months);
    if (next.isAfter(DateTime(now.year, now.month))) return;
    state = next;
  }

  void reset() {
    final now = ref.read(zonedNowProvider);
    state = DateTime(now.year, now.month);
  }
}

final planMonthProvider = NotifierProvider<PlanMonth, DateTime>(PlanMonth.new);

/// The money plan for one month (`GET /api/plan`, ADR 0036). Null on an older server (no such route): the Plan
/// screen then keeps its budgets hero. Invalidated by the `transactions`, `accounts` and `budgets` realtime
/// resources and after every plan write.
final planProvider = FutureProvider.autoDispose.family<MoneyPlan?, DateTime>((ref, month) async {
  ref.watch(sessionProvider);
  try {
    return await ref.watch(planApiProvider).get(year: month.year, month: month.month);
  } catch (e) {
    if (isOldServer(e)) return null;
    rethrow;
  }
});

const _kMonthEndDismissed = 'pref.planMonthEndDismissed.v1';

/// The last month (YYYY-MM) whose month-end card was answered ("Not now" or a recorded transfer). Kept on the
/// phone: it is only a dismissal, no amount.
class MonthEndDismissed extends Notifier<String?> {
  @override
  String? build() => ref.read(prefsProvider)?.getString(_kMonthEndDismissed);

  void dismiss(String month) {
    state = month;
    ref.read(prefsProvider)?.setString(_kMonthEndDismissed, month);
  }
}

final monthEndDismissedProvider = NotifierProvider<MonthEndDismissed, String?>(MonthEndDismissed.new);
