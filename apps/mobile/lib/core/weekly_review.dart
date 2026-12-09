import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api/weekly_review_api.dart';
import 'providers.dart';

final weeklyReviewApiProvider = Provider<WeeklyReviewApi>(
  (ref) => WeeklyReviewApi(ref.watch(reviewApiProvider)),
);

/// The week review for one week (a day in it as YYYY-MM-DD; null is the current week). Invalidated by the
/// `transactions` and `budgets` realtime resources.
final weeklyReviewProvider = FutureProvider.autoDispose
    .family<WeeklyReview, String?>((ref, week) {
      ref.watch(sessionProvider);
      return ref.watch(weeklyReviewApiProvider).get(week: week);
    });
