import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/recurring_api.dart';
import 'providers.dart';

final recurringApiProvider = Provider<RecurringApi>(
  (ref) => RecurringApi(ref.watch(reviewApiProvider)),
);

/// Every recurring series, soonest due first. Kept while Home or the Bills screen is open (a refresh keeps the old
/// list on screen). Invalidated after the person's own changes and by the `transactions` realtime resource.
final recurringProvider = FutureProvider<List<RecurringSeries>>((ref) {
  ref.watch(sessionProvider);
  return ref.watch(recurringApiProvider).list();
});
