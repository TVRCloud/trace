import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'accounts.dart';
import 'api/recurring_api.dart';
import 'budgets.dart';
import 'home.dart';
import 'providers.dart';

final recurringApiProvider = Provider<RecurringApi>(
  (ref) => RecurringApi(ref.watch(reviewApiProvider)),
);

/// Every recurring series, soonest due first. Invalidated by the
/// `transactions` realtime resource (see `realtime_dispatcher.dart`), because
/// a series is rows on the transactions collection.
final recurringListProvider = FutureProvider.autoDispose<List<RecurringSeries>>(
  (ref) {
    return ref.watch(recurringApiProvider).list();
  },
);

/// One series with every payment in it.
final recurringDetailProvider = FutureProvider.autoDispose
    .family<RecurringDetail, String>((ref, id) {
      return ref.watch(recurringApiProvider).detail(id);
    });

/// After a write: paying or stopping a series moves an account balance and
/// what budgets have spent, so everything that shows them reloads.
void refreshAfterRecurringWrite(WidgetRef ref) {
  ref.invalidate(recurringListProvider);
  ref.invalidate(recurringDetailProvider);
  ref.invalidate(accountsProvider);
  ref.invalidate(managedAccountsProvider);
  ref.invalidate(budgetsProvider);
  ref.read(homeProvider.notifier).refresh().ignore();
}
