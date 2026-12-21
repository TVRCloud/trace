import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/trends_api.dart';
import '../../core/providers.dart';
import '../../core/realtime/realtime_dispatcher.dart';

final trendsApiProvider = Provider<TrendsApi>((ref) => TrendsApi(ref.watch(reviewApiProvider)));

/// What to ask for: how many periods the chart shows and which one the table and payees are for (null: the current).
typedef TrendsQuery = ({int months, String? period});

/// `GET /api/insights/trends` for one query. Dropped when the screen is left, so coming back always asks again.
final trendsProvider = FutureProvider.autoDispose.family<Trends, TrendsQuery>((ref, query) {
  ref.watch(sessionProvider);
  // Read again after the app's own writes (money, names, time zone) while the screen is open.
  ref.watch(dataVersionProvider);
  return ref.watch(trendsApiProvider).get(months: query.months, period: query.period);
});
